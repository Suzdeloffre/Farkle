// Déroulement d'une partie en ligne (duel ou groupe de 2 à 6), sans Firestore :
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

/** One roll of a turn: the dice rolled (only those) and the values set aside after it. */
export type TurnStep = { dice: number[]; kept: number[] };

/** One finished turn, kept for the score table. */
export type TurnLogEntry = {
  by: string;
  round: number;
  points: number;
  outcome: 'banked' | 'bust' | 'timeout';
  steps: TurnStep[];
};

/** Number of finished turns kept in `GameState.log`. */
export const MAX_LOG_ENTRIES = 30;

export type Turn = {
  dice: number[];
  /** Indices des dés mis de côté lors des lancers précédents du tour. */
  locked: number[];
  turnScore: number;
  phase: Phase;
  isFirstRoll: boolean;
  /** Rolls of the current turn (absent in old games = empty). */
  steps?: TurnStep[];
};

/** Dernier événement marquant, pour l'affichage chez les deux joueurs. */
export type GameEvent =
  | { type: 'bust'; by: string; dice: number[]; rolled: number[] }
  | { type: 'banked'; by: string; points: number }
  | { type: 'hotDice'; by: string }
  | { type: 'won'; by: string; points: number }
  | { type: 'abandoned'; by: string }
  | { type: 'timeout'; by: string }
  /** Groupe : tour passé à 0 après le délai. */
  | { type: 'turnTimeout'; by: string }
  /** Groupe : joueur retiré par l'hôte. */
  | { type: 'removed'; by: string }
  /** Groupe : `by` a atteint 4 000, dernier tour de table. */
  | { type: 'finalRound'; by: string; points: number };

export type GameKind = 'duel' | 'group';

/** Délai d'un tour : 24 h en duel, 3 min en groupe. */
export const DUEL_TURN_LIMIT_SEC = 86_400;
export const GROUP_TURN_LIMIT_SEC = 180;

export type GameState = {
  /** Absent = duel (parties créées avant les groupes). */
  kind?: GameKind;
  /** Ordre de jeu (2 à 6 joueurs). */
  players: string[];
  /** Joueurs retirés : ils ne jouent plus, leur score reste affiché. */
  removed?: string[];
  turnLimitSec?: number;
  /** Groupe : `by` a atteint 4 000 ; les joueurs restants du tour de table jouent. */
  finalRound?: { by: string } | null;
  /** Groupe : joueur dont le tour a expiré ; l'hôte doit répondre. */
  askHostRemove?: string | null;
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
  /** Finished turns, most recent last (at most MAX_LOG_ENTRIES). Absent in old games. */
  log?: TurnLogEntry[];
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
    steps: [],
  };
}

export function newGame(
  players: string[],
  first: string,
  kind: GameKind = 'duel',
): GameState {
  if (
    !players.includes(first) ||
    new Set(players).size !== players.length ||
    players.length < 2 ||
    players.length > 6 ||
    (kind === 'duel' && players.length !== 2)
  ) {
    throw new Error('joueurs invalides');
  }
  return {
    // Un duel garde exactement la forme d'avant (pas de champ de groupe).
    ...(kind === 'group'
      ? {
          kind,
          removed: [],
          turnLimitSec: GROUP_TURN_LIMIT_SEC,
          finalRound: null,
          askHostRemove: null,
        }
      : {}),
    players,
    scores: Object.fromEntries(players.map((p) => [p, 0])),
    turns: Object.fromEntries(players.map((p) => [p, [] as number[]])),
    current: first,
    first,
    round: 1,
    turn: freshTurn(),
    status: 'active',
    winner: null,
    lastEvent: null,
    log: [],
  };
}

export const isGroup = (g: GameState): boolean => g.kind === 'group';

/** Joueurs encore en jeu, dans l'ordre de jeu. */
export function activePlayers(g: GameState): string[] {
  const out = g.removed ?? [];
  return g.players.filter((p) => !out.includes(p));
}

/** Prochain joueur non retiré après `uid`, dans l'ordre de jeu. */
export function nextPlayer(g: GameState, uid: string): string {
  const out = g.removed ?? [];
  const n = g.players.length;
  const start = g.players.indexOf(uid);
  for (let k = 1; k <= n; k++) {
    const p = g.players[(start + k) % n];
    if (!out.includes(p)) return p;
  }
  return uid;
}

/** Premier joueur non retiré en partant de celui qui a commencé : le tour de table avance à son retour. */
function roundStarter(g: GameState): string {
  const out = g.removed ?? [];
  return out.includes(g.first) ? nextPlayer(g, g.first) : g.first;
}

