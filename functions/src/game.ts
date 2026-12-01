// Déroulement d'une partie en ligne à deux joueurs, sans Firestore :
// fonctions pures, testées dans game.test.ts. Portage de turn.dart et
// match.dart, avec les mêmes règles maison (relance gratuite si le premier
// lancer du tour ne marque rien, relance des 6 dés quand tout est de côté).

import {
  NUM_DICE,
  TARGET_SCORE,
  hasScoringDie,
  isValidSelection,
  scoreForDice,
} from './rules';

export type Phase = 'awaitingRoll' | 'choosing';

export type Turn = {
  dice: number[];
  /** Indices des dés mis de côté lors des lancers précédents du tour. */
  locked: number[];
  turnScore: number;
  phase: Phase;
  isFirstRoll: boolean;
};

/** Dernier événement marquant, pour l'affichage chez les deux joueurs. */
export type GameEvent =
  | { type: 'bust'; by: string; dice: number[] }
  | { type: 'banked'; by: string; points: number }
  | { type: 'hotDice'; by: string }
  | { type: 'won'; by: string; points: number }
  | { type: 'abandoned'; by: string }
  | { type: 'timeout'; by: string };

export type GameState = {
  players: [string, string];
  scores: Record<string, number>;
  /** Points de chaque tour (0 pour un bust), pour le tableau des scores. */
  turns: Record<string, number[]>;
  current: string;
  /** Joueur qui a commencé (tiré au sort) : le tour de table avance à son retour. */
  first: string;
  round: number;
  turn: Turn;
  status: 'active' | 'finished' | 'abandoned';
  winner: string | null;
  lastEvent: GameEvent | null;
};

export type Move =
  | { type: 'roll' }
  | { type: 'rerollAll' }
  | { type: 'keepAndReroll'; selection: number[] }
  | { type: 'bank'; selection: number[] }
  | { type: 'abandon' };

export type MoveErrorCode =
  | 'not-a-player'
  | 'game-over'
  | 'not-your-turn'
  | 'wrong-phase'
  | 'invalid-die'
  | 'invalid-selection'
  | 'nothing-to-bank';

export class MoveError extends Error {
  constructor(readonly code: MoveErrorCode) {
    super(code);
  }
}

export type DieRoller = () => number;

export function freshTurn(): Turn {
  return {
    dice: [1, 1, 1, 1, 1, 1],
    locked: [],
    turnScore: 0,
    phase: 'awaitingRoll',
    isFirstRoll: true,
  };
}

export function newGame(players: [string, string], first: string): GameState {
  if (!players.includes(first) || players[0] === players[1]) {
    throw new Error('joueurs invalides');
  }
  return {
    players,
    scores: { [players[0]]: 0, [players[1]]: 0 },
    turns: { [players[0]]: [], [players[1]]: [] },
    current: first,
    first,
    round: 1,
    turn: freshTurn(),
    status: 'active',
    winner: null,
    lastEvent: null,
  };
}

/** Règle maison : premier lancer du tour sans aucun dé qui marque. */
export function canRerollAll(t: Turn): boolean {
  return (
    t.phase === 'choosing' &&
    t.isFirstRoll &&
    t.turnScore === 0 &&
    !hasScoringDie(t.dice)
  );
}

function rollAll(roll: DieRoller): number[] {
  return Array.from({ length: NUM_DICE }, roll);
}

/** Vérifie une sélection d'indices et renvoie les points qu'elle rapporte. */
function scoreSelection(t: Turn, selection: number[]): number {
  const unique = new Set(selection);
  if (unique.size !== selection.length) throw new MoveError('invalid-die');
  for (const i of selection) {
    if (!Number.isInteger(i) || i < 0 || i >= NUM_DICE || t.locked.includes(i)) {
      throw new MoveError('invalid-die');
    }
  }
  const values = selection.map((i) => t.dice[i]);
  if (!isValidSelection(values)) throw new MoveError('invalid-selection');
  return scoreForDice(values);
}

function other(g: GameState, uid: string): string {
  return g.players[0] === uid ? g.players[1] : g.players[0];
}

