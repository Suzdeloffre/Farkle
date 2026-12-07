// Tests des règles de sécurité Firestore, sur l'émulateur local.
// Lancer depuis la racine du projet :
//   firebase emulators:exec --only firestore "npm --prefix firestore-tests test"

import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  Timestamp,
  updateDoc,
  where,
  runTransaction,
  serverTimestamp,
  setDoc,
} from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-farkle',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const db = (uid) => env.authenticatedContext(uid).firestore();

/** Même transaction que FirebaseAccountService.setPseudo. */
async function claimPseudo(firestore, uid, pseudo) {
  const lower = pseudo.toLowerCase();
  await runTransaction(firestore, async (tx) => {
    const userRef = doc(firestore, 'users', uid);
    const pseudoRef = doc(firestore, 'pseudos', lower);
    const userSnap = await tx.get(userRef);
    const pseudoSnap = await tx.get(pseudoRef);
    if (pseudoSnap.exists() && pseudoSnap.data().uid !== uid) throw new Error('pris');
    const old = userSnap.data()?.pseudoLower;
    if (old && old !== lower) tx.delete(doc(firestore, 'pseudos', old));
    if (!pseudoSnap.exists()) tx.set(pseudoRef, { uid });
    tx.set(userRef, {
      pseudo,
      pseudoLower: lower,
      createdAt: userSnap.exists() ? userSnap.data().createdAt : serverTimestamp(),
    });
  });
}

describe('profils et pseudos', () => {
  test('un joueur choisit puis change son pseudo', async () => {
    await assertSucceeds(claimPseudo(db('alice'), 'alice', 'Alice'));
    await assertSucceeds(claimPseudo(db('alice'), 'alice', 'Alice_2'));
    await env.withSecurityRulesDisabled(async (ctx) => {
      const old = await getDoc(doc(ctx.firestore(), 'pseudos', 'alice'));
      if (old.exists()) throw new Error("l'ancien pseudo aurait dû être libéré");
    });
  });

  test('un pseudo déjà pris ne peut pas être volé', async () => {
    await claimPseudo(db('alice'), 'alice', 'Alice');
    // Écriture directe, sans passer par la vérification de l'appli.
    await assertFails(setDoc(doc(db('bob'), 'pseudos', 'alice'), { uid: 'bob' }));
    await assertFails(
      setDoc(doc(db('bob'), 'users', 'bob'), {
        pseudo: 'ALICE', pseudoLower: 'alice', createdAt: serverTimestamp(),
      }),
    );
    await assertFails(deleteDoc(doc(db('bob'), 'pseudos', 'alice')));
  });

  test("on ne peut pas modifier le profil d'un autre", async () => {
    await claimPseudo(db('alice'), 'alice', 'Alice');
    await assertFails(claimPseudo(db('bob'), 'alice', 'Bob'));
    await assertFails(deleteDoc(doc(db('bob'), 'users', 'alice')));
  });

  test('profil sans réservation du pseudo, ou avec champs en trop : refusé', async () => {
    await assertFails(
      setDoc(doc(db('alice'), 'users', 'alice'), {
        pseudo: 'Alice', pseudoLower: 'alice', createdAt: serverTimestamp(),
      }),
    );
    const a = db('alice');
    await assertFails(
      runTransaction(a, async (tx) => {
        tx.set(doc(a, 'pseudos', 'alice'), { uid: 'alice' });
        tx.set(doc(a, 'users', 'alice'), {
          pseudo: 'Alice', pseudoLower: 'alice', createdAt: serverTimestamp(), admin: true,
        });
      }),
    );
  });

  test('pseudo invalide refusé par le serveur', async () => {
    await assertFails(claimPseudo(db('alice'), 'alice', 'Hélène'));
    await assertFails(claimPseudo(db('alice'), 'alice', 'ab'));
  });

  test('les profils sont lisibles par les joueurs connectés seulement', async () => {
    await claimPseudo(db('alice'), 'alice', 'Alice');
    await assertSucceeds(getDoc(doc(db('bob'), 'users', 'alice')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users', 'alice')));
  });

  test('suppression du profil et libération du pseudo', async () => {
    const a = db('alice');
    await claimPseudo(a, 'alice', 'Alice');
    await assertSucceeds(
      runTransaction(a, async (tx) => {
        tx.delete(doc(a, 'users', 'alice'));
        tx.delete(doc(a, 'pseudos', 'alice'));
      }),
    );
  });
});

// ── Amis et invitations ─────────────────────────────────────────────────────

// uid choisis pour que l'ordre alphabétique soit alice < bob < carol.
const pair = (a, b) => (a < b ? `${a}_${b}` : `${b}_${a}`);

async function seedProfiles(...uids) {
  for (const uid of uids) await claimPseudo(db(uid), uid, uid[0].toUpperCase() + uid.slice(1));
}

async function seedFriends(a, b) {
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), 'friendships', pair(a, b)), {
      users: [a, b].sort(), requester: a, status: 'accepted', createdAt: Timestamp.now(),
    }));
}

