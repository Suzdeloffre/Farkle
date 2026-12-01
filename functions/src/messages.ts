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

/** Notification après un coup en ligne : à qui de jouer, ou fin de partie. */
export function gameNotice(
  before: { current: string; status: string },
  after: { current: string; status: string; winner: string | null; players: string[] },
  actor: string,
  gameId: string,
  pseudoOf: (uid: string) => string,
): Notice | null {
  const opponent = after.players.find((p) => p !== actor)!;
  const data = { screen: 'game', gameId };
  if (after.status === 'finished') {
    return {
      to: opponent,
      title: 'Partie terminée',
      body: `${pseudoOf(actor)} a gagné la partie.`,
      data,
    };
  }
  if (after.status === 'abandoned') {
    return {
      to: opponent,
      title: 'Victoire',
      body: `${pseudoOf(actor)} a abandonné : vous gagnez la partie.`,
      data,
    };
  }
  if (before.current !== after.current) {
    return {
      to: after.current,
      title: 'À vous de jouer',
      body: `Votre tour contre ${pseudoOf(actor)}.`,
      data,
    };
  }
  return null;
}
