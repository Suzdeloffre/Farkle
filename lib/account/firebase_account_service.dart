import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../online/shared_stream.dart';
import 'account_service.dart';

/// Comptes avec Firebase Auth, profils dans Firestore.
///
/// Données :
/// - `users/{uid}` : { pseudo, pseudoLower, createdAt } (lisible par les
///   joueurs connectés, modifiable seulement par son propriétaire) ;
/// - `pseudos/{pseudoLower}` : { uid }, garantit qu'un pseudo est unique.
///
/// Les deux documents sont écrits dans une même transaction, et les règles
/// Firestore vérifient qu'ils restent cohérents.
class FirebaseAccountService implements AccountService {
  FirebaseAccountService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    this.beforeSignOut,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Appelé juste avant la déconnexion (par exemple pour retirer le jeton de
  /// notification de cet appareil, tant qu'on a encore les droits).
  final Future<void> Function()? beforeSignOut;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _pseudos =>
      _db.collection('pseudos');

  static AccountUser? _toUser(User? u) =>
      u == null ? null : AccountUser(uid: u.uid, email: u.email);

  @override
  Stream<AccountUser?> userChanges() => _auth.authStateChanges().map(_toUser);

  @override
  AccountUser? get currentUser => _toUser(_auth.currentUser);

  @override
  Stream<Profile?> profile(String uid) => _shared.of(
    'profile/$uid',
    () => _users.doc(uid).snapshots().map((snap) {
      final pseudo = snap.data()?['pseudo'];
      return pseudo is String ? Profile(uid: uid, pseudo: pseudo) : null;
    }),
  );

  /// The profile is read by the home and account screens: one listener.
  final _shared = SharedStreams();

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      throw AccountException(_authMessage(e.code));
    } on FirebaseException catch (e) {
      throw AccountException(
        e.code == 'permission-denied'
            ? 'Opération refusée.'
            : 'Erreur réseau ou serveur, réessayez.',
      );
    }
  }

  static String _authMessage(String code) => switch (code) {
    'invalid-email' => 'Adresse email invalide.',
    'user-disabled' => 'Ce compte est désactivé.',
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'Email ou mot de passe incorrect.',
    'email-already-in-use' => 'Un compte existe déjà avec cet email.',
    'weak-password' => 'Mot de passe trop faible (6 caractères minimum).',
    'too-many-requests' =>
      'Trop de tentatives. Réessayez dans quelques minutes.',
    'network-request-failed' => 'Pas de connexion réseau.',
    'popup-closed-by-user' ||
    'cancelled-popup-request' ||
    'web-context-canceled' => 'Connexion annulée.',
    'requires-recent-login' =>
      'Par sécurité, reconnectez-vous avant de supprimer votre compte.',
    _ => 'Erreur de connexion ($code).',
  };

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(
        () => _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        ),
      );

  @override
  Future<void> signUp({required String email, required String password}) =>
      _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        await cred.user?.sendEmailVerification();
      });

  @override
  Future<void> signInWithGoogle() => _guard(
    () => kIsWeb
        ? _auth.signInWithPopup(GoogleAuthProvider())
        : _auth.signInWithProvider(GoogleAuthProvider()),
  );

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> signOut() async {
    try {
      await beforeSignOut?.call();
    } on Exception {
      // La déconnexion doit réussir même si le nettoyage échoue.
    }
    await _auth.signOut();
  }

  @override
  Future<void> setPseudo(String pseudo) => _guard(() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const AccountException('Vous n’êtes pas connecté.');
    final error = validatePseudo(pseudo);
    if (error != null) throw AccountException(error);
    final clean = pseudo.trim();
    final lower = clean.toLowerCase();

    await _db.runTransaction((tx) async {
      final userRef = _users.doc(uid);
      final pseudoRef = _pseudos.doc(lower);
      final userSnap = await tx.get(userRef);
      final pseudoSnap = await tx.get(pseudoRef);

      final owner = pseudoSnap.data()?['uid'];
      if (pseudoSnap.exists && owner != uid) {
        throw const AccountException('Ce pseudo est déjà pris.');
      }
      final oldLower = userSnap.data()?['pseudoLower'];
      if (oldLower is String && oldLower != lower) {
        tx.delete(_pseudos.doc(oldLower));
      }
      if (!pseudoSnap.exists) tx.set(pseudoRef, {'uid': uid});
      tx.set(userRef, {
        'pseudo': clean,
        'pseudoLower': lower,
        'createdAt': userSnap.exists
            ? userSnap.data()!['createdAt']
            : FieldValue.serverTimestamp(),
      });
    });
  });

  @override
  Future<void> deleteAccount() => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final uid = user.uid;
    // Parties en cours : abandonnées (l'adversaire gagne), via le serveur.
    final active = await _db
        .collection('games')
        .where('players', arrayContains: uid)
        .where('status', isEqualTo: 'active')
        .get();
    final play = FirebaseFunctions.instanceFor(region: 'europe-west9')
        .httpsCallable('playMove');
    for (final g in active.docs) {
      await play.call<Object?>({
        'gameId': g.id,
        'move': {'type': 'abandon'},
      });
    }
    final batch = _db.batch();
    // Historique personnel.
    final history = await _users.doc(uid).collection('history').get();
    for (final d in history.docs) {
      batch.delete(d.reference);
    }
    // Amis et demandes en cours.
    final links = await _db
        .collection('friendships')
        .where('users', arrayContains: uid)
        .get();
    for (final d in links.docs) {
      batch.delete(d.reference);
    }
    // Invitations en attente : annulées (envoyées) ou refusées (reçues).
    for (final (field, status) in [('from', 'cancelled'), ('to', 'declined')]) {
      final pending = await _db
          .collection('invites')
          .where(field, isEqualTo: uid)
          .where('status', isEqualTo: 'pending')
          .get();
      for (final d in pending.docs) {
        batch.update(d.reference, {
          'status': status,
          'respondedAt': FieldValue.serverTimestamp(),
        });
      }
    }
    // Jetons de notification.
    final tokens = await _users.doc(uid).collection('fcmTokens').get();
    for (final d in tokens.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();

    await _db.runTransaction((tx) async {
      final userRef = _users.doc(user.uid);
      final snap = await tx.get(userRef);
      final lower = snap.data()?['pseudoLower'];
      tx.delete(userRef);
      if (lower is String) tx.delete(_pseudos.doc(lower));
    });
    await user.delete();
  });
}
