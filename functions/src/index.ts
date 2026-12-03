// Cloud Functions du Farkle.
//
// - Notifications push (demandes d'ami, invitations, parties), déclenchées
//   par les écritures Firestore déjà vérifiées par les règles de sécurité.
// - Parties en ligne : le serveur fait foi. Il crée la partie quand une
//   invitation est acceptée, tire les dés et valide chaque coup (playMove).
//   Les règles Firestore interdisent toute écriture directe dans une partie.

import { randomInt } from 'node:crypto';

import { initializeApp } from 'firebase-admin/app';
import { FieldValue, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { logger } from 'firebase-functions';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { HttpsError, onCall } from 'firebase-functions/v2/https';

import {
  MoveError,
  applyMove,
  applyTimeout,
  isGroup,
  isTurnExpired,
  leaveGroup,
  newGame,
  parseMove,
} from './game';
import { GameDoc, commitGame } from './gamestore';
import { runMaintenance } from './maintenance';
import {
  FriendshipDoc,
  InviteDoc,
  Notice,
  TableDoc,
  duelTimeoutNotices,
  friendshipNotice,
  gameNotices,
  inviteNotice,
  tableNotices,
} from './messages';
import {
  TABLE_TTL_MS,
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

/** Erreurs métier (coup ou salon) : l'appli reçoit le code seul. */
function asHttpsError(e: unknown): unknown {
  if (e instanceof MoveError || e instanceof TableError) {
    // Code seul : c'est l'appli qui choisit le message (neutre en mode strict).
    return new HttpsError('failed-precondition', e.code, { code: e.code });
  }
  return e;
}

function requireUid(request: { auth?: { uid: string } }): string {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Connexion requise.');
  return uid;
}

function idArg(v: unknown, what: string): string {
  if (typeof v !== 'string' || v.length === 0 || v.includes('/')) {
    throw new HttpsError('invalid-argument', `${what} inconnu.`);
  }
  return v;
}

/**
 * Joue un coup : { gameId, move: { type, selection? } }.
 * Seul le joueur dont c'est le tour peut jouer (sauf abandon) ; tout coup
 * interdit est refusé sans rien modifier. `{ warmup: true }` ne fait que
 * réveiller le serveur. Les notifications partent du déclencheur onGameWritten.
 */
// App Check obligatoire : un appel qui ne vient pas de l'appli est refusé.
export const playMove = onCall({ enforceAppCheck: true }, async (request) => {
  const data = (request.data ?? {}) as { gameId?: unknown; move?: unknown; warmup?: unknown };
  if (data.warmup === true) return { ok: true };
  const uid = requireUid(request);
  const gameId = idArg(data.gameId, 'Partie');

  const ref = db.doc(`games/${gameId}`);
  try {
    const move = parseMove(data.move);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) throw new HttpsError('not-found', 'Partie inconnue.');
      const current = snap.data() as GameDoc;
      const next: GameDoc = { ...current, ...applyMove(current, uid, move, secureDie) };
      commitGame(db, tx, ref, current, next);
    });
  } catch (e) {
    throw asHttpsError(e);
  }
  return { ok: true };
});

/** Délai du tour dépassé, constaté par le serveur à la demande d'un joueur. */
export const claimTimeout = onCall({ enforceAppCheck: true }, async (request) => {
  const uid = requireUid(request);
  const gameId = idArg((request.data as { gameId?: unknown } | undefined)?.gameId, 'Partie');
  const ref = db.doc(`games/${gameId}`);
  let forfeited: GameDoc | undefined;
  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) throw new HttpsError('not-found', 'Partie inconnue.');
      const g = snap.data() as GameDoc;
      if (!g.players.includes(uid) || (g.removed ?? []).includes(uid)) throw new MoveError('not-a-player');
      if (g.status !== 'active') throw new MoveError('game-over');
      const started = g.turnStartedAt?.toMillis();
      if (started === undefined || !isTurnExpired(g, started, Date.now())) {
        throw new HttpsError('failed-precondition', 'too-early', { code: 'too-early' });
      }
      const next: GameDoc = { ...g, ...applyTimeout(g) };
      commitGame(db, tx, ref, g, next);
      forfeited = isGroup(g) ? undefined : next;
    });
  } catch (e) {
    throw asHttpsError(e);
  }
  // Duel : forfait annoncé comme par l'entretien (le déclencheur l'ignore).
  if (forfeited) {
    const names = forfeited.pseudos;
    for (const n of duelTimeoutNotices(forfeited, gameId, (u) => names[u])) await send(n);
  }
  return { ok: true };
});