/** Fin du tour du joueur courant : points enregistrés, victoire ou suite. */
function endTurn(g: GameState, points: number, event: GameEvent): GameState {
  const me = g.current;
  const total = g.scores[me] + points;
  const scores = { ...g.scores, [me]: total };
  const turns = { ...g.turns, [me]: [...g.turns[me], points] };
  if (total >= TARGET_SCORE) {
    return {
      ...g,
      scores,
      turns,
      status: 'finished',
      winner: me,
      lastEvent: { type: 'won', by: me, points },
    };
  }
  const next = other(g, me);
  return {
    ...g,
    scores,
    turns,
    current: next,
    // Le tour de table avance quand on revient au joueur qui a commencé.
    round: next === g.first ? g.round + 1 : g.round,
    turn: freshTurn(),
    lastEvent: event,
  };
}

/** Applique le coup d'un joueur. Lève MoveError si le coup est interdit. */
export function applyMove(
  g: GameState,
  uid: string,
  move: Move,
  roll: DieRoller,
): GameState {
  if (!g.players.includes(uid)) throw new MoveError('not-a-player');
  if (g.status !== 'active') throw new MoveError('game-over');

  if (move.type === 'abandon') return forfeit(g, uid, 'abandoned');

  if (g.current !== uid) throw new MoveError('not-your-turn');
  const t = g.turn;

  switch (move.type) {
    case 'roll': {
      if (t.phase !== 'awaitingRoll') throw new MoveError('wrong-phase');
      return {
        ...g,
        turn: { ...t, dice: rollAll(roll), phase: 'choosing', isFirstRoll: true },
      };
    }
    case 'rerollAll': {
      if (!canRerollAll(t)) throw new MoveError('wrong-phase');
      return { ...g, turn: { ...t, dice: rollAll(roll) } };
    }
    case 'keepAndReroll': {
      if (t.phase !== 'choosing') throw new MoveError('wrong-phase');
      const gained = scoreSelection(t, move.selection);
      let locked = [...t.locked, ...move.selection].sort((a, b) => a - b);
      const hotDice = locked.length === NUM_DICE;
      if (hotDice) locked = [];
      const dice = t.dice.map((v, i) => (locked.includes(i) ? v : roll()));
      const rolled = dice.filter((_, i) => !locked.includes(i));
      if (!hasScoringDie(rolled)) {
        return endTurn(g, 0, { type: 'bust', by: uid, dice });
      }
      return {
        ...g,
        turn: {
          dice,
          locked,
          turnScore: t.turnScore + gained,
          phase: 'choosing',
          isFirstRoll: false,
        },
        lastEvent: hotDice ? { type: 'hotDice', by: uid } : g.lastEvent,
      };
    }
    case 'bank': {
      if (t.phase !== 'choosing') throw new MoveError('wrong-phase');
      const gained =
        move.selection.length === 0 ? 0 : scoreSelection(t, move.selection);
      const total = t.turnScore + gained;
      if (total <= 0) throw new MoveError('nothing-to-bank');
      return endTurn(g, total, { type: 'banked', by: uid, points: total });
    }
  }
}

/** Vérifie la forme d'un coup reçu de l'appli (données non fiables). */
export function parseMove(data: unknown): Move {
  if (typeof data !== 'object' || data === null) throw new MoveError('wrong-phase');
  const d = data as Record<string, unknown>;
  const selection = (): number[] => {
    const s = d.selection ?? [];
    if (!Array.isArray(s) || s.length > NUM_DICE || !s.every((x) => Number.isInteger(x))) {
      throw new MoveError('invalid-die');
    }
    return s as number[];
  };
  switch (d.type) {
    case 'roll':
    case 'rerollAll':
    case 'abandon':
      return { type: d.type };
    case 'keepAndReroll':
    case 'bank':
      return { type: d.type, selection: selection() };
    default:
      throw new MoveError('wrong-phase');
  }
}

/**
 * Partie perdue par forfait : abandon volontaire, ou délai de jeu dépassé
 * (constaté par la tâche planifiée). L'autre joueur gagne.
 */
export function forfeit(
  g: GameState,
  loser: string,
  reason: 'abandoned' | 'timeout',
): GameState {
  if (!g.players.includes(loser)) throw new MoveError('not-a-player');
  if (g.status !== 'active') throw new MoveError('game-over');
  return {
    ...g,
    status: 'abandoned',
    winner: other(g, loser),
    lastEvent: { type: reason, by: loser },
  };
}
