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
  deleteDoc,
  doc,
  getDoc,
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
