/// Amis et invitations à jouer.
///
/// L'interface permet de remplacer Firebase par un faux service dans les tests.
library;

/// Identifiant d'une paire d'amis : les deux uid triés, séparés par « _ ».
/// Le même calcul est fait dans les règles Firestore.
String pairId(String a, String b) => a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

/// Durée de validité d'une invitation (même valeur dans firestore.rules).
const inviteLifetime = Duration(hours: 1);

enum FriendshipStatus { pending, accepted }

/// Lien d'amitié vu par l'utilisateur connecté.
class Friendship {
  const Friendship({
    required this.id,
    required this.otherUid,
    required this.otherPseudo,
    required this.status,
    required this.sentByMe,
  });

  final String id;
  final String otherUid;
  final String otherPseudo;
  final FriendshipStatus status;

  /// Vrai si c'est moi qui ai envoyé la demande.
  final bool sentByMe;
}

enum InviteStatus { pending, accepted, declined, cancelled }

/// Invitation à jouer, vue par l'utilisateur connecté.
class Invite {
  const Invite({
    required this.id,
    required this.fromUid,
    required this.toUid,
    required this.otherPseudo,
    required this.fromDidactic,
    required this.status,
    required this.expiresAt,
    required this.sentByMe,
    this.toDidactic,
  });

  final String id;
  final String fromUid;
  final String toUid;

  /// Pseudo de l'autre joueur.
  final String otherPseudo;

  /// Mode choisi par celui qui invite, affiché au destinataire.
  final bool fromDidactic;

  /// Mode choisi par le destinataire en acceptant.
  final bool? toDidactic;

  final InviteStatus status;
  final DateTime expiresAt;
  final bool sentByMe;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

abstract class SocialService {
  /// Amis et demandes en cours (envoyées et reçues).
  Stream<List<Friendship>> friendships();

  /// Envoie une demande d'ami au joueur qui porte ce pseudo.
  /// Si ce joueur m'a déjà envoyé une demande, elle est acceptée.
  Future<void> sendFriendRequest(String pseudo);

  Future<void> acceptFriendRequest(String friendshipId);

  /// Refuse ou annule une demande, ou retire un ami.
  Future<void> removeFriendship(String friendshipId);

  /// Invitations en attente, envoyées et reçues.
  Stream<List<Invite>> pendingInvites();

  /// Invite un ami à jouer. [didactic] : mode choisi par celui qui invite.
  Future<void> sendInvite(String friendUid, {required bool didactic});

  /// Accepte une invitation en choisissant son propre mode.
  Future<void> acceptInvite(String inviteId, {required bool didactic});

  Future<void> declineInvite(String inviteId);
  Future<void> cancelInvite(String inviteId);
}

/// Erreur à afficher telle quelle.
class SocialException implements Exception {
  const SocialException(this.message);
  final String message;

  @override
  String toString() => message;
}
