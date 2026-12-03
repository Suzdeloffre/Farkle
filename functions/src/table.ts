// Salon d'une partie en groupe, sans Firestore : fonctions pures testées dans
// table.test.ts. Les callables (index.ts) lisent le document, appellent ces
// fonctions, puis écrivent le résultat dans une transaction.

import { TableDoc } from './messages';

export const MAX_PLAYERS = 6;
/** Durée de vie d'un salon : 1 h. */
export const TABLE_TTL_MS = 3600 * 1000;

export type TableErrorCode =
  | 'not-friend'
  | 'not-host'
  | 'too-many'
  | 'too-few'
  | 'invalid-invitees'
  | 'table-closed'
  | 'not-invited'
  | 'not-in-table'
  | 'not-enough-players'
  | 'not-asked';

/** Erreur métier : l'appli reçoit le code seul (failed-precondition). */
export class TableError extends Error {
  constructor(readonly code: TableErrorCode) {
    super(code);
  }
}

/** Identifiant d'une paire d'amis : uid triés, séparés par « _ » (comme les règles). */
export function pairId(a: string, b: string): string {
  return a < b ? `${a}_${b}` : `${b}_${a}`;
}

/** Vérifie la liste d'invités reçue de l'appli (données non fiables). */
export function parseInvitees(host: string, data: unknown): string[] {
  if (!Array.isArray(data) || !data.every((u) => typeof u === 'string' && u.length > 0 && !u.includes('/'))) {
    throw new TableError('invalid-invitees');
  }
  const invitees = data as string[];
  if (new Set(invitees).size !== invitees.length || invitees.includes(host)) {
    throw new TableError('invalid-invitees');
  }
  if (invitees.length < 1) throw new TableError('too-few');
  if (invitees.length > MAX_PLAYERS - 1) throw new TableError('too-many');
  return invitees;
}

export type NewTable = Omit<TableDoc, 'createdAt' | 'expiresAt'>;

/** Salon neuf : l'hôte a déjà rejoint, les invités sont en attente. */
export function buildTable(
  host: string,
  invitees: string[],
  didactic: boolean,
  pseudos: Record<string, string>,
): NewTable {
  const seats: NewTable['seats'] = { [host]: { status: 'joined', didactic } };
  for (const u of invitees) seats[u] = { status: 'invited', didactic: null };
  return {
    host,
    members: [host, ...invitees],
    seats,
    pseudos,
    status: 'lobby',
    gameId: null,
  };
}

/** Salon ouvert : en attente de joueurs et pas expiré. */
export function assertOpen(t: TableDoc, nowMs: number, expiresAtMs: number): void {
  if (t.status !== 'lobby' || nowMs >= expiresAtMs) throw new TableError('table-closed');
}

/** Réponse d'un invité : rejoint ou refuse. */
export function respond(
  t: TableDoc,
  uid: string,
  accept: boolean,
  didactic: boolean | undefined,
): TableDoc['seats'] {
  const seat = t.seats[uid];
  if (uid === t.host || !seat || seat.status === 'removed') throw new TableError('not-invited');
  return {
    ...t.seats,
    [uid]: accept
      ? { status: 'joined', didactic: didactic ?? true }
      : { status: 'declined', didactic: null },
  };
}

/** L'hôte retire un invité du salon. */
export function removeSeat(t: TableDoc, host: string, uid: string): TableDoc['seats'] {
  if (t.host !== host) throw new TableError('not-host');
  if (uid === t.host || !t.seats[uid]) throw new TableError('not-in-table');
  return { ...t.seats, [uid]: { status: 'removed', didactic: null } };
}

/**
 * Lancement : au moins 2 joueurs ayant rejoint (hôte compris) ; les autres
 * passent à « retiré ». Renvoie les places à jour et les joueurs de la partie.
 */
export function startPlan(
  t: TableDoc,
  host: string,
): { seats: TableDoc['seats']; joined: string[] } {
  if (t.host !== host) throw new TableError('not-host');
  const joined = t.members.filter((u) => t.seats[u]?.status === 'joined');
  if (joined.length < 2) throw new TableError('not-enough-players');
  const seats = { ...t.seats };
  for (const u of t.members) {
    if (!joined.includes(u)) seats[u] = { status: 'removed', didactic: null };
  }
  return { seats, joined };
}

/** Mélange de Fisher-Yates avec un générateur `randInt(n)` dans [0, n[. */
export function shuffle<T>(items: readonly T[], randInt: (n: number) => number): T[] {
  const a = [...items];
  for (let i = a.length - 1; i > 0; i--) {
    const j = randInt(i + 1);
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}