const request = (from, to) => ({
  users: [from, to].sort(), requester: from, status: 'pending', createdAt: serverTimestamp(),
});

describe('amis', () => {
  test('demande puis acceptation par le destinataire seulement', async () => {
    await seedProfiles('alice', 'bob');
    const ref = (uid) => doc(db(uid), 'friendships', pair('alice', 'bob'));
    await assertSucceeds(setDoc(ref('alice'), request('alice', 'bob')));
    const accept = { status: 'accepted', acceptedAt: serverTimestamp() };
    await assertFails(updateDoc(ref('alice'), accept)); // pas le demandeur
    await assertSucceeds(updateDoc(ref('bob'), accept));
  });

  test('demande refusée si mal formée ou au nom de quelqu’un d’autre', async () => {
    await seedProfiles('alice', 'bob', 'carol');
    // Déjà acceptée d'office.
    await assertFails(setDoc(doc(db('alice'), 'friendships', pair('alice', 'bob')),
      { ...request('alice', 'bob'), status: 'accepted' }));
    // Pour deux autres joueurs.
    await assertFails(setDoc(doc(db('carol'), 'friendships', pair('alice', 'bob')),
      { ...request('alice', 'bob'), requester: 'carol' }));
    // Identifiant qui ne correspond pas à la paire.
    await assertFails(setDoc(doc(db('alice'), 'friendships', 'alice_carol'), request('alice', 'bob')));
    // Vers un joueur sans profil.
    await assertFails(setDoc(doc(db('alice'), 'friendships', pair('alice', 'zed')), request('alice', 'zed')));
  });

  test('chacun ne voit que ses propres liens', async () => {
    await seedProfiles('alice', 'bob', 'carol');
    await seedFriends('alice', 'bob');
    await assertSucceeds(getDocs(query(collection(db('alice'), 'friendships'),
      where('users', 'array-contains', 'alice'))));
    await assertFails(getDoc(doc(db('carol'), 'friendships', pair('alice', 'bob'))));
    // Document absent : lisible seulement pour sa propre paire.
    await assertSucceeds(getDoc(doc(db('carol'), 'friendships', pair('alice', 'carol'))));
    await assertFails(getDoc(doc(db('carol'), 'friendships', 'alice_zed')));
  });

  test('retirer un ami : seulement les deux concernés', async () => {
    await seedProfiles('alice', 'bob', 'carol');
    await seedFriends('alice', 'bob');
    await assertFails(deleteDoc(doc(db('carol'), 'friendships', pair('alice', 'bob'))));
    await assertSucceeds(deleteDoc(doc(db('bob'), 'friendships', pair('alice', 'bob'))));
  });
});

