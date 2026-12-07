// Test de la tâche d'entretien sur l'émulateur Firestore. Lancer depuis la
// racine du projet :
//   firebase emulators:exec --only firestore --project demo-farkle \
//     "node --test functions/lib/maintenance.emu.js"

import { strict as assert } from 'node:assert';
import { before, beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { Firestore, Timestamp, getFirestore } from 'firebase-admin/firestore';

import { newGame } from './game';
import { Notice } from './messages';
import { runMaintenance } from './maintenance';

let db: Firestore;
// Heure réelle : les écritures du serveur sont horodatées avec elle.
const now = new Date();
const hoursAgo = (h: number) => Timestamp.fromMillis(now.getTime() - h * 3600 * 1000);
const daysAgo = (d: number) => hoursAgo(24 * d);

before(() => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error("À lancer avec l'émulateur Firestore (firebase emulators:exec).");
  }
  initializeApp({ projectId: 'demo-farkle' });
  db = getFirestore();
});

beforeEach(async () => {
  for (const c of await db.listCollections()) await db.recursiveDelete(c);
});

const game = (id: string, startedHoursAgo: number, extra: object = {}) =>
  db.doc(`games/${id}`).set({
    ...newGame(['alice', 'bob'], 'alice'),
    scores: { alice: 300, bob: 900 },
    pseudos: { alice: 'Alice', bob: 'Bob' },
    didactic: { alice: true, bob: false },
    turnStartedAt: hoursAgo(startedHoursAgo),
    reminderSent: false,
    updatedAt: hoursAgo(startedHoursAgo),
    ...extra,
  });

test('rappel après 20 h, une seule fois', async () => {
  await game('g1', 21);
  const sent: Notice[] = [];
  const r1 = await runMaintenance(db, now, async (n) => void sent.push(n));
  assert.equal(r1.reminded, 1);
  assert.equal(sent[0].to, 'alice');
  assert.match(sent[0].body, /Il vous reste 3 h pour jouer contre Bob/);
  const r2 = await runMaintenance(db, now, async () => {});
  assert.equal(r2.reminded, 0, 'pas de second rappel');
  assert.equal((await db.doc('games/g1').get()).get('status'), 'active');
});

test('forfait après 24 h : victoire de l’autre, historique des deux', async () => {
  await game('g1', 25);
  await game('g2', 2); // partie récente : intacte
  const sent: Notice[] = [];
  const r = await runMaintenance(db, now, async (n) => void sent.push(n));
  assert.equal(r.forfeited, 1);
  const g = (await db.doc('games/g1').get()).data()!;
  assert.equal(g.status, 'abandoned');
  assert.equal(g.winner, 'bob');
  assert.deepEqual(g.lastEvent, { type: 'timeout', by: 'alice' });
  const bob = (await db.doc('users/bob/history/g1').get()).data()!;
  assert.equal(bob.won, true);
  assert.equal(bob.timeout, true);
  assert.equal(bob.myScore, 900);
  assert.equal((await db.doc('users/alice/history/g1').get()).get('won'), false);
  assert.deepEqual(sent.map((n) => n.to).sort(), ['alice', 'bob']);
  assert.equal((await db.doc('games/g2').get()).get('status'), 'active');
});

test('nettoyage : vieilles invitations, parties terminées, jetons inutilisés', async () => {
  await db.doc('invites/old').set({ from: 'alice', to: 'bob', status: 'declined', createdAt: daysAgo(2) });
  await db.doc('invites/new').set({ from: 'alice', to: 'bob', status: 'pending', createdAt: hoursAgo(1) });
  await game('done-old', 0, { status: 'finished', updatedAt: daysAgo(8) });
  await game('done-new', 0, { status: 'finished', updatedAt: daysAgo(2) });
  await db.doc('users/bob/history/done-old').set({ won: true });
  await db.doc('users/alice/fcmTokens/old').set({ platform: 'web', updatedAt: daysAgo(61) });
  await db.doc('users/alice/fcmTokens/new').set({ platform: 'web', updatedAt: daysAgo(1) });

  const r = await runMaintenance(db, now, async () => {});
  assert.deepEqual(
    { i: r.invitesDeleted, g: r.gamesDeleted, t: r.tokensDeleted },
    { i: 1, g: 1, t: 1 },
  );
  assert.equal((await db.doc('invites/new').get()).exists, true);
  assert.equal((await db.doc('games/done-new').get()).exists, true);
  assert.equal((await db.doc('users/bob/history/done-old').get()).exists, true, "l'historique reste");
  assert.equal((await db.doc('users/alice/fcmTokens/new').get()).exists, true);
});

