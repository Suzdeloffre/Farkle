// Écriture d'une partie dans Firestore : document, écriture partielle et
// historique des joueurs. Partagé par index.ts (coups, délais, retraits) et
// maintenance.ts.

import {
  DocumentReference,
  FieldValue,
  Firestore,
  Timestamp,
  Transaction,
} from 'firebase-admin/firestore';

import { GameState, changedFields, ranking } from './game';

export type GameDoc = GameState & {
  host?: string;
  tableId?: string;
  pseudos: Record<string, string>;
  didactic: Record<string, boolean>;
  turnStartedAt?: Timestamp;
  reminderSent?: boolean;
};

/** Historique de chaque joueur : résultat et points, sans le détail des tours. */
export function writeHistory(
  db: Firestore,
  tx: Transaction,
  gameId: string,
  g: GameDoc,
): void {
  if (g.kind === 'group') {
    const order = ranking(g);
    const removed = g.removed ?? [];
    for (const me of g.players) {
      tx.set(db.doc(`users/${me}/history/${gameId}`), {
        kind: 'group',
        rank: order.indexOf(me) + 1,
        scores: g.scores,
        pseudos: g.pseudos,
        removed,
        won: g.winner === me,
        myScore: g.scores[me],
        myDidactic: g.didactic[me],
        abandoned: removed.includes(me),
        timeout: false,
        finishedAt: FieldValue.serverTimestamp(),
      });
    }
    return;
  }
  for (const me of g.players) {
    const opponent = g.players.find((p) => p !== me)!;
    tx.set(db.doc(`users/${me}/history/${gameId}`), {
      opponent,
      opponentPseudo: g.pseudos[opponent],
      won: g.winner === me,
      myScore: g.scores[me],
      opponentScore: g.scores[opponent],
      myDidactic: g.didactic[me],
      opponentDidactic: g.didactic[opponent],
      abandoned: g.status === 'abandoned',
      timeout: g.lastEvent?.type === 'timeout',
      finishedAt: FieldValue.serverTimestamp(),
    });
  }
}

/**
 * Enregistre le nouvel état d'une partie : `update` des seuls champs modifiés,
 * délai du tour remis à zéro quand la main change, historique à la fin.
 * À appeler dans une transaction, après toutes les lectures.
 */
export function commitGame(
  db: Firestore,
  tx: Transaction,
  ref: DocumentReference,
  before: GameDoc,
  after: GameDoc,
): void {
  const turnChanged = after.current !== before.current;
  tx.update(ref, {
    ...changedFields(before, after),
    updatedAt: FieldValue.serverTimestamp(),
    ...(turnChanged
      ? { turnStartedAt: FieldValue.serverTimestamp(), reminderSent: false }
      : {}),
  });
  if (after.status !== 'active') writeHistory(db, tx, ref.id, after);
}