/** Délai d'un tour en millisecondes (24 h pour les parties sans `turnLimitSec`). */
export function turnLimitMs(g: GameState): number {
  return (g.turnLimitSec ?? DUEL_TURN_LIMIT_SEC) * 1000;
}

/** Vrai si le tour a dépassé son délai (fonction pure : l'heure est fournie). */
export function isTurnExpired(
  g: GameState,
  turnStartedAtMs: number,
  nowMs: number,
): boolean {
  return nowMs - turnStartedAtMs >= turnLimitMs(g);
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

/** Classement final : gagnant, puis les autres joueurs par score, puis les retirés. */
export function ranking(g: GameState): string[] {
  const out = g.removed ?? [];
  const byScore = (a: string, b: string) =>
    g.scores[b] - g.scores[a] || g.players.indexOf(a) - g.players.indexOf(b);
  const staying = g.players.filter((p) => !out.includes(p)).sort(byScore);
  if (g.winner) staying.sort((a, b) => (a === g.winner ? -1 : b === g.winner ? 1 : 0));
  return [...staying, ...g.players.filter((p) => out.includes(p)).sort(byScore)];
}

/**
 * Fin du dernier tour d'un groupe : meilleur score parmi les joueurs restants.
 * Égalité : celui qui a déclenché le dernier tour gagne s'il est à égalité,
 * sinon le premier dans l'ordre de jeu.
 */
function groupWinner(g: GameState): string {
  const left = activePlayers(g);
  const best = Math.max(...left.map((p) => g.scores[p]));
  const tied = left.filter((p) => g.scores[p] === best);
  const by = g.finalRound?.by;
  return by && tied.includes(by) ? by : tied[0];
}

/** Passe la main au joueur suivant, ou termine un groupe en fin de dernier tour. */
function passTurn(
  g: GameState,
  event: GameEvent,
  nextOverride?: string,
): GameState {
  const next = nextOverride ?? nextPlayer(g, g.current);
  const newRound = next === roundStarter(g);
  if (isGroup(g) && g.finalRound && newRound) {
    const winner = groupWinner(g);
    return {
      ...g,
      status: 'finished',
      winner,
      askHostRemove: null,
      lastEvent: { type: 'won', by: winner, points: g.scores[winner] },
    };
  }
  return {
    ...g,
    current: next,
    // Le tour de table avance quand on revient au premier joueur non retiré.
    round: newRound ? g.round + 1 : g.round,
    turn: freshTurn(),
    lastEvent: event,
  };
}

/** Appends the finished turn of the current player to the log (capped). */
function withLog(
  g: GameState,
  points: number,
  outcome: TurnLogEntry['outcome'],
  steps: TurnStep[],
): GameState {
  const entry: TurnLogEntry = { by: g.current, round: g.round, points, outcome, steps };
  return { ...g, log: [...(g.log ?? []), entry].slice(-MAX_LOG_ENTRIES) };
}

/** Copy of the steps with the last one's `kept` filled in. */
function closeLastStep(steps: TurnStep[], keptValues: number[]): TurnStep[] {
  if (steps.length === 0) return steps;
  return [...steps.slice(0, -1), { ...steps[steps.length - 1], kept: keptValues }];
}

/** Fin du tour du joueur courant : points enregistrés, victoire ou suite. */
function endTurn(
  g: GameState,
  points: number,
  event: GameEvent,
  steps: TurnStep[],
  outcome: 'banked' | 'bust',
): GameState {
  const me = g.current;
  const total = g.scores[me] + points;
  const scores = { ...g.scores, [me]: total };
  const turns = { ...g.turns, [me]: [...g.turns[me], points] };
  const scored = withLog({ ...g, scores, turns }, points, outcome, steps);
  if (!isGroup(g)) {
    if (total >= TARGET_SCORE) {
      return {
        ...scored,
        status: 'finished',
        winner: me,
        lastEvent: { type: 'won', by: me, points },
      };
    }
    return passTurn(scored, event);
  }
  // Groupe : le premier à 4 000 déclenche un dernier tour pour les autres.
  if (total >= TARGET_SCORE && !g.finalRound) {
    return passTurn(
      { ...scored, finalRound: { by: me } },
      { type: 'finalRound', by: me, points },
    );
  }
  return passTurn(scored, event);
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

  if (isGroup(g) && (g.removed ?? []).includes(uid)) throw new MoveError('not-a-player');
  if (move.type === 'abandon') {
    return isGroup(g) ? leaveGroup(g, uid, 'abandoned') : forfeit(g, uid, 'abandoned');
  }

  if (g.current !== uid) throw new MoveError('not-your-turn');
  const t = g.turn;

  switch (move.type) {
    case 'roll': {
      if (t.phase !== 'awaitingRoll') throw new MoveError('wrong-phase');
      const dice = rollAll(roll);
      return {
        ...g,
        turn: {
          ...t,
          dice,
          phase: 'choosing',
          isFirstRoll: true,
          steps: [...(t.steps ?? []), { dice: [...dice], kept: [] }],
        },
      };
    }
    case 'rerollAll': {
      if (!canRerollAll(t)) throw new MoveError('wrong-phase');
      const dice = rollAll(roll);
      return {
        ...g,
        turn: { ...t, dice, steps: [...(t.steps ?? []), { dice: [...dice], kept: [] }] },
      };
    }
    case 'keepAndReroll': {
      if (t.phase !== 'choosing') throw new MoveError('wrong-phase');
      const gained = scoreSelection(t, move.selection);
      let locked = [...t.locked, ...move.selection].sort((a, b) => a - b);
      const hotDice = locked.length === NUM_DICE;
      if (hotDice) locked = [];
      const dice = t.dice.map((v, i) => (locked.includes(i) ? v : roll()));
      const rolled = dice.filter((_, i) => !locked.includes(i));
      const steps = [
        ...closeLastStep(t.steps ?? [], move.selection.map((i) => t.dice[i])),
        { dice: rolled, kept: [] as number[] },
      ];
      if (!hasScoringDie(rolled)) {
        return endTurn(g, 0, { type: 'bust', by: uid, dice, rolled }, steps, 'bust');
      }
      return {
        ...g,
        turn: {
          dice,
          locked,
          turnScore: t.turnScore + gained,
          phase: 'choosing',
          isFirstRoll: false,
          steps,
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
      const steps = closeLastStep(t.steps ?? [], move.selection.map((i) => t.dice[i]));
      return endTurn(g, total, { type: 'banked', by: uid, points: total }, steps, 'banked');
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

/**
 * Groupe : un joueur sort de la partie (abandon ou retrait par l'hôte).
 * La partie continue ; s'il n'en reste qu'un, il gagne.
 */
export function leaveGroup(
  g: GameState,
  uid: string,
  reason: 'abandoned' | 'removed',
): GameState {
  if (!g.players.includes(uid) || (g.removed ?? []).includes(uid)) {
    throw new MoveError('not-a-player');
  }
  if (g.status !== 'active') throw new MoveError('game-over');
  const event: GameEvent = { type: reason, by: uid };
  const left: GameState = {
    ...g,
    removed: [...(g.removed ?? []), uid],
    askHostRemove: g.askHostRemove === uid ? null : g.askHostRemove ?? null,
  };
  const staying = activePlayers(left);
  if (staying.length <= 1) {
    return { ...left, status: 'abandoned', winner: staying[0] ?? null, askHostRemove: null, lastEvent: event };
  }
  if (g.current !== uid) return { ...left, lastEvent: event };
  // C'était son tour : on passe au suivant (fin du dernier tour comprise).
  const nextOf = nextPlayer(left, uid);
  return passTurn({ ...left, current: uid }, event, nextOf);
}

/**
 * Délai du tour dépassé (le serveur a vérifié l'heure, voir isTurnExpired).
 * Groupe : le tour vaut 0, au suivant, et l'hôte doit dire s'il retire le
 * joueur. Duel : forfait.
 */
export function applyTimeout(g: GameState): GameState {
  if (g.status !== 'active') throw new MoveError('game-over');
  const late = g.current;
  if (!isGroup(g)) return forfeit(g, late, 'timeout');
  const turns = { ...g.turns, [late]: [...g.turns[late], 0] };
  const logged = withLog({ ...g, turns }, 0, 'timeout', g.turn.steps ?? []);
  const next = passTurn(logged, { type: 'turnTimeout', by: late });
  return next.status === 'active' ? { ...next, askHostRemove: late } : next;
}

/** Champs de `after` qui diffèrent de `before` : pour un `update` partiel. */
export function changedFields(
  before: Record<string, unknown>,
  after: Record<string, unknown>,
): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(after)) {
    if (v === undefined) continue;
    if (JSON.stringify(v) !== JSON.stringify(before[k])) out[k] = v;
  }
  return out;
}