// ── Parties en groupe : salons ──────────────────────────────────────────────

/** Vrai si les deux joueurs sont amis (friendships/{pairId} accepté). */
async function areFriends(a: string, b: string): Promise<boolean> {
  const snap = await db.doc(`friendships/${pairId(a, b)}`).get();
  return snap.exists && snap.get('status') === 'accepted';
}

export const createTable = onCall({ enforceAppCheck: true }, async (request) => {
  const host = requireUid(request);
  const data = (request.data ?? {}) as { invitees?: unknown; didactic?: unknown };
  try {
    const invitees = parseInvitees(host, data.invitees);
    if (typeof data.didactic !== 'boolean') {
      throw new HttpsError('invalid-argument', 'Mode inconnu.');
    }
    // Chaque invité doit être ami de l'hôte (pas forcément entre eux).
    const friend = await Promise.all(invitees.map((u) => areFriends(host, u)));
    if (friend.some((ok) => !ok)) throw new TableError('not-friend');
    const names = await pseudos([host, ...invitees]);
    const ref = db.collection('tables').doc();
    const table = buildTable(host, invitees, data.didactic, Object.fromEntries(names));
    await ref.create({
      ...table,
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: Timestamp.fromMillis(Date.now() + TABLE_TTL_MS),
    });
    return { tableId: ref.id };
  } catch (e) {
    throw asHttpsError(e);
  }
});

/** Lit un salon dans une transaction. */
async function readTable(
  tx: FirebaseFirestore.Transaction,
  tableId: string,
): Promise<{ ref: FirebaseFirestore.DocumentReference; t: TableDoc; expiresAtMs: number }> {
  const ref = db.doc(`tables/${tableId}`);
  const snap = await tx.get(ref);
  if (!snap.exists) throw new HttpsError('not-found', 'Salon inconnu.');
  return {
    ref,
    t: snap.data() as TableDoc,
    expiresAtMs: (snap.get('expiresAt') as Timestamp).toMillis(),
  };
}

export const respondTable = onCall({ enforceAppCheck: true }, async (request) => {
  const uid = requireUid(request);
  const d = (request.data ?? {}) as { tableId?: unknown; accept?: unknown; didactic?: unknown };
  const tableId = idArg(d.tableId, 'Salon');
  if (typeof d.accept !== 'boolean') throw new HttpsError('invalid-argument', 'Réponse inconnue.');
  const accept = d.accept;
  const didactic = typeof d.didactic === 'boolean' ? d.didactic : undefined;
  try {
    await db.runTransaction(async (tx) => {
      const { ref, t, expiresAtMs } = await readTable(tx, tableId);
      assertOpen(t, Date.now(), expiresAtMs);
      tx.update(ref, { seats: respond(t, uid, accept, didactic) });
    });
  } catch (e) {
    throw asHttpsError(e);
  }
  return { ok: true };
});

export const startTable = onCall({ enforceAppCheck: true }, async (request) => {
  const uid = requireUid(request);
  const tableId = idArg((request.data as { tableId?: unknown } | undefined)?.tableId, 'Salon');
  try {
    await db.runTransaction(async (tx) => {
      const { ref, t, expiresAtMs } = await readTable(tx, tableId);
      if (t.host !== uid) throw new TableError('not-host');
      assertOpen(t, Date.now(), expiresAtMs);
      const { seats, joined } = startPlan(t, uid);
      // Ordre de jeu tiré au sort : le premier de la liste commence.
      const players = shuffle(joined, randomInt);
      tx.create(db.doc(`games/${tableId}`), {
        ...newGame(players, players[0], 'group'),
        host: t.host,
        tableId,
        pseudos: Object.fromEntries(players.map((p) => [p, t.pseudos[p] ?? 'Un joueur'])),
        didactic: Object.fromEntries(players.map((p) => [p, t.seats[p].didactic ?? true])),
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        turnStartedAt: FieldValue.serverTimestamp(),
        reminderSent: false,
      });
      tx.update(ref, { seats, status: 'started', gameId: tableId });
    });
  } catch (e) {
    throw asHttpsError(e);
  }
  return { gameId: tableId };
});