const groupGame = (id: string, startedMinutesAgo: number, extra: object = {}) =>
  db.doc(`games/${id}`).set({
    ...newGame(['alice', 'bob', 'carl'], 'alice', 'group'),
    host: 'alice',
    pseudos: { alice: 'Alice', bob: 'Bob', carl: 'Carl' },
    didactic: { alice: true, bob: true, carl: false },
    turnStartedAt: Timestamp.fromMillis(now.getTime() - startedMinutesAgo * 60_000),
    reminderSent: false,
    updatedAt: hoursAgo(0),
    ...extra,
  });

test('A-33 : groupe, filet de sécurité : tour à 0 après 3 min, question à l’hôte', async () => {
  await groupGame('t1', 4);
  await groupGame('t2', 1); // tour récent : intact
  const r = await runMaintenance(db, now, async () => {});
  assert.equal(r.groupTimeouts, 1);
  const g = (await db.doc('games/t1').get()).data()!;
  assert.equal(g.current, 'bob');
  assert.deepEqual(g.turns.alice, [0]);
  assert.equal(g.askHostRemove, 'alice');
  assert.equal(g.status, 'active');
  assert.equal((await db.doc('games/t2').get()).get('current'), 'alice');
  assert.equal(r.forfeited, 0, 'pas de forfait de 24 h pour un groupe');
});

test('A-35 : historique d’une partie en groupe : rang, scores, retirés', async () => {
  await groupGame('t1', 4, {
    scores: { alice: 4100, bob: 900, carl: 500 },
    removed: ['bob'],
    finalRound: { by: 'alice' },
    current: 'carl',
  });
  await runMaintenance(db, now, async () => {});
  const g = (await db.doc('games/t1').get()).data()!;
  assert.equal(g.status, 'finished');
  assert.equal(g.winner, 'alice');
  const bob = (await db.doc('users/bob/history/t1').get()).data()!;
  assert.deepEqual(
    { kind: bob.kind, rank: bob.rank, won: bob.won, removed: bob.removed },
    { kind: 'group', rank: 3, won: false, removed: ['bob'] },
  );
  assert.equal((await db.doc('users/alice/history/t1').get()).get('rank'), 1);
  assert.equal((await db.doc('users/carl/history/t1').get()).get('rank'), 2);
  assert.deepEqual((await db.doc('users/carl/history/t1').get()).get('scores'), g.scores);
});

test('nettoyage : salons expirés (et leur présence)', async () => {
  await db.doc('tables/old').set({ host: 'alice', members: ['alice'], expiresAt: hoursAgo(1) });
  await db.doc('tables/old/presence/alice').set({ lastSeen: hoursAgo(2) });
  await db.doc('tables/new').set({ host: 'alice', members: ['alice'], expiresAt: Timestamp.fromMillis(now.getTime() + 3600_000) });
  const r = await runMaintenance(db, now, async () => {});
  assert.equal(r.tablesDeleted, 1);
  assert.equal((await db.doc('tables/old').get()).exists, false);
  assert.equal((await db.doc('tables/old/presence/alice').get()).exists, false);
  assert.equal((await db.doc('tables/new').get()).exists, true);
});

test('A-60 : chat supprimé 5 min après la fin de la partie, pas avant', async () => {
  const minutesAgo = (m: number) => Timestamp.fromMillis(now.getTime() - m * 60 * 1000);
  const msg = (gameId: string, id: string) =>
    db.doc(`games/${gameId}/chat/${id}`).set({ from: 'alice', ct: 'x', seenBy: ['alice'] });
  await game('ended-old', 0, { status: 'finished', updatedAt: minutesAgo(6) });
  await game('ended-new', 0, { status: 'finished', updatedAt: minutesAgo(2) });
  await game('live', 0, { status: 'active', updatedAt: minutesAgo(60) });
  for (const g of ['ended-old', 'ended-new', 'live']) {
    await msg(g, 'm1');
    await msg(g, 'm2');
  }
  const r = await runMaintenance(db, now, async () => {});
  assert.equal(r.chatMessagesDeleted, 2);
  assert.equal((await db.collection('games/ended-old/chat').get()).size, 0);
  assert.equal((await db.collection('games/ended-new/chat').get()).size, 2, 'terminée depuis moins de 5 min');
  assert.equal((await db.collection('games/live/chat').get()).size, 2, 'partie active');
  // Deuxième passage : déjà purgée, rien à refaire.
  assert.equal((await runMaintenance(db, now, async () => {})).chatMessagesDeleted, 0);
});