describe('invitations', () => {
  const invite = (from, to) => ({
    from, to, fromDidactic: false, status: 'pending', createdAt: serverTimestamp(),
  });

  test("on ne peut inviter qu'un ami", async () => {
    await seedProfiles('alice', 'bob', 'carol');
    await seedFriends('alice', 'bob');
    await assertSucceeds(addDoc(collection(db('alice'), 'invites'), invite('alice', 'bob')));
    await assertFails(addDoc(collection(db('alice'), 'invites'), invite('alice', 'carol')));
    await assertFails(addDoc(collection(db('carol'), 'invites'), invite('alice', 'bob')));
  });

  test('le destinataire accepte avec son mode, ou refuse ; l’autre peut annuler', async () => {
    await seedProfiles('alice', 'bob', 'carol');
    await seedFriends('alice', 'bob');
    const a = db('alice');
    const ref = await addDoc(collection(a, 'invites'), invite('alice', 'bob'));
    const asUser = (uid) => doc(db(uid), 'invites', ref.id);
    const accept = { status: 'accepted', toDidactic: true, respondedAt: serverTimestamp() };

    await assertFails(updateDoc(asUser('alice'), accept)); // pas le destinataire
    await assertFails(updateDoc(asUser('carol'), accept));
    await assertFails(updateDoc(asUser('bob'), { status: 'accepted', respondedAt: serverTimestamp() })); // mode manquant
    await assertFails(updateDoc(asUser('bob'), { ...accept, fromDidactic: true })); // modifie le mode de l'autre
    await assertSucceeds(updateDoc(asUser('bob'), accept));
    // Plus modifiable une fois acceptée.
    await assertFails(updateDoc(asUser('alice'), { status: 'cancelled', respondedAt: serverTimestamp() }));

    const ref2 = await addDoc(collection(a, 'invites'), invite('alice', 'bob'));
    await assertFails(updateDoc(doc(db('bob'), 'invites', ref2.id), { status: 'cancelled', respondedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(a, 'invites', ref2.id), { status: 'cancelled', respondedAt: serverTimestamp() }));
  });

  test('une invitation expirée ne peut plus être acceptée', async () => {
    await seedProfiles('alice', 'bob');
    await seedFriends('alice', 'bob');
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'invites', 'old'), {
        from: 'alice', to: 'bob', fromDidactic: true, status: 'pending',
        createdAt: Timestamp.fromMillis(Date.now() - 2 * 3600 * 1000),
      }));
    await assertFails(updateDoc(doc(db('bob'), 'invites', 'old'),
      { status: 'accepted', toDidactic: false, respondedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db('bob'), 'invites', 'old'),
      { status: 'declined', respondedAt: serverTimestamp() }));
  });

  test('lecture : seulement les deux joueurs, et requêtes sur ses invitations', async () => {
    await seedProfiles('alice', 'bob', 'carol');
    await seedFriends('alice', 'bob');
    const ref = await addDoc(collection(db('alice'), 'invites'), invite('alice', 'bob'));
    await assertFails(getDoc(doc(db('carol'), 'invites', ref.id)));
    await assertSucceeds(getDocs(query(collection(db('bob'), 'invites'),
      where('to', '==', 'bob'), where('status', '==', 'pending'))));
    await assertFails(getDocs(query(collection(db('carol'), 'invites'),
      where('status', '==', 'pending'))));
  });
});

describe('jetons de notification', () => {
  test('privés à leur propriétaire', async () => {
    const t = { platform: 'android', updatedAt: serverTimestamp() };
    await assertSucceeds(setDoc(doc(db('alice'), 'users/alice/fcmTokens/tok1'), t));
    await assertFails(setDoc(doc(db('bob'), 'users/alice/fcmTokens/tok2'), t));
    await assertFails(getDoc(doc(db('bob'), 'users/alice/fcmTokens/tok1')));
  });
});