export const cancelTable = onCall({ enforceAppCheck: true }, async (request) => {
  const uid = requireUid(request);
  const tableId = idArg((request.data as { tableId?: unknown } | undefined)?.tableId, 'Salon');
  try {
    await db.runTransaction(async (tx) => {
      const { ref, t } = await readTable(tx, tableId);
      if (t.host !== uid) throw new TableError('not-host');
      if (t.status !== 'lobby') throw new TableError('table-closed');
      tx.update(ref, { status: 'cancelled' });
    });
  } catch (e) {
    throw asHttpsError(e);
  }
  return { ok: true };
});

/** Vérifie qu'une partie de groupe active existe et que `uid` en est l'hôte. */
function hostedGroup(g: GameDoc | undefined, uid: string): GameDoc {
  if (!g) throw new HttpsError('not-found', 'Partie inconnue.');
  if (!isGroup(g) || g.host !== uid) throw new TableError('not-host');
  if (g.status !== 'active') throw new MoveError('game-over');
  return g;
}

/** Retire un joueur : du salon (à tout moment) ou de la partie (si la question est posée). */
export const removePlayer = onCall({ enforceAppCheck: true }, async (request) => {
  const uid = requireUid(request);
  const d = (request.data ?? {}) as { tableId?: unknown; gameId?: unknown; uid?: unknown };
  const target = idArg(d.uid, 'Joueur');
  try {
    if (typeof d.tableId === 'string') {
      const tableId = idArg(d.tableId, 'Salon');
      await db.runTransaction(async (tx) => {
        const { ref, t } = await readTable(tx, tableId);
        if (t.status !== 'lobby') throw new TableError('table-closed');
        tx.update(ref, { seats: removeSeat(t, uid, target) });
      });
    } else {
      const gameId = idArg(d.gameId, 'Partie');
      const ref = db.doc(`games/${gameId}`);
      await db.runTransaction(async (tx) => {
        const g = hostedGroup((await tx.get(ref)).data() as GameDoc | undefined, uid);
        if (g.askHostRemove !== target) throw new TableError('not-asked');
        commitGame(db, tx, ref, g, { ...g, ...leaveGroup(g, target, 'removed') });
      });
    }
  } catch (e) {
    throw asHttpsError(e);
  }
  return { ok: true };
});

/** L'hôte garde le joueur dont le tour a expiré. */
export const keepPlayer = onCall({ enforceAppCheck: true }, async (request) => {
  const uid = requireUid(request);
  const d = (request.data ?? {}) as { gameId?: unknown; uid?: unknown };
  const gameId = idArg(d.gameId, 'Partie');
  const target = idArg(d.uid, 'Joueur');
  const ref = db.doc(`games/${gameId}`);
  try {
    await db.runTransaction(async (tx) => {
      const g = hostedGroup((await tx.get(ref)).data() as GameDoc | undefined, uid);
      if (g.askHostRemove !== target) throw new TableError('not-asked');
      tx.update(ref, { askHostRemove: null, updatedAt: FieldValue.serverTimestamp() });
    });
  } catch (e) {
    throw asHttpsError(e);
  }
  return { ok: true };
});

// ── Notifications de parties et de salons (déclencheurs) ────────────────────

export const onGameWritten = onDocumentWritten('games/{id}', async (event) => {
  const before = event.data?.before.data() as GameDoc | undefined;
  const after = event.data?.after.data() as GameDoc | undefined;
  if (!before || !after) return;
  const names = after.pseudos;
  for (const n of gameNotices(before, after, event.params.id, (u) => names[u] ?? 'Un joueur')) {
    await send(n);
  }
});

export const onTableWritten = onDocumentWritten('tables/{id}', async (event) => {
  const before = event.data?.before.data() as TableDoc | undefined;
  const after = event.data?.after.data() as TableDoc | undefined;
  if (!after) return;
  const names = after.pseudos;
  for (const n of tableNotices(before, after, event.params.id, (u) => names[u] ?? 'Un joueur')) {
    await send(n);
  }
});

// ── Entretien (chaque heure) ────────────────────────────────────────────────

export const maintenance = onSchedule(
  { schedule: 'every 60 minutes', timeZone: 'Europe/Paris' },
  async () => {
    const report = await runMaintenance(db, new Date(), send);
    logger.info('entretien', report);
  },
);
