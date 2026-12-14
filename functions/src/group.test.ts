// Parties en groupe (2 à 6 joueurs), délais et salons : logique pure.

import { strict as assert } from 'node:assert';
import { describe, test } from 'node:test';

import {
  GameState,
  MoveError,
  applyMove,
  applyTimeout,
  changedFields,
  isTurnExpired,
  leaveGroup,
  newGame,
  ranking,
} from './game';
import { TableDoc } from './messages';
import {
  TableError,
  assertOpen,
  buildTable,
  pairId,
  parseInvitees,
  removeSeat,
  respond,
  shuffle,
  startPlan,
} from './table';

const scripted = (values: number[]) => {
  const queue = [...values];
  return () => {
    const v = queue.shift();
    if (v === undefined) throw new Error('plus de valeurs prévues');
    return v;
  };
};

const fails = (fn: () => unknown, code: string) =>
  assert.throws(fn, (e) => (e instanceof MoveError || e instanceof TableError) && e.code === code);

/** Le joueur courant lance puis banque 150 points (1 + 5 garde les autres dés). */
const bank150 = (g: GameState): GameState => {
  const me = g.current;
  const g1 = applyMove(g, me, { type: 'roll' }, scripted([1, 5, 2, 3, 4, 6]));
  return applyMove(g1, me, { type: 'bank', selection: [0, 1] }, scripted([]));
};

