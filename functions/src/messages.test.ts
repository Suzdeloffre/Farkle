import { strict as assert } from 'node:assert';
import { test } from 'node:test';

import {
  ANDROID_CHANNEL,
  TableDoc,
  buildMessage,
  duelTimeoutNotices,
  friendshipNotice,
  gameNotices,
  inviteNotice,
  tableNotices,
} from './messages';

const names: Record<string, string> = { a: 'Alice', b: 'Bob', c: 'Carl', d: 'Dana' };
const pseudoOf = (u: string) => names[u];

test("demande d'ami : notifie le destinataire", () => {
  const n = friendshipNotice(
    undefined,
    { users: ['a', 'b'], requester: 'a', status: 'pending' },
    pseudoOf,
  );
  assert.equal(n?.to, 'b');
  assert.match(n!.body, /Alice veut devenir votre ami/);
});

test("ami accepté : notifie le demandeur", () => {
  const n = friendshipNotice(
    { users: ['a', 'b'], requester: 'a', status: 'pending' },
    { users: ['a', 'b'], requester: 'a', status: 'accepted' },
    pseudoOf,
  );
  assert.equal(n?.to, 'a');
  assert.match(n!.body, /Bob a accepté/);
});

test("rien à annoncer pour une suppression", () => {
  assert.equal(
    friendshipNotice({ users: ['a', 'b'], requester: 'a', status: 'accepted' }, undefined, pseudoOf),
    null,
  );
});

test('invitation : le mode de celui qui invite est annoncé', () => {
  const n = inviteNotice(
    undefined,
    { from: 'a', to: 'b', fromDidactic: false, status: 'pending' },
    pseudoOf,
  );
  assert.equal(n?.to, 'b');
  assert.match(n!.body, /Alice vous défie.*mode strict/);
});

test('invitation acceptée ou refusée : notifie celui qui invite', () => {
  const before = { from: 'a', to: 'b', fromDidactic: true, status: 'pending' as const };
  const accepted = inviteNotice(before, { ...before, status: 'accepted', toDidactic: true }, pseudoOf);
  assert.equal(accepted?.to, 'a');
  assert.match(accepted!.body, /Bob a accepté.*aide didactique/);
  const declined = inviteNotice(before, { ...before, status: 'declined' }, pseudoOf);
  assert.match(declined!.body, /Bob a décliné/);
  assert.equal(inviteNotice(before, { ...before, status: 'cancelled' }, pseudoOf), null);
});



type G = Parameters<typeof gameNotices>[1];
const duel = (o: Partial<G>): G => ({
  players: ['a', 'b'], current: 'a', status: 'active', winner: null, lastEvent: null, ...o,
});
const group = (o: Partial<G>): G => ({
  kind: 'group', host: 'a', players: ['a', 'b', 'c'], removed: [], current: 'a',
  status: 'active', winner: null, askHostRemove: null, lastEvent: null, ...o,
});

test('A-22 : duel, prévient le joueur dont c’est le tour, ou de la fin', () => {
  const turn = gameNotices(duel({}), duel({ current: 'b' }), 'g1', pseudoOf);
  assert.equal(turn.length, 1);
  assert.equal(turn[0].to, 'b');
  assert.match(turn[0].body, /Votre tour contre Alice/);
  assert.equal(turn[0].data.gameId, 'g1');
  assert.deepEqual(gameNotices(duel({}), duel({}), 'g1', pseudoOf), [], 'même joueur : rien à chaque lancer');
  const won = gameNotices(duel({}), duel({ status: 'finished', winner: 'a' }), 'g1', pseudoOf);
  assert.deepEqual(won.map((n) => n.to), ['b']);
  assert.match(won[0].body, /Alice a gagné/);
  const quit = gameNotices(
    duel({ current: 'a' }),
    duel({ status: 'abandoned', winner: 'a', lastEvent: { type: 'abandoned', by: 'b' } }),
    'g1', pseudoOf,
  );
  assert.deepEqual(quit.map((n) => n.to), ['a']);
  assert.match(quit[0].body, /Bob a abandonné/);
});

test('A-22 : aucune notification à la création de la partie ni après sa fin', () => {
  assert.deepEqual(gameNotices(undefined, duel({}), 'g1', pseudoOf), []);
  assert.deepEqual(gameNotices(duel({ status: 'finished' }), duel({ status: 'finished' }), 'g1', pseudoOf), []);
});

test('A-33 : forfait de duel : annoncé aux deux joueurs par duelTimeoutNotices, pas par le déclencheur', () => {
  const after = duel({ status: 'abandoned', winner: 'b', lastEvent: { type: 'timeout', by: 'a' } });
  assert.deepEqual(gameNotices(duel({}), after, 'g1', pseudoOf), []);
  const n = duelTimeoutNotices(after, 'g1', pseudoOf);
  assert.deepEqual(n.map((x) => x.to).sort(), ['a', 'b']);
});

