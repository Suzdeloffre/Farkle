// Textes des notifications, séparés des déclencheurs pour être testables.

export type FriendshipDoc = {
  users: string[];
  requester: string;
  status: 'pending' | 'accepted';
};

export type InviteDoc = {
  from: string;
  to: string;
  fromDidactic: boolean;
  toDidactic?: boolean;
  status: 'pending' | 'accepted' | 'declined' | 'cancelled';
};

export type Notice = {
  /** Destinataire (uid). */
  to: string;
  title: string;
  body: string;
  /** Données transmises à l'appli (écran à ouvrir). */
  data: Record<string, string>;
};

const mode = (didactic: boolean) =>
  didactic ? "avec l'aide didactique" : 'en mode strict';

/** Notification à envoyer quand un lien d'amitié change, ou null. */
export function friendshipNotice(
  before: FriendshipDoc | undefined,
  after: FriendshipDoc | undefined,
  pseudoOf: (uid: string) => string,
): Notice | null {
  if (!after) return null; // supprimé : rien à annoncer
  const other = after.users.find((u) => u !== after.requester)!;
  if (!before && after.status === 'pending') {
    return {
      to: other,
      title: "Demande d'ami",
      body: `${pseudoOf(after.requester)} veut devenir votre ami.`,
      data: { screen: 'friends' },
    };
  }
  if (before?.status === 'pending' && after.status === 'accepted') {
    return {
      to: after.requester,
      title: 'Nouvel ami',
      body: `${pseudoOf(other)} a accepté votre demande d'ami.`,
      data: { screen: 'friends' },
    };
  }
  return null;
}

/** Notification à envoyer quand une invitation change, ou null. */
export function inviteNotice(
  before: InviteDoc | undefined,
  after: InviteDoc | undefined,
  pseudoOf: (uid: string) => string,
): Notice | null {
  if (!after) return null;
  if (!before && after.status === 'pending') {
    return {
      to: after.to,
      title: 'Invitation à jouer',
      body: `${pseudoOf(after.from)} vous défie au Farkle, ${mode(after.fromDidactic)}.`,
      data: { screen: 'invites' },
    };
  }
  if (before?.status === 'pending' && after.status === 'accepted') {
    return {
      to: after.from,
      title: 'Défi accepté',
      body: `${pseudoOf(after.to)} a accepté votre défi et jouera ${mode(after.toDidactic ?? true)}.`,
      data: { screen: 'invites' },
    };
  }
  if (before?.status === 'pending' && after.status === 'declined') {
    return {
      to: after.from,
      title: 'Défi refusé',
      body: `${pseudoOf(after.to)} a décliné votre défi.`,
      data: { screen: 'invites' },
    };
  }
  return null;
}

/** Ce que les notifications de partie lisent dans le document `games/{id}`. */
export type GameView = {
  kind?: 'duel' | 'group';
  players: string[];
  removed?: string[];
  host?: string;
  current: string;
  status: string;
  winner: string | null;
  askHostRemove?: string | null;
  lastEvent?: { type: string; by?: string } | null;
};

/**
 * Notifications à envoyer quand une partie change (déclencheur sur
 * `games/{id}`) : c'est ton tour, fin de partie, retrait, question à l'hôte.
 * Les forfaits de duel pour délai dépassé sont annoncés par
 * duelTimeoutNotices (entretien ou claimTimeout), pas ici.
 */
export function gameNotices(
  before: GameView | undefined,
  after: GameView,
  gameId: string,
  pseudoOf: (uid: string) => string,
): Notice[] {
  if (!before || before.status !== 'active') return [];
  const data = { screen: 'game', gameId };
  const group = after.kind === 'group';
  const ev = after.lastEvent ?? null;
  const gone = (g: GameView) => g.removed ?? [];

  if (after.status === 'finished') {
    // Celui qui vient de jouer et gagne n'a pas besoin d'être prévenu.
    const actor = ev?.type === 'turnTimeout' ? undefined : before.current;
    const winnerName = pseudoOf(after.winner ?? '');
    return after.players
      .filter((p) => !gone(after).includes(p) && !(p === actor && p === after.winner))
      .map((p) =>
        p === after.winner
          ? { to: p, title: 'Victoire', body: 'Vous gagnez la partie.', data }
          : { to: p, title: 'Partie terminée', body: `${winnerName} a gagné la partie.`, data },
      );
  }

  if (after.status === 'abandoned') {
    if (ev?.type === 'timeout') return []; // annoncé par duelTimeoutNotices
    const quitter = ev?.by;
    const name = pseudoOf(quitter ?? '');
    // Duel : l'autre joueur. Groupe : le dernier joueur resté en jeu.
    return after.players
      .filter((p) => p !== quitter && !gone(after).includes(p))
      .map((p) => ({
        to: p,
        title: 'Victoire',
        body: group
          ? `${name} a quitté la partie : vous êtes le dernier joueur, vous gagnez.`
          : `${name} a abandonné : vous gagnez la partie.`,
        data,
      }));
  }

  const out: Notice[] = [];

  // Retiré par l'hôte.
  if (ev?.type === 'removed' && ev.by) {
    out.push({ to: ev.by, title: 'Partie en groupe', body: "L'hôte vous a retiré de la partie.", data });
  }

  // Question à l'hôte.
  if (group && after.askHostRemove && after.askHostRemove !== before.askHostRemove && after.host) {
    const late = pseudoOf(after.askHostRemove);
    out.push({
      to: after.host,
      title: `Retirer ${late} ?`,
      body: `${late} n'a pas joué à temps. Le retirer ou le garder ?`,
      data,
    });
  }

  // À qui de jouer.
  if (before.current !== after.current) {
    out.push({
      to: after.current,
      title: 'À vous de jouer',
      body: group
        ? `C'est votre tour dans la partie à ${after.players.length} joueurs.`
        : `Votre tour contre ${pseudoOf(before.current)}.`,
      data,
    });
  }
  return out;
}