describe('parties en ligne et historique', () => {
  const game = { players: ['alice', 'bob'], status: 'active', current: 'alice', scores: { alice: 0, bob: 0 } };

  test('lecture par les deux joueurs seulement', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'games', 'g1'), game));
    await assertSucceeds(getDoc(doc(db('alice'), 'games', 'g1')));
    await assertSucceeds(getDocs(query(collection(db('bob'), 'games'),
      where('players', 'array-contains', 'bob'), where('status', '==', 'active'))));
    await assertFails(getDoc(doc(db('carol'), 'games', 'g1')));
  });

  test('partie pas encore créée : attente possible, puis lecture par les joueurs', async () => {
    await assertSucceeds(getDoc(doc(db('bob'), 'games', 'pas-encore')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'games', 'pas-encore')));
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'games', 'pas-encore'), game));
    await assertSucceeds(getDoc(doc(db('bob'), 'games', 'pas-encore')));
    await assertFails(getDoc(doc(db('carol'), 'games', 'pas-encore')));
  });

  test('aucune écriture directe : ni tricher sur les dés, ni sur le score', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'games', 'g1'), game));
    await assertFails(updateDoc(doc(db('alice'), 'games', 'g1'), { 'scores.alice': 4000 }));
    await assertFails(updateDoc(doc(db('alice'), 'games', 'g1'), { 'turn.dice': [1, 1, 1, 1, 1, 1] }));
    await assertFails(setDoc(doc(db('alice'), 'games', 'g2'), game));
    await assertFails(deleteDoc(doc(db('bob'), 'games', 'g1')));
  });

  test('historique : lecture et suppression par son propriétaire, jamais écrit par l’appli', async () => {
    const entry = { opponent: 'bob', won: true, myScore: 4000, opponentScore: 1200 };
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'users/alice/history/g1'), entry));
    await assertSucceeds(getDoc(doc(db('alice'), 'users/alice/history/g1')));
    await assertFails(getDoc(doc(db('bob'), 'users/alice/history/g1')));
    await assertFails(setDoc(doc(db('alice'), 'users/alice/history/g2'), entry));
    await assertFails(updateDoc(doc(db('alice'), 'users/alice/history/g1'), { won: false }));
    await assertSucceeds(deleteDoc(doc(db('alice'), 'users/alice/history/g1')));
  });
});

describe('sélection en direct (A-20, A-21)', () => {
  const game = {
    players: ['alice', 'bob', 'carol'], status: 'active', current: 'alice',
    turn: { locked: [0, 1] },
  };
  const live = (gameId, uid, selection, by = uid) =>
    setDoc(doc(db(uid), 'games', gameId, 'live', 'state'),
      { by, selection, updatedAt: serverTimestamp() });

  beforeEach(() =>
    env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'games', 'g1'), game)));

  test('A-21 : le joueur courant écrit une sélection valide, les autres la lisent', async () => {
    await assertSucceeds(live('g1', 'alice', [2, 4]));
    await assertSucceeds(live('g1', 'alice', []));
    await assertSucceeds(getDoc(doc(db('bob'), 'games/g1/live/state')));
    await assertFails(getDoc(doc(db('dave'), 'games/g1/live/state')));
  });

  test('A-21 : un autre joueur, même de la partie, ne peut pas écrire', async () => {
    await assertFails(live('g1', 'bob', [2]));
    await assertFails(live('g1', 'bob', [2], 'alice'));
    await assertFails(live('g1', 'dave', [2]));
  });

  test('A-21 : indice hors 0-5, doublon, dé gardé, trop long, mauvais type : refusés', async () => {
    await assertFails(live('g1', 'alice', [6]));
    await assertFails(live('g1', 'alice', [-1]));
    await assertFails(live('g1', 'alice', [2, 2]));
    await assertFails(live('g1', 'alice', [0]));
    await assertFails(live('g1', 'alice', [2, 1]));
    await assertFails(live('g1', 'alice', [2, 3, 4, 5, 2, 3, 4]));
    await assertFails(live('g1', 'alice', '2'));
    await assertFails(live('g1', 'alice', ['2']));
    await assertFails(live('g1', 'alice', [2.5]));
  });

  test('A-21 : champs exacts, horodatage du serveur, partie active', async () => {
    const ref = doc(db('alice'), 'games/g1/live/state');
    await assertFails(setDoc(ref, { by: 'alice', selection: [2], updatedAt: serverTimestamp(), extra: 1 }));
    await assertFails(setDoc(ref, { by: 'alice', selection: [2], updatedAt: Timestamp.now() }));
    await assertFails(setDoc(ref, { by: 'alice', selection: [2] }));
    await env.withSecurityRulesDisabled((ctx) =>
      updateDoc(doc(ctx.firestore(), 'games', 'g1'), { status: 'finished' }));
    await assertFails(live('g1', 'alice', [2]));
  });

  test('A-21 : plus de droit quand la main passe', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      updateDoc(doc(ctx.firestore(), 'games', 'g1'), { current: 'bob' }));
    await assertFails(live('g1', 'alice', [2]));
    await assertSucceeds(live('g1', 'bob', [2]));
  });
});

