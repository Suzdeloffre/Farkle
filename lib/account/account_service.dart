/// Comptes joueurs : connexion et profil public (pseudo).
///
/// L'interface permet de remplacer Firebase par un faux service dans les tests.
library;

/// Utilisateur connecté (identité Firebase Auth).
class AccountUser {
  const AccountUser({required this.uid, this.email});
  final String uid;
  final String? email;
}

/// Profil public, visible par les autres joueurs. Ne contient pas l'email.
class Profile {
  const Profile({required this.uid, required this.pseudo});
  final String uid;
  final String pseudo;
}

/// Erreur à afficher telle quelle à l'utilisateur.
class AccountException implements Exception {
  const AccountException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Pseudo : 3 à 20 caractères parmi lettres sans accent, chiffres, - et _.
/// La même règle est vérifiée côté serveur (firestore.rules).
final pseudoPattern = RegExp(r'^[A-Za-z0-9_-]{3,20}$');

/// Renvoie un message d'erreur, ou null si le pseudo est valide.
String? validatePseudo(String pseudo) {
  final p = pseudo.trim();
  if (p.length < 3) return 'Au moins 3 caractères.';
  if (p.length > 20) return '20 caractères au maximum.';
  if (!pseudoPattern.hasMatch(p)) {
    return 'Lettres sans accent, chiffres, - et _ uniquement.';
  }
  return null;
}

abstract class AccountService {
  /// Utilisateur connecté, mis à jour à chaque connexion ou déconnexion.
  Stream<AccountUser?> userChanges();

  AccountUser? get currentUser;

  /// Profil d'un utilisateur, ou null s'il n'a pas encore choisi de pseudo.
  Stream<Profile?> profile(String uid);

  Future<void> signIn({required String email, required String password});
  Future<void> signUp({required String email, required String password});
  Future<void> signInWithGoogle();
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();

  /// Choisit ou change le pseudo. Échoue s'il est déjà pris.
  Future<void> setPseudo(String pseudo);

  /// Supprime le profil puis le compte.
  Future<void> deleteAccount();
}
