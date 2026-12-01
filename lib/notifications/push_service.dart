import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Clé publique « Web Push » du projet (console Firebase → Paramètres →
/// Cloud Messaging → Certificats Web Push). Publique par nature : elle
/// identifie le projet auprès des navigateurs. Android n'en a pas besoin.
const webPushKey = String.fromEnvironment(
  'FARKLE_VAPID_KEY',
  defaultValue: 'BLgbhH0kBrzzOUojCadEZWnHVfm4krSbPZ22U2aDm1FJJz0RA0aQ3icJOpG6xgHyQf5sl2Maa7yHY5YeW-WGF6E',
);

/// Service unique de l'appli (créé dans main.dart), utilisé aussi par le
/// bouton « Activer les notifications » sur le web.
PushService? pushService;

/// Enregistre le jeton de notification de l'appareil pour le joueur connecté,
/// dans `users/{uid}/fcmTokens/{jeton}`. Les Cloud Functions s'en servent
/// pour prévenir d'une demande d'ami ou d'une invitation.
class PushService {
  PushService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FirebaseMessaging? messaging,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _db = firestore ?? FirebaseFirestore.instance,
       _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final FirebaseMessaging _messaging;
  String? _token;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<String>? _refreshSub;

  bool get _supported => !kIsWeb || webPushKey.isNotEmpty;

  String get _platform => kIsWeb
      ? 'web'
      : defaultTargetPlatform == TargetPlatform.iOS
      ? 'ios'
      : 'android';

  /// À appeler une fois au démarrage de l'appli.
  void start() {
    if (!_supported) return;
    // Jeton obtenu ou renouvelé : on l'associe au joueur connecté.
    _refreshSub = _messaging.onRegistered.listen((token) {
      _token = token;
      final uid = _auth.currentUser?.uid;
      if (uid != null) unawaited(_save(uid, token));
    });
    _authSub = _auth.authStateChanges().listen((user) {
      if (user != null) unawaited(_register(user.uid));
    });
  }

  /// Vrai si l'utilisateur doit encore autoriser les notifications d'un clic
  /// (navigateurs : la demande n'est permise qu'en réponse à un geste).
  Future<bool> needsUserPermission() async {
    if (!kIsWeb || !_supported) return false;
    final s = await _messaging.getNotificationSettings();
    return s.authorizationStatus == AuthorizationStatus.notDetermined;
  }

  /// Demande la permission (à appeler depuis un appui sur un bouton), puis
  /// enregistre l'appareil. Renvoie true si les notifications sont actives.
  Future<bool> enableFromUserGesture() async {
    final uid = _auth.currentUser?.uid;
    final settings = await _messaging.requestPermission();
    final ok =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
    if (ok && uid != null) await _register(uid);
    return ok;
  }

  Future<void> _register(String uid) async {
    try {
      if (kIsWeb) {
        // Sur le web, pas de demande automatique : seulement si déjà permis.
        final s = await _messaging.getNotificationSettings();
        if (s.authorizationStatus != AuthorizationStatus.authorized) return;
      } else {
        final settings = await _messaging.requestPermission();
        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          return;
        }
      }
      final known = _token;
      if (known != null) await _save(uid, known);
      await _messaging.register(vapidKey: kIsWeb ? webPushKey : null);
    } on Exception catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  Future<void> _save(String uid, String token) async {
    await _db.doc('users/$uid/fcmTokens/$token').set({
      'platform': _platform,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Retire le jeton de cet appareil (avant la déconnexion).
  Future<void> forgetDevice() async {
    final uid = _auth.currentUser?.uid;
    final token = _token;
    if (uid == null || token == null) return;
    await _db.doc('users/$uid/fcmTokens/$token').delete();
  }

  Future<void> dispose() async {
    await _authSub?.cancel();
    await _refreshSub?.cancel();
  }
}
