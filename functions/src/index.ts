// Cloud Functions du Farkle.
//
// - Notifications push (demandes d'ami, invitations, parties), déclenchées
//   par les écritures Firestore déjà vérifiées par les règles de sécurité.
// - Parties en ligne : le serveur fait foi. Il crée la partie quand une
//   invitation est acceptée, tire les dés et valide chaque coup (playMove).
//   Les règles Firestore interdisent toute écriture directe dans une partie.

import { randomInt } from 'node:crypto';

import { initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { logger } from 'firebase-functions';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { HttpsError, onCall } from 'firebase-functions/v2/https';

import { MoveError, applyMove, newGame, parseMove } from './game';
import { GameDoc, runMaintenance, writeHistory } from './maintenance';
import {
  FriendshipDoc,
  InviteDoc,
  Notice,
  friendshipNotice,
  gameNotice,
  inviteNotice,
} from './messages';

initializeApp();
// Même région que la base Firestore (Paris).
setGlobalOptions({ region: 'europe-west9', maxInstances: 10 });

const db = getFirestore();

/** Dé à 6 faces, tiré avec un générateur aléatoire cryptographique. */
const secureDie = () => randomInt(1, 7);

async function pseudos(uids: string[]): Promise<Map<string, string>> {
  const snaps = await db.getAll(...uids.map((u) => db.doc(`users/${u}`)));
  return new Map(
    snaps.map((s) => [s.id, (s.get('pseudo') as string | undefined) ?? 'Un joueur']),
  );
}

/** Envoie la notification sur tous les appareils du destinataire. */
async function send(notice: Notice): Promise<void> {
  const tokensRef = db.collection(`users/${notice.to}/fcmTokens`);
  const tokens = (await tokensRef.get()).docs.map((d) => d.id);
  if (tokens.length === 0) return;

  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title: notice.title, body: notice.body },
    data: notice.data,
  });

  // Jetons expirés ou désinstallés : on les retire.
  const stale = res.responses.flatMap((r, i) =>
    r.error?.code === 'messaging/registration-token-not-registered' ||
    r.error?.code === 'messaging/invalid-registration-token'
      ? [tokens[i]]
      : [],
  );
  await Promise.all(stale.map((t) => tokensRef.doc(t).delete()));
  const errors = res.responses.flatMap((r) => (r.error ? [r.error.code] : []));
  logger.info('notification envoyée', {
    to: notice.to,
    success: res.successCount,
    removed: stale.length,
    errors,
  });
}

// ── Amis ─────────────────────────────────────────────────────────────────────

export const onFriendshipWritten = onDocumentWritten(
  'friendships/{pair}',
  async (event) => {
    const before = event.data?.before.data() as FriendshipDoc | undefined;
    const after = event.data?.after.data() as FriendshipDoc | undefined;
    if (!after) return;
    const names = await pseudos(after.users);
    const notice = friendshipNotice(before, after, (u) => names.get(u)!);
    if (notice) await send(notice);
  },
);

// ── Invitations : notification, et création de la partie à l'acceptation ──

export const onInviteWritten = onDocumentWritten(
  'invites/{id}',
  async (event) => {
    const before = event.data?.before.data() as InviteDoc | undefined;
    const after = event.data?.after.data() as InviteDoc | undefined;
    if (!after) return;
    const names = await pseudos([after.from, after.to]);

    if (before?.status === 'pending' && after.status === 'accepted') {
      await createGame(event.params.id, after, names);
    }
    const notice = inviteNotice(before, after, (u) => names.get(u)!);
    if (notice) await send(notice);
  },
);

/** Crée la partie (identifiant = celui de l'invitation), une seule fois. */
async function createGame(
  inviteId: string,
  invite: InviteDoc,
  names: Map<string, string>,
): Promise<void> {
  const ref = db.doc(`games/${inviteId}`);
  const players: [string, string] = [invite.from, invite.to];
  const first = players[randomInt(2)];
  await db.runTransaction(async (tx) => {
    if ((await tx.get(ref)).exists) return; // déclencheur rejoué
    tx.create(ref, {
      ...newGame(players, first),
      pseudos: { [invite.from]: names.get(invite.from), [invite.to]: names.get(invite.to) },
      didactic: { [invite.from]: invite.fromDidactic, [invite.to]: invite.toDidactic ?? true },
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      // Début du délai de 24 h du joueur dont c'est le tour.
      turnStartedAt: FieldValue.serverTimestamp(),
      reminderSent: false,
    });
  });
  logger.info('partie créée', { gameId: inviteId, first });
}

// ── Coups ───────────────────────────────────────────────────────────────────

/**
 * Joue un coup : { gameId, move: { type, selection? } }.
 * Seul le joueur dont c'est le tour peut jouer (sauf abandon) ; tout coup
 * interdit est refusé sans rien modifier.
 */
export const playMove = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Connexion requise.');
  // App Check en observation : on note les appels sans jeton valide avant
  // d'activer le blocage (enforceAppCheck: true).
  if (!request.app) logger.warn('playMove sans jeton App Check', { uid });
  const data = (request.data ?? {}) as { gameId?: unknown; move?: unknown };
  const gameId = data.gameId;
  if (typeof gameId !== 'string' || gameId.length === 0 || gameId.includes('/')) {
    throw new HttpsError('invalid-argument', 'Partie inconnue.');
  }

  const ref = db.doc(`games/${gameId}`);
  let before: GameDoc | undefined;
  let after: GameDoc | undefined;
  try {
    const move = parseMove(data.move);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) throw new HttpsError('not-found', 'Partie inconnue.');
      const current = snap.data() as GameDoc;
      const next: GameDoc = { ...current, ...applyMove(current, uid, move, secureDie) };
      const turnChanged = next.current !== current.current;
      tx.set(ref, {
        ...next,
        updatedAt: FieldValue.serverTimestamp(),
        // Nouveau tour : le délai de 24 h repart de zéro.
        ...(turnChanged
          ? { turnStartedAt: FieldValue.serverTimestamp(), reminderSent: false }
          : {}),
      });
      if (next.status !== 'active') writeHistory(db, tx, gameId, next);
      before = current;
      after = next;
    });
  } catch (e) {
    if (e instanceof MoveError) {
      // Code seul : c'est l'appli qui choisit le message (neutre en mode strict).
      throw new HttpsError('failed-precondition', e.code, { code: e.code });
    }
    throw e;
  }

  if (before && after) {
    const names = after.pseudos;
    const notice = gameNotice(before, after, uid, gameId, (u) => names[u]);
    if (notice) await send(notice);
  }
  return { ok: true };
});

// ── Entretien (chaque heure) ────────────────────────────────────────────────

export const maintenance = onSchedule(
  { schedule: 'every 60 minutes', timeZone: 'Europe/Paris' },
  async () => {
    const report = await runMaintenance(db, new Date(), send);
    logger.info('entretien', report);
  },
);
