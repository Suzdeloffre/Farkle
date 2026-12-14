import { strict as assert } from 'node:assert';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, test } from 'node:test';

import {
  GameState,
  MoveError,
  applyMove,
  canRerollAll,
  MAX_LOG_ENTRIES,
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
    assert.deepEqual(g.lastEvent, { type: 'bust', by: 'alice', dice: [1, 2, 3, 4, 6, 2], rolled: [2, 3, 4, 6, 2] });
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

describe('A-110 : dés relancés lors d’un bust', () => {
  const start = () => newGame(['alice', 'bob'], 'alice');

  test('A-110 rolled ne contient que les dés relancés', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0] }, scripted([2, 3, 4, 6, 2]));
    assert.deepEqual(g.lastEvent, {
      type: 'bust',
      by: 'alice',
      dice: [1, 2, 3, 4, 6, 2],
      rolled: [2, 3, 4, 6, 2],
    });
  });

  test('A-110 après dés chauds, rolled contient les 6 dés', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 1, 1, 5, 5, 5]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0, 1, 2, 3, 4, 5] }, scripted([2, 3, 4, 6, 2, 3]));
    assert.equal(g.lastEvent?.type, 'bust');
    assert.deepEqual(g.lastEvent, {
      type: 'bust',
      by: 'alice',
      dice: [2, 3, 4, 6, 2, 3],
      rolled: [2, 3, 4, 6, 2, 3],
    });
  });
});

describe('A-112 : journal des tours', () => {
  const start = () => newGame(['alice', 'bob'], 'alice');

  test('A-112 tour mis en banque : étapes et kept', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0] }, scripted([5, 2, 3, 4, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [1] }, scripted([]));
    assert.deepEqual(g.log, [
      {
        by: 'alice',
        round: 1,
        points: 150,
        outcome: 'banked',
        steps: [
          { dice: [1, 2, 3, 4, 6, 6], kept: [1] },
          { dice: [5, 2, 3, 4, 6], kept: [5] },
        ],
      },
    ]);
    assert.deepEqual(g.turn.steps, []);
  });

  test('A-112 bust : dernière étape = lancer perdant, kept vide', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0] }, scripted([2, 3, 4, 6, 2]));
    assert.deepEqual(g.log, [
      {
        by: 'alice',
        round: 1,
        points: 0,
        outcome: 'bust',
        steps: [
          { dice: [1, 2, 3, 4, 6, 6], kept: [1] },
          { dice: [2, 3, 4, 6, 2], kept: [] },
        ],
      },
    ]);
  });

  test('A-112 relance gratuite : kept vide sur le lancer relancé', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([2, 2, 3, 3, 4, 6]));
    g = applyMove(g, 'alice', { type: 'rerollAll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0] }, scripted([]));
    assert.deepEqual(g.log?.[0].steps, [
      { dice: [2, 2, 3, 3, 4, 6], kept: [] },
      { dice: [1, 2, 3, 4, 6, 6], kept: [1] },
    ]);
    assert.equal(g.log?.[0].points, 100);
  });

  test('A-112 dés chauds : le lancer suivant a les 6 dés', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 1, 1, 5, 5, 5]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0, 1, 2, 3, 4, 5] }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0] }, scripted([]));
    assert.deepEqual(g.log?.[0].steps, [
      { dice: [1, 1, 1, 5, 5, 5], kept: [1, 1, 1, 5, 5, 5] },
      { dice: [1, 2, 3, 4, 6, 6], kept: [1] },
    ]);
  });

  test('A-112 le tour de table est celui du tour joué', () => {
    let g = applyMove(start(), 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0] }, scripted([]));
    g = applyMove(g, 'bob', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'bob', { type: 'bank', selection: [0] }, scripted([]));
    g = applyMove(g, 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0] }, scripted([]));
    assert.deepEqual(g.log?.map((e) => [e.by, e.round]), [['alice', 1], ['bob', 1], ['alice', 2]]);
  });

  test('A-112 victoire : entrée banked ajoutée', () => {
    const g0: GameState = { ...start(), scores: { alice: 3500, bob: 0 } };
    let g = applyMove(g0, 'alice', { type: 'roll' }, scripted([5, 5, 5, 2, 3, 4]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [0, 1, 2] }, scripted([]));
    assert.equal(g.status, 'finished');
    assert.equal(g.log?.length, 1);
    assert.equal(g.log?.[0].outcome, 'banked');
    assert.equal(g.log?.[0].points, 500);
  });

  test('A-112 plafond de 30 entrées, les plus récentes gardées', () => {
    let g = start();
    for (let i = 0; i < MAX_LOG_ENTRIES + 5; i++) {
      const me = g.current;
      g = applyMove(g, me, { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
      g = applyMove(g, me, { type: 'bank', selection: [0] }, scripted([]));
      if (g.status !== 'active') break;
    }
    assert.equal(g.status, 'active');
    assert.equal(g.log?.length, MAX_LOG_ENTRIES);
    assert.equal(g.log?.[MAX_LOG_ENTRIES - 1].round, Math.ceil((MAX_LOG_ENTRIES + 5) / 2));
  });

  test('A-112 partie ancienne sans steps ni log : continue de marcher', () => {
    const old = start() as GameState;
    delete old.log;
    delete old.turn.steps;
    let g = applyMove(old, 'alice', { type: 'roll' }, scripted([1, 2, 3, 4, 6, 6]));
    g = applyMove(g, 'alice', { type: 'keepAndReroll', selection: [0] }, scripted([5, 2, 3, 4, 6]));
    g = applyMove(g, 'alice', { type: 'bank', selection: [1] }, scripted([]));
    assert.equal(g.scores.alice, 150);
    assert.equal(g.log?.length, 1);
    assert.deepEqual(g.log?.[0].steps.map((s) => s.kept), [[1], [5]]);
  });
});
