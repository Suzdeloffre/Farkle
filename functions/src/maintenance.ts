// Tâche d'entretien, lancée toutes les 5 minutes par onSchedule (index.ts) :
// - délai de jeu : duel : rappel après 20 h sans jouer, forfait à 24 h ;
//   groupe : filet de sécurité du délai de 3 min (normalement un joueur appelle
//   claimTimeout avant) ;
// - chat : messages chiffrés des parties terminées depuis plus de 5 min ;
// - nettoyage : invitations de plus d'un jour, parties terminées depuis plus
//   de 7 jours (l'historique des joueurs reste), salons expirés, jetons de notification
//   inutilisés depuis 60 jours.
//
// Séparée des déclencheurs pour être testée sur l'émulateur
// (maintenance.emu.test.ts).

import { Firestore, Timestamp } from 'firebase-admin/firestore';

import { GROUP_TURN_LIMIT_SEC, applyTimeout, isTurnExpired } from './game';
import { GameDoc, commitGame } from './gamestore';
import { Notice, duelTimeoutNotices } from './messages';

const HOUR = 3600 * 1000;
const DAY = 24 * HOUR;

export const TURN_LIMIT = 24 * HOUR;
export const REMINDER_AFTER = 20 * HOUR;
export const INVITE_RETENTION = DAY;
export const GAME_RETENTION = 7 * DAY;
export const CHAT_RETENTION = 5 * 60 * 1000;
export const TOKEN_RETENTION = 60 * DAY;

export type MaintenanceReport = {
  reminded: number;
  forfeited: number;
  groupTimeouts: number;
  tablesDeleted: number;
  invitesDeleted: number;
  gamesDeleted: number;
  chatMessagesDeleted: number;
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
    groupTimeouts: 0,
    tablesDeleted: 0,
    invitesDeleted: 0,
    gamesDeleted: 0,
    chatMessagesDeleted: 0,
    tokensDeleted: 0,
  };

  // ── Délai de jeu : groupes (3 min) ────────────────────────────────────────
  const slowGroups = await db
    .collection('games')
    .where('kind', '==', 'group')
    .where('status', '==', 'active')
    .where('turnStartedAt', '<=', at(GROUP_TURN_LIMIT_SEC * 1000))
    .get();

  for (const doc of slowGroups.docs) {
    await db.runTransaction(async (tx) => {
      const g = (await tx.get(doc.ref)).data() as GameDoc | undefined;
      if (!g || g.kind !== 'group' || g.status !== 'active' || !g.turnStartedAt) return;
      if (!isTurnExpired(g, g.turnStartedAt.toMillis(), now.getTime())) return;
      commitGame(db, tx, doc.ref, g, { ...g, ...applyTimeout(g) });
      report.groupTimeouts++;
    });
  }

  // ── Délai de jeu : duels ──────────────────────────────────────────────────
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
      if (!g || g.kind === 'group' || g.status !== 'active' || !g.turnStartedAt) return;
      const waited = now.getTime() - g.turnStartedAt.toMillis();
      const late = g.current;
      const opponent = g.players.find((p) => p !== late)!;

      if (waited >= TURN_LIMIT) {
        const next: GameDoc = { ...g, ...applyTimeout(g) };
        commitGame(db, tx, doc.ref, g, next);
        report.forfeited++;
        notices.push(...duelTimeoutNotices(next, doc.id, (u) => g.pseudos[u]));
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

  // Chat : `updatedAt` est la date de fin (dernière écriture du serveur sur
  // une partie terminée). `chatPurged` évite de relire ces parties ensuite.
  const endedGames = await db
    .collection('games')
    .where('status', 'in', ['finished', 'abandoned'])
    .where('updatedAt', '<=', at(CHAT_RETENTION))
    .get();
  for (const g of endedGames.docs) {
    if (g.get('chatPurged') === true) continue;
    const msgs = await g.ref.collection('chat').get();
    report.chatMessagesDeleted += await deleteAll(db, msgs.docs.map((d) => d.ref));
    await g.ref.update({ chatPurged: true });
  }

  const oldGames = await db
    .collection('games')
    .where('status', 'in', ['finished', 'abandoned'])
    .where('updatedAt', '<=', at(GAME_RETENTION))
    .get();
  report.gamesDeleted = await deleteAll(db, oldGames.docs.map((d) => d.ref));

  const tables = await db
    .collection('tables')
    .where('expiresAt', '<=', Timestamp.fromDate(now))
    .get();
  for (const t of tables.docs) await db.recursiveDelete(t.ref); // salon et présence
  report.tablesDeleted = tables.size;

  const tokens = await db
    .collectionGroup('fcmTokens')
    .where('updatedAt', '<=', at(TOKEN_RETENTION))
    .get();
  report.tokensDeleted = await deleteAll(db, tokens.docs.map((d) => d.ref));

  return report;
}