/** Duel perdu par forfait (24 h) : annonce aux deux joueurs. */
export function duelTimeoutNotices(
  g: { winner: string | null; lastEvent?: { by?: string } | null },
  gameId: string,
  pseudoOf: (uid: string) => string,
): Notice[] {
  const late = g.lastEvent?.by;
  const winner = g.winner;
  if (!late || !winner) return [];
  const data = { screen: 'game', gameId };
  return [
    {
      to: winner,
      title: 'Victoire',
      body: `${pseudoOf(late)} n'a pas joué depuis 24 h : vous gagnez la partie.`,
      data,
    },
    {
      to: late,
      title: 'Partie perdue',
      body: `Délai de 24 h dépassé contre ${pseudoOf(winner)}.`,
      data,
    },
  ];
}

export type TableDoc = {
  host: string;
  members: string[];
  seats: Record<string, { status: 'invited' | 'joined' | 'declined' | 'removed'; didactic: boolean | null }>;
  pseudos: Record<string, string>;
  status: 'lobby' | 'started' | 'cancelled';
  gameId: string | null;
  createdAt?: unknown;
  expiresAt?: unknown;
};

/** Notifications d'un salon : invitation de groupe, salon lancé. */
export function tableNotices(
  before: TableDoc | undefined,
  after: TableDoc,
  tableId: string,
  pseudoOf: (uid: string) => string,
): Notice[] {
  if (!before && after.status === 'lobby') {
    return after.members
      .filter((u) => u !== after.host && after.seats[u]?.status === 'invited')
      .map((u) => ({
        to: u,
        title: 'Partie à plusieurs',
        body: `${pseudoOf(after.host)} vous invite à une partie à ${after.members.length} joueurs.`,
        data: { screen: 'table', tableId },
      }));
  }
  if (before?.status === 'lobby' && after.status === 'started' && after.gameId) {
    return after.members
      .filter((u) => u !== after.host && after.seats[u]?.status === 'joined')
      .map((u) => ({
        to: u,
        title: 'La partie commence',
        body: `${pseudoOf(after.host)} a lancé la partie.`,
        data: { screen: 'game', gameId: after.gameId!, tableId },
      }));
  }
  return [];
}

const SITE = 'https://farkle-jeu.web.app';

/** Android notification channel (declared in AndroidManifest and created by the app). */
export const ANDROID_CHANNEL = 'farkle_turns';

/** Deep link opened when the notification is tapped (read by the app at start-up). */
export function noticeLink(data: Record<string, string>): string {
  const q = new URLSearchParams();
  if (data.screen) q.set('screen', data.screen);
  const id = data.gameId ?? data.tableId;
  if (id) q.set('id', id);
  const qs = q.toString();
  return qs ? `${SITE}/?${qs}` : `${SITE}/`;
}

/**
 * Full multicast message: common notification + web push (high urgency so
 * phones in Doze deliver at once, tag to group by game), Android (high
 * priority, channel) and APNs (immediate delivery).
 */
export function buildMessage(notice: Notice, tokens: string[]) {
  const link = noticeLink(notice.data);
  const tag = notice.data.gameId ?? notice.data.tableId ?? notice.data.screen ?? 'farkle';
  return {
    tokens,
    notification: { title: notice.title, body: notice.body },
    data: notice.data,
    webpush: {
      headers: { Urgency: 'high', TTL: '86400' },
      notification: {
        title: notice.title,
        body: notice.body,
        icon: `${SITE}/icons/Icon-192.png`,
        badge: `${SITE}/icons/Icon-192.png`,
        tag,
        renotify: true,
      },
      fcmOptions: { link },
    },
    android: {
      priority: 'high' as const,
      ttl: 86400 * 1000,
      notification: { channelId: ANDROID_CHANNEL, tag },
    },
    apns: {
      headers: { 'apns-priority': '10' },
      payload: { aps: { sound: 'default' } },
    },
  };
}