/** Le joueur courant passe son tour avec 0 point (bust). */
const bust = (g: GameState): GameState => {
  const me = g.current;
  const g1 = applyMove(g, me, { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
  return applyMove(g1, me, { type: 'keepAndReroll', selection: [0] }, scripted([2, 3, 4, 6, 2]));
};

const trio = (extra: Partial<GameState> = {}): GameState => ({
  ...newGame(['a', 'b', 'c'], 'a', 'group'),
  ...extra,
});

describe('groupe : déroulement', () => {
  test('A-34 : à 4000, les joueurs restants du tour de table jouent, puis le meilleur gagne', () => {
    let g = trio({ scores: { a: 0, b: 3900, c: 0 } });
    g = bust(g); // a
    g = bank150(g); // b atteint 4050 : dernier tour
    assert.equal(g.status, 'active');
    assert.deepEqual(g.finalRound, { by: 'b' });
    assert.equal(g.current, 'c');
    assert.equal(g.lastEvent?.type, 'finalRound');
    g = bank150(g); // c : le tour de table est fini (retour à a)
    assert.equal(g.status, 'finished');
    assert.equal(g.winner, 'b');
  });

  test('A-34 : un joueur qui précède celui à 4000 peut ne pas rejouer ; un suivant peut le dépasser', () => {
    let g = trio({ scores: { a: 3900, b: 0, c: 3950 } });
    g = bank150(g); // a : 4050, dernier tour, b et c jouent encore
    assert.equal(g.status, 'active');
    g = bank150(g); // b
    g = bank150(g); // c : 4100 > 4050
    assert.equal(g.status, 'finished');
    assert.equal(g.winner, 'c');
    assert.equal(g.round, 1, 'la partie est finie : le tour n’avance pas');
  });

  test('A-34 : égalité, celui qui a déclenché le dernier tour gagne', () => {
    let g = trio({ scores: { a: 0, b: 3900, c: 3900 } });
    // b déclenche (4050), c rattrape exactement 4050 avec +150.
    g = bust(g); // a
    g = bank150(g); // b : 4050
    g = bank150(g); // c : 4050
    assert.equal(g.status, 'finished');
    assert.equal(g.winner, 'b');
  });

  test('A-34 : égalité sans le déclencheur, le premier dans l’ordre de jeu gagne', () => {
    // c a déclenché le dernier tour puis a été retiré ; a et b sont à égalité.
    let g = trio({
      scores: { a: 4000, b: 4000, c: 4200 },
      removed: ['c'],
      finalRound: { by: 'c' },
    });
    g = bust(g); // a
    g = bust(g); // b : retour à a, fin
    assert.equal(g.status, 'finished');
    assert.equal(g.winner, 'a');
  });

  test('A-35 : abandon en groupe = sortie, la partie continue', () => {
    let g = trio();
    g = applyMove(g, 'b', { type: 'abandon' }, scripted([]));
    assert.equal(g.status, 'active');
    assert.deepEqual(g.removed, ['b']);
    fails(() => applyMove(g, 'b', { type: 'abandon' }, scripted([])), 'not-a-player');
    g = bust(g); // a joue, le suivant saute b
    assert.equal(g.current, 'c');
  });

  test('A-35 : un joueur retiré à son tour : la main passe, il ne reste qu’un joueur = il gagne', () => {
    let g = trio();
    g = leaveGroup(g, 'a', 'removed');
    assert.equal(g.current, 'b');
    assert.equal(g.status, 'active');
    g = leaveGroup(g, 'c', 'removed');
    assert.equal(g.status, 'abandoned');
    assert.equal(g.winner, 'b');
  });

  test('A-35 : classement, les retirés en dernier', () => {
    let g = trio({ scores: { a: 100, b: 900, c: 500 } });
    g = leaveGroup(g, 'b', 'removed');
    g = { ...g, status: 'finished', winner: 'c' };
    assert.deepEqual(ranking(g), ['c', 'a', 'b']);
  });

  test('A-35 : le tour de table avance au retour du premier joueur non retiré', () => {
    let g = trio();
    g = leaveGroup(g, 'a', 'removed'); // le premier joueur sort en plein tour : b ouvre le tour 2
    assert.equal(g.current, 'b');
    assert.equal(g.round, 2);
    g = bust(g); // b
    assert.equal(g.current, 'c');
    assert.equal(g.round, 2);
    g = bust(g); // c : retour à b, premier joueur non retiré
    assert.equal(g.current, 'b');
    assert.equal(g.round, 3);
  });

  test('A-36 : un duel garde la forme et les règles d’avant', () => {
    const g = newGame(['a', 'b'], 'a');
    assert.equal(g.kind, undefined);
    assert.equal(g.removed, undefined);
    assert.equal('finalRound' in g, false);
    const won = applyMove(
      { ...g, scores: { a: 3900, b: 3950 } },
      'a', { type: 'roll' }, scripted([1, 5, 2, 3, 4, 6]),
    );
    const end = applyMove(won, 'a', { type: 'bank', selection: [0, 1] }, scripted([]));
    assert.equal(end.status, 'finished', 'victoire immédiate à 4000 en duel');
    assert.equal(end.winner, 'a');
    const quit = applyMove(g, 'b', { type: 'abandon' }, scripted([]));
    assert.equal(quit.winner, 'a');
  });

  test('un groupe compte 2 à 6 joueurs', () => {
    assert.throws(() => newGame(['a'], 'a', 'group'));
    assert.throws(() => newGame(['a', 'b', 'c', 'd', 'e', 'f', 'g'], 'a', 'group'));
    assert.throws(() => newGame(['a', 'b', 'c'], 'a'), 'un duel a deux joueurs');
    assert.equal(newGame(['a', 'b', 'c', 'd', 'e', 'f'], 'c', 'group').current, 'c');
  });
});

describe('délai de tour', () => {
  test('A-33 : groupe, tour à 0, joueur suivant, question à l’hôte', () => {
    const g = applyTimeout(trio());
    assert.equal(g.status, 'active');
    assert.deepEqual(g.turns.a, [0]);
    assert.equal(g.scores.a, 0);
    assert.equal(g.current, 'b');
    assert.equal(g.askHostRemove, 'a');
    assert.deepEqual(g.lastEvent, { type: 'turnTimeout', by: 'a' });
  });

  test('A-33 : le délai est de 3 min en groupe, 24 h en duel', () => {
    assert.equal(trio().turnLimitSec, 180);
    assert.equal(isTurnExpired(trio(), 0, 179_999), false);
    assert.equal(isTurnExpired(trio(), 0, 180_000), true);
    const duel = newGame(['a', 'b'], 'a');
    assert.equal(isTurnExpired(duel, 0, 3_600_000), false);
    assert.equal(isTurnExpired(duel, 0, 86_400_000), true);
  });

  test('A-33 : duel, forfait comme avant', () => {
    const g = applyTimeout(newGame(['a', 'b'], 'a'));
    assert.equal(g.status, 'abandoned');
    assert.equal(g.winner, 'b');
    assert.deepEqual(g.lastEvent, { type: 'timeout', by: 'a' });
  });

  test('A-33 : timeout du dernier joueur du dernier tour : la partie se termine', () => {
    const g = applyTimeout({
      ...trio({ scores: { a: 4100, b: 200, c: 0 } }),
      current: 'c',
      finalRound: { by: 'a' },
    });
    assert.equal(g.status, 'finished');
    assert.equal(g.winner, 'a');
    assert.equal(g.askHostRemove, null);
  });

  test('A-33 : après un retrait demandé, la question est effacée', () => {
    let g = applyTimeout(trio());
    g = leaveGroup(g, 'a', 'removed');
    assert.equal(g.askHostRemove, null);
    assert.deepEqual(g.removed, ['a']);
    assert.equal(g.current, 'b');
  });
});

describe('écritures partielles', () => {
  test('A-24 : seuls les champs modifiés sont renvoyés', () => {
    const before = newGame(['a', 'b'], 'a');
    const after = applyMove(before, 'a', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    const diff = changedFields(before as never, after as never);
    assert.deepEqual(Object.keys(diff), ['turn']);
    assert.deepEqual(changedFields({ x: 1, y: [1] }, { x: 1, y: [1], z: undefined }), {});
  });
});

describe('salons', () => {
  const names = { h: 'Hôte', a: 'Ana', b: 'Ben', c: 'Cat' };
  const table = (): TableDoc => ({
    ...buildTable('h', ['a', 'b', 'c'], false, names),
    expiresAt: undefined,
  });

  test('A-30 : invités : 1 à 5, sans doublon ni l’hôte', () => {
    assert.deepEqual(parseInvitees('h', ['a']), ['a']);
    fails(() => parseInvitees('h', []), 'too-few');
    fails(() => parseInvitees('h', ['a', 'b', 'c', 'd', 'e', 'f']), 'too-many');
    fails(() => parseInvitees('h', ['a', 'a']), 'invalid-invitees');
    fails(() => parseInvitees('h', ['h']), 'invalid-invitees');
    fails(() => parseInvitees('h', 'a'), 'invalid-invitees');
    fails(() => parseInvitees('h', ['a/b']), 'invalid-invitees');
  });

  test('A-30 : l’identifiant d’amitié est le même que dans les règles', () => {
    assert.equal(pairId('bob', 'alice'), 'alice_bob');
    assert.equal(pairId('alice', 'bob'), 'alice_bob');
  });

  test('A-31 : l’hôte a rejoint, les invités attendent, 2 joueurs suffisent à lancer', () => {
    const t = table();
    assert.equal(t.seats.h.status, 'joined');
    assert.equal(t.seats.a.status, 'invited');
    assert.deepEqual(t.members, ['h', 'a', 'b', 'c']);
    fails(() => startPlan(t, 'h'), 'not-enough-players');
    const seats = respond(t, 'a', true, false);
    const plan = startPlan({ ...t, seats: respond({ ...t, seats }, 'b', false, undefined) }, 'h');
    assert.deepEqual(plan.joined, ['h', 'a']);
    assert.equal(plan.seats.b.status, 'removed', 'celui qui a refusé n’est pas dans la partie');
    assert.equal(plan.seats.c.status, 'removed', 'ceux qui n’ont pas répondu sont retirés');
  });

  test('A-31 : l’hôte retire un invité', () => {
    const seats = removeSeat(table(), 'h', 'a');
    assert.equal(seats.a.status, 'removed');
    fails(() => removeSeat(table(), 'h', 'h'), 'not-in-table');
    fails(() => removeSeat(table(), 'h', 'inconnu'), 'not-in-table');
  });

  test('A-32 : un non-hôte ne lance ni ne retire', () => {
    const t = { ...table(), seats: respond(table(), 'a', true, true) };
    fails(() => startPlan(t, 'a'), 'not-host');
    fails(() => removeSeat(t, 'a', 'b'), 'not-host');
  });

  test('salon fermé ou expiré : plus de réponse possible', () => {
    const t = table();
    assertOpen(t, 1000, 2000);
    fails(() => assertOpen(t, 2000, 2000), 'table-closed');
    fails(() => assertOpen({ ...t, status: 'cancelled' }, 0, 2000), 'table-closed');
    fails(() => respond(t, 'h', true, true), 'not-invited');
    fails(() => respond(t, 'zoe', true, true), 'not-invited');
  });

  test('l’ordre de jeu est mélangé sans perdre de joueur', () => {
    const out = shuffle(['h', 'a', 'b', 'c'], (n) => n - 1);
    assert.deepEqual([...out].sort(), ['a', 'b', 'c', 'h']);
  });
});

describe('A-112 : journal, délai de groupe', () => {
  test('A-112 délai : entrée timeout à 0 avec les étapes en cours', () => {
    let g = trio();
    g = applyMove(g, 'a', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyTimeout(g);
    assert.deepEqual(g.log, [
      {
        by: 'a',
        round: 1,
        points: 0,
        outcome: 'timeout',
        steps: [{ dice: [1, 2, 3, 4, 6, 6], kept: [] }],
      },
    ]);
    assert.equal(g.current, 'b');
  });

  test('A-112 délai sans lancer : étapes vides ; abandon : pas d’entrée', () => {
    let g = applyTimeout(trio());
    assert.deepEqual(g.log?.[0].steps, []);
    g = leaveGroup(g, 'c', 'abandoned');
    assert.equal(g.log?.length, 1);
  });

  test('A-112 mise en banque et bust en groupe', () => {
    let g = bank150(trio());
    g = bust(g);
    assert.deepEqual(g.log?.map((e) => [e.by, e.outcome, e.points]), [
      ['a', 'banked', 150],
      ['b', 'bust', 0],
    ]);
  });
});
