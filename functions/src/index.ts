// Cloud Functions du Farkle : notifications push pour les demandes d'ami et
// les invitations à jouer. Elles réagissent aux écritures dans Firestore
// (déjà vérifiées par les règles de sécurité) et n'acceptent aucun appel
// direct depuis l'appli.

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { logger } from 'firebase-functions';

import {
  FriendshipDoc,
  InviteDoc,
  Notice,
  friendshipNotice,
  inviteNotice,
} from './messages';

initializeApp();
// Même région que la base Firestore (Paris).
setGlobalOptions({ region: 'europe-west9', maxInstances: 10 });

const db = getFirestore();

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

export const onInviteWritten = onDocumentWritten(
  'invites/{id}',
  async (event) => {
    const before = event.data?.before.data() as InviteDoc | undefined;
    const after = event.data?.after.data() as InviteDoc | undefined;
    if (!after) return;
    const names = await pseudos([after.from, after.to]);
    const notice = inviteNotice(before, after, (u) => names.get(u)!);
    if (notice) await send(notice);
  },
);
