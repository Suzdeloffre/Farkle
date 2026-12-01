import { strict as assert } from 'node:assert';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, test } from 'node:test';

import {
  GameState,
  MoveError,
  applyMove,
  canRerollAll,
  forfeit,
  newGame,
  parseMove,
} from './game';
import { hasScoringDie, isValidSelection, scoreForDice } from './rules';

/** Dés prévus à l'avance. */
const scripted = (values: number[]) => {
  const queue = [...values];
  return () => {
    const v = queue.shift();
    if (v === undefined) throw new Error('plus de valeurs prévues');
    return v;
  };
};

const fails = (fn: () => unknown, code: string) =>
  assert.throws(fn, (e) => e instanceof MoveError && e.code === code);

describe('mêmes règles que l’appli (vectors.json)', () => {
  const vectors = JSON.parse(
    readFileSync(join(__dirname, '../../packages/farkle_rules/test/vectors.json'), 'utf8'),
  );
  test('scoreForDice', () => {
    for (const [d, s] of vectors.score) assert.equal(scoreForDice(d), s, String(d));
  });
  test('hasScoringDie', () => {
    for (const [d, s] of vectors.hasScoringDie) assert.equal(hasScoringDie(d), s, String(d));
  });
  test('isValidSelection', () => {
    for (const [d, s] of vectors.validSelection) assert.equal(isValidSelection(d), s, String(d));
  });
});

describe('partie en ligne', () => {
  const start = () => newGame(['alice', 'bob'], 'alice');

  test('tour complet : lancer, garder, relancer, banquer, au suivant', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0] }, scripted([5, 2, 3, 4, 6]));
    assert.equal(g.turn.turnScore, 100);
    assert.deepEqual(g.turn.locked, [0]);
    g = applyMove(g, 'alice', { type: 'bank', selection: [1] }, scripted([]));
    assert.equal(g.scores.alice, 150);
    assert.deepEqual(g.turns.alice, [150]);
    assert.equal(g.current, 'bob');
    assert.equal(g.round, 1);
    assert.deepEqual(g.lastEvent, { type: 'banked', by: 'alice', points: 150 });
    assert.equal(g.turn.phase, 'awaitingRoll');
  });

  test('bust : points perdus, dés montrés à l’adversaire, au suivant', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0] }, scripted([2, 3, 4, 6, 2]));
    assert.equal(g.scores.alice, 0);
    assert.deepEqual(g.turns.alice, [0]);
    assert.equal(g.current, 'bob');
    assert.deepEqual(g.lastEvent, { type: 'bust', by: 'alice', dice: [1, 2, 3, 4, 6, 2] });
  });

  test('le tour de table avance quand celui qui a commencé rejoue', () => {
    let g = newGame(['alice', 'bob'], 'bob');
    g = applyMove(g, 'bob', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'bob', { type: 'bank', selection: [0] }, scripted([]));
    assert.equal(g.round, 1, 'bob a commencé : alice joue encore le tour 1');
    g = applyMove(g, 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0] }, scripted([]));
    assert.equal(g.round, 2);
  });

  test('dés brûlants et relance gratuite', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([2, 2, 3, 3, 4, 6]));
    assert.ok(canRerollAll(g.turn));
    g = applyMove(g, 'alice', { type: 'rerollAll' }, scripted([1, 1, 1, 5, 5, 5]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0, 1, 2, 3, 4, 5] }, scripted([1, 2, 3, 4, 6, 6]));
    assert.equal(g.turn.turnScore, 1500);
    assert.deepEqual(g.turn.locked, []);
    assert.deepEqual(g.lastEvent, { type: 'hotDice', by: 'alice' });
    fails(() => applyMove(g, 'alice', { type: 'rerollAll' }, scripted([])), 'wrong-phase');
  });

  test('victoire à 4000 points', () => {
    const g0: GameState = { ...start(), scores: { alice: 3500, bob: 0 } };
    let g = applyMove(g0, 'alice', { type: 'roll' }, scripted([5, 5, 5, 2, 3, 4]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0, 1, 2] }, scripted([]));
    assert.equal(g.status, 'finished');
    assert.equal(g.winner, 'alice');
    fails(() => applyMove(g, 'bob', { type: 'roll' }, scripted([])), 'game-over');
  });

  test('coups interdits', () => {
    const g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    fails(() => applyMove(g, 'bob', { type: 'roll' }, scripted([])), 'not-your-turn');
    fails(() => applyMove(g, 'carol', { type: 'roll' }, scripted([])), 'not-a-player');
    fails(() => applyMove(g, 'alice', { type: 'roll' }, scripted([])), 'wrong-phase');
    fails(() => applyMove(g, 'alice', { type: 'bank', selection: [0, 1] }, scripted([])), 'invalid-selection');
    fails(() => applyMove(g, 'alice', { type: 'bank', selection: [0, 0] }, scripted([])), 'invalid-die');
    fails(() => applyMove(g, 'alice', { type: 'bank', selection: [7] }, scripted([])), 'invalid-die');
    fails(() => applyMove(g, 'alice', { type: 'bank', selection: [] }, scripted([])), 'nothing-to-bank');
    fails(() => applyMove(g, 'alice', { type: 'keepAndReroll', selection: [] }, scripted([])), 'invalid-selection');
  });

  test('abandon : l’autre joueur gagne, même hors de son tour', () => {
    const g = applyMove(start(), 'bob', { type: 'abandon' }, scripted([]));
    assert.equal(g.status, 'abandoned');
    assert.equal(g.winner, 'alice');
  });

  test('données reçues de l’appli vérifiées', () => {
    assert.deepEqual(parseMove({ type: 'bank', selection: [1, 2] }), { type: 'bank', selection: [1, 2] });
    assert.deepEqual(parseMove({ type: 'roll', selection: 'x' }), { type: 'roll' });
    fails(() => parseMove({ type: 'tricher' }), 'wrong-phase');
    fails(() => parseMove({ type: 'bank', selection: [0.5] }), 'invalid-die');
    fails(() => parseMove({ type: 'bank', selection: [0, 1, 2, 3, 4, 5, 0] }), 'invalid-die');
    fails(() => parseMove(null), 'wrong-phase');
  });

  test('délai dépassé : le joueur dont c’est le tour perd par forfait', () => {
    const g = forfeit(start(), 'alice', 'timeout');
    assert.equal(g.status, 'abandoned');
    assert.equal(g.winner, 'bob');
    assert.deepEqual(g.lastEvent, { type: 'timeout', by: 'alice' });
    fails(() => forfeit(g, 'bob', 'timeout'), 'game-over');
  });

  test('suites : grande suite = 6 dés de côté, petite suite + un 5', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([3, 1, 2, 6, 5, 4]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0, 1, 2, 3, 4, 5] }, scripted([1, 2, 3, 4, 5, 5]));
    assert.equal(g.turn.turnScore, 1500);
    assert.deepEqual(g.lastEvent, { type: 'hotDice', by: 'alice' });
    g = applyMove(g, 'alice', { type: 'bank', selection: [0, 1, 2, 3, 4, 5] }, scripted([]));
    assert.equal(g.scores.alice, 2050);
    const h = applyMove(start(), 'alice', { type: 'roll' }, scripted([2, 3, 4, 5, 6, 6]));
    fails(() => applyMove(h, 'alice', { type: 'bank', selection: [0, 1, 2, 3, 4, 5] }, scripted([])), 'invalid-selection');
  });
});