describe('salons et présence (A-31, A-32)', () => {
  const table = {
    host: 'alice', members: ['alice', 'bob', 'carol'], status: 'lobby',
    seats: { alice: { status: 'joined' }, bob: { status: 'invited' }, carol: { status: 'invited' } },
  };
  beforeEach(() => env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'tables', 't1'), table);
    await setDoc(doc(ctx.firestore(), 'games', 'g1'),
      { players: ['alice', 'bob'], status: 'active', current: 'alice', turn: { locked: [] } });
  }));

  test('lecture du salon par ses membres seulement', async () => {
    await assertSucceeds(getDoc(doc(db('alice'), 'tables/t1')));
    await assertSucceeds(getDoc(doc(db('carol'), 'tables/t1')));
    await assertFails(getDoc(doc(db('dave'), 'tables/t1')));
    await assertSucceeds(getDocs(query(collection(db('bob'), 'tables'),
      where('members', 'array-contains', 'bob'))));
  });

  test('A-32 : aucune écriture directe dans un salon, pas même par l’hôte', async () => {
    await assertFails(setDoc(doc(db('alice'), 'tables/t2'), table));
    await assertFails(updateDoc(doc(db('alice'), 'tables/t1'), { status: 'started' }));
    await assertFails(updateDoc(doc(db('bob'), 'tables/t1'), { 'seats.bob.status': 'joined' }));
    await assertFails(updateDoc(doc(db('bob'), 'tables/t1'), { members: ['alice', 'bob', 'dave'] }));
    await assertFails(deleteDoc(doc(db('alice'), 'tables/t1')));
  });

  test('présence du salon : écrite par soi, lue par les membres', async () => {
    const mine = (uid) => doc(db(uid), 'tables/t1/presence', uid);
    await assertSucceeds(setDoc(mine('bob'), { lastSeen: serverTimestamp() }));
    await assertSucceeds(getDoc(doc(db('alice'), 'tables/t1/presence/bob')));
    await assertFails(getDoc(doc(db('dave'), 'tables/t1/presence/bob')));
    await assertFails(setDoc(doc(db('alice'), 'tables/t1/presence/bob'), { lastSeen: serverTimestamp() }));
    await assertFails(setDoc(mine('dave'), { lastSeen: serverTimestamp() }));
    await assertFails(setDoc(mine('bob'), { lastSeen: Timestamp.now() }));
    await assertFails(setDoc(mine('bob'), { lastSeen: serverTimestamp(), x: 1 }));
  });

  test('présence de la partie : écrite par soi, lue par les joueurs', async () => {
    await assertSucceeds(setDoc(doc(db('bob'), 'games/g1/presence/bob'), { lastSeen: serverTimestamp() }));
    await assertSucceeds(getDoc(doc(db('alice'), 'games/g1/presence/bob')));
    await assertFails(getDoc(doc(db('carol'), 'games/g1/presence/bob')));
    await assertFails(setDoc(doc(db('carol'), 'games/g1/presence/carol'), { lastSeen: serverTimestamp() }));
    await assertFails(setDoc(doc(db('alice'), 'games/g1/presence/bob'), { lastSeen: serverTimestamp() }));
  });
});

