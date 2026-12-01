import { strict as assert } from 'node:assert';
import { test } from 'node:test';

import { friendshipNotice, gameNotice, inviteNotice } from './messages';

const names: Record<string, string> = { a: 'Alice', b: 'Bob' };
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



test('partie : prévient le joueur dont c’est le tour, ou de la fin', () => {
  const players = ['a', 'b'];
  const turn = gameNotice(
    { current: 'a', status: 'active' },
    { current: 'b', status: 'active', winner: null, players },
    'a', 'g1', pseudoOf,
  );
  assert.equal(turn?.to, 'b');
  assert.match(turn!.body, /Votre tour contre Alice/);
  assert.equal(turn?.data.gameId, 'g1');
  assert.equal(
    gameNotice({ current: 'a', status: 'active' }, { current: 'a', status: 'active', winner: null, players }, 'a', 'g1', pseudoOf),
    null,
    'même joueur : pas de notification à chaque lancer',
  );
  const won = gameNotice({ current: 'a', status: 'active' }, { current: 'a', status: 'finished', winner: 'a', players }, 'a', 'g1', pseudoOf);
  assert.equal(won?.to, 'b');
  assert.match(won!.body, /Alice a gagné/);
  const quit = gameNotice({ current: 'a', status: 'active' }, { current: 'a', status: 'abandoned', winner: 'a', players }, 'b', 'g1', pseudoOf);
  assert.equal(quit?.to, 'a');
  assert.match(quit!.body, /Bob a abandonné/);
});