test('A-33 : groupe, tour expiré : question à l’hôte et tour du suivant', () => {
  const n = gameNotices(
    group({ current: 'b' }),
    group({ current: 'c', askHostRemove: 'b', lastEvent: { type: 'turnTimeout', by: 'b' } }),
    'g1', pseudoOf,
  );
  assert.deepEqual(n.map((x) => x.to), ['a', 'c']);
  assert.match(n[0].title, /Retirer Bob \?/);
  assert.match(n[1].body, /votre tour.*3 joueurs/);
  const same = gameNotices(
    group({ askHostRemove: 'b' }), group({ askHostRemove: 'b' }), 'g1', pseudoOf,
  );
  assert.deepEqual(same, [], 'la question n’est posée qu’une fois');
});

test('A-34 : fin de groupe : tout le monde est prévenu, sauf le gagnant qui vient de jouer', () => {
  const fin = group({ status: 'finished', winner: 'c', lastEvent: { type: 'won', by: 'c' } });
  const n = gameNotices(group({ current: 'c' }), fin, 'g1', pseudoOf);
  assert.deepEqual(n.map((x) => x.to), ['a', 'b']);
  assert.match(n[0].body, /Carl a gagné/);
  const n2 = gameNotices(group({ current: 'b' }), fin, 'g1', pseudoOf);
  assert.deepEqual(n2.map((x) => [x.to, x.title]), [['a', 'Partie terminée'], ['b', 'Partie terminée'], ['c', 'Victoire']]);
});

test('A-35 : joueur retiré prévenu ; dernier joueur resté gagne', () => {
  const removed = gameNotices(
    group({}),
    group({ removed: ['b'], lastEvent: { type: 'removed', by: 'b' } }),
    'g1', pseudoOf,
  );
  assert.deepEqual(removed.map((x) => x.to), ['b']);
  const last = gameNotices(
    group({ removed: ['b'] }),
    group({ removed: ['b', 'c'], status: 'abandoned', winner: 'a', lastEvent: { type: 'abandoned', by: 'c' } }),
    'g1', pseudoOf,
  );
  assert.deepEqual(last.map((x) => x.to), ['a']);
  assert.match(last[0].body, /Carl a quitté/);
});

test('A-30 : salon, invitation de groupe puis salon lancé', () => {
  const t: TableDoc = {
    host: 'a', members: ['a', 'b', 'c', 'd'],
    seats: {
      a: { status: 'joined', didactic: true }, b: { status: 'invited', didactic: null },
      c: { status: 'invited', didactic: null }, d: { status: 'invited', didactic: null },
    },
    pseudos: names, status: 'lobby', gameId: null,
  };
  const inv = tableNotices(undefined, t, 't1', pseudoOf);
  assert.deepEqual(inv.map((x) => x.to), ['b', 'c', 'd']);
  assert.match(inv[0].body, /Alice vous invite.*4 joueurs/);
  assert.equal(inv[0].data.tableId, 't1');
  const started: TableDoc = {
    ...t, status: 'started', gameId: 't1',
    seats: { ...t.seats, b: { status: 'joined', didactic: true }, c: { status: 'declined', didactic: null }, d: { status: 'removed', didactic: null } },
  };
  const go = tableNotices(t, started, 't1', pseudoOf);
  assert.deepEqual(go.map((x) => x.to), ['b']);
  assert.equal(go[0].data.gameId, 't1');
  assert.deepEqual(tableNotices(t, t, 't1', pseudoOf), []);
});

// A-56, A-57: payload construction
test('A-56 payload webpush, android et apns', () => {
  const m = buildMessage(
    { to: 'b', title: 'À vous de jouer', body: 'x', data: { screen: 'game', gameId: 'g1' } },
    ['t1'],
  );
  assert.equal(m.webpush.headers.Urgency, 'high');
  assert.equal(m.webpush.notification.tag, 'g1');
  assert.equal(m.webpush.fcmOptions.link, 'https://farkle-jeu.web.app/?screen=game&id=g1');
  assert.equal(m.android.priority, 'high');
  assert.equal(m.android.notification.channelId, ANDROID_CHANNEL);
  assert.deepEqual(m.data, { screen: 'game', gameId: 'g1' });
});

test("A-57 demande d'ami et invitation : lien et destinataire", () => {
  const f = friendshipNotice(
    undefined,
    { users: ['a', 'b'], requester: 'a', status: 'pending' },
    pseudoOf,
  )!;
  assert.equal(buildMessage(f, ['t']).webpush.fcmOptions.link, 'https://farkle-jeu.web.app/?screen=friends');
  const i = inviteNotice(
    undefined,
    { from: 'a', to: 'b', fromDidactic: true, status: 'pending' },
    pseudoOf,
  )!;
  assert.equal(i.to, 'b');
  assert.equal(buildMessage(i, ['t']).webpush.fcmOptions.link, 'https://farkle-jeu.web.app/?screen=invites');
});