describe('chat chiffré (A-60 à A-69)', () => {
  const ctOk = 'A'.repeat(40);
  const message = (from, extra = {}) => ({
    from,
    sentAt: serverTimestamp(),
    nonce: 'bm9uY2Vub25jZW5vbmNl',
    ct: ctOk,
    eph: 'A'.repeat(43) + '=',
    keys: { dev1: 'wrapped1', dev2: 'wrapped2' },
    seenBy: [from],
    ...extra,
  });
  const setGame = (status = 'active', updatedAt = Timestamp.now()) =>
    env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'games', 'g1'), {
      players: ['alice', 'bob'], status, updatedAt,
    }));
  const msgRef = (uid, id = 'm1') => doc(db(uid), 'games/g1/chat', id);
  const seed = (id = 'm1') => env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), 'games/g1/chat', id), { ...message('alice'), sentAt: Timestamp.now() }));

  test('création : un joueur, en son nom, message bien formé', async () => {
    await setGame();
    await assertSucceeds(setDoc(msgRef('alice'), message('alice')));
    await assertFails(setDoc(msgRef('alice', 'm2'), message('bob')), 'usurpation');
    await assertFails(setDoc(msgRef('carol', 'm3'), message('carol')), 'pas joueur');
    await assertFails(setDoc(msgRef('alice', 'm4'), message('alice', { extra: 1 })));
    await assertFails(setDoc(msgRef('alice', 'm5'), message('alice', { ct: 'A'.repeat(1701) })));
    await assertFails(setDoc(msgRef('alice', 'm6'), message('alice', { keys: {} })));
    await assertFails(setDoc(msgRef('alice', 'm7'), message('alice', { sentAt: Timestamp.now() })));
    await assertFails(setDoc(msgRef('alice', 'm8'), message('alice', { seenBy: ['alice', 'bob'] })));
    await assertFails(setDoc(msgRef('alice', 'm9'), message('alice', { keys: Object.fromEntries(Array.from({ length: 41 }, (_, i) => [`d${i}`, 'x'])) })));
  });

  test('lecture par les joueurs seulement', async () => {
    await setGame();
    await seed();
    await assertSucceeds(getDoc(msgRef('bob')));
    await assertSucceeds(getDocs(collection(db('bob'), 'games/g1/chat')));
    await assertFails(getDoc(msgRef('carol')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'games/g1/chat/m1')));
  });

  test('partie terminée : écriture permise 5 min, puis refusée', async () => {
    await setGame('finished', Timestamp.fromMillis(Date.now() - 60 * 1000));
    await assertSucceeds(setDoc(msgRef('alice'), message('alice')));
    await setGame('finished', Timestamp.fromMillis(Date.now() - 6 * 60 * 1000));
    await assertFails(setDoc(msgRef('alice', 'm2'), message('alice')));
    await assertSucceeds(getDoc(msgRef('bob')), 'lecture encore possible avant le nettoyage');
  });

  test('mise à jour : seulement ajouter son propre uid à seenBy', async () => {
    await setGame();
    await seed();
    await assertFails(updateDoc(msgRef('carol'), { seenBy: ['alice', 'carol'] }));
    await assertFails(updateDoc(msgRef('bob'), { seenBy: ['alice', 'alice2'] }), 'uid d’un autre');
    await assertFails(updateDoc(msgRef('bob'), { seenBy: ['bob'] }), 'retire alice');
    await assertFails(updateDoc(msgRef('bob'), { seenBy: ['alice', 'bob'], ct: 'B'.repeat(40) }));
    await assertFails(updateDoc(msgRef('bob'), { ct: 'B'.repeat(40) }));
    await assertSucceeds(updateDoc(msgRef('bob'), { seenBy: ['alice', 'bob'] }));
    await assertFails(deleteDoc(msgRef('alice')));
  });

  test('appareils : lisibles par les connectés, écrits par leur propriétaire', async () => {
    const dev = (uid) => doc(db(uid), 'users/alice/chatDevices/dev1');
    const pub = { pub: 'A'.repeat(43) + '=', updatedAt: serverTimestamp() };
    await assertSucceeds(setDoc(dev('alice'), pub));
    await assertSucceeds(getDoc(dev('bob')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/alice/chatDevices/dev1')));
    await assertFails(setDoc(dev('bob'), pub));
    await assertFails(setDoc(dev('alice'), { ...pub, extra: 1 }));
    await assertFails(setDoc(dev('alice'), { ...pub, pub: 'court' }));
    await assertFails(setDoc(dev('alice'), { ...pub, updatedAt: Timestamp.now() }));
    await assertSucceeds(deleteDoc(dev('alice')));
  });
});
