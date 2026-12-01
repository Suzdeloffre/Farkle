// Tâche d'entretien, lancée chaque heure par onSchedule (index.ts) :
// - délai de jeu : rappel au joueur après 20 h sans jouer, forfait à 24 h ;
// - nettoyage : invitations de plus d'un jour, parties terminées depuis plus
//   de 7 jours (l'historique des joueurs reste), jetons de notification
//   inutilisés depuis 60 jours.
//
// Séparée des déclencheurs pour être testée sur l'émulateur
// (maintenance.emu.test.ts).

import { FieldValue, Firestore, Timestamp, Transaction } from 'firebase-admin/firestore';

import { GameState, forfeit } from './game';
import { Notice } from './messages';

const HOUR = 3600 * 1000;
const DAY = 24 * HOUR;

export const TURN_LIMIT = 24 * HOUR;
export const REMINDER_AFTER = 20 * HOUR;
export const INVITE_RETENTION = DAY;
export const GAME_RETENTION = 7 * DAY;
export const TOKEN_RETENTION = 60 * DAY;

export type GameDoc = GameState & {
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

export type MaintenanceReport = {
  reminded: number;
  forfeited: number;
  invitesDeleted: number;
  gamesDeleted: number;
  tokensDeleted: number;
};

async function deleteAll(
  db: Firestore,
  refs: FirebaseFirestore.DocumentReference[],
): Promise<number> {
  for (let i = 0; i < refs.length; i += 400) {
    const batch = db.batch();
    for (const r of refs.slice(i, i + 400)) batch.delete(r);
    await batch.commit();
  }
  return refs.length;
}

export async function runMaintenance(
  db: Firestore,
  now: Date,
  send: (n: Notice) => Promise<void>,
): Promise<MaintenanceReport> {
  const at = (ms: number) => Timestamp.fromMillis(now.getTime() - ms);
  const report: MaintenanceReport = {
    reminded: 0,
    forfeited: 0,
    invitesDeleted: 0,
    gamesDeleted: 0,
    tokensDeleted: 0,
  };

  // ── Délai de jeu ──────────────────────────────────────────────────────────
  const late = await db
    .collection('games')
    .where('status', '==', 'active')
    .where('turnStartedAt', '<=', at(REMINDER_AFTER))
    .get();

  for (const doc of late.docs) {
    const notices: Notice[] = [];
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(doc.ref);
      const g = snap.data() as GameDoc | undefined;
      if (!g || g.status !== 'active' || !g.turnStartedAt) return;
      const waited = now.getTime() - g.turnStartedAt.toMillis();
      const late = g.current;
      const opponent = g.players.find((p) => p !== late)!;

      if (waited >= TURN_LIMIT) {
        const next: GameDoc = { ...g, ...forfeit(g, late, 'timeout') };
        tx.set(doc.ref, { ...next, updatedAt: FieldValue.serverTimestamp() });
        writeHistory(db, tx, doc.id, next);
        report.forfeited++;
        const data = { screen: 'game', gameId: doc.id };
        notices.push(
          {
            to: opponent,
            title: 'Victoire',
            body: `${g.pseudos[late]} n'a pas joué depuis 24 h : vous gagnez la partie.`,
            data,
          },
          {
            to: late,
            title: 'Partie perdue',
            body: `Délai de 24 h dépassé contre ${g.pseudos[opponent]}.`,
            data,
          },
        );
      } else if (!g.reminderSent) {
        tx.update(doc.ref, { reminderSent: true });
        report.reminded++;
        const hours = Math.max(1, Math.round((TURN_LIMIT - waited) / HOUR));
        notices.push({
          to: late,
          title: 'À vous de jouer',
          body: `Il vous reste ${hours} h pour jouer contre ${g.pseudos[opponent]}.`,
          data: { screen: 'game', gameId: doc.id },
        });
      }
    });
    for (const n of notices) await send(n);
  }

  // ── Nettoyage ─────────────────────────────────────────────────────────────
  const invites = await db
    .collection('invites')
    .where('createdAt', '<=', at(INVITE_RETENTION))
    .get();
  report.invitesDeleted = await deleteAll(db, invites.docs.map((d) => d.ref));

  const oldGames = await db
    .collection('games')
    .where('status', 'in', ['finished', 'abandoned'])
    .where('updatedAt', '<=', at(GAME_RETENTION))
    .get();
  report.gamesDeleted = await deleteAll(db, oldGames.docs.map((d) => d.ref));

  const tokens = await db
    .collectionGroup('fcmTokens')
    .where('updatedAt', '<=', at(TOKEN_RETENTION))
    .get();
  report.tokensDeleted = await deleteAll(db, tokens.docs.map((d) => d.ref));

  return report;
}
