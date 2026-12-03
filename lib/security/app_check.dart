import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Clé de site reCAPTCHA Enterprise (publique : elle est visible dans toute
/// page web qui l'utilise). Déclarée dans la console Firebase → App Check.
const recaptchaSiteKey = '6LdL_DsuAAAAAB9q4CWtY3MAAw9awZGw3EKdNeZK';

/// App Check : chaque requête vers Firebase porte un jeton prouvant qu'elle
/// vient de la vraie appli Farkle (reCAPTCHA sur le web). Une fois le
/// contrôle activé dans la console, un script qui réutiliserait la clé d'API
/// est refusé.
///
/// En développement (localhost, versions debug), un jeton de debug est
/// utilisé : il s'affiche dans la console et s'enregistre dans la console
/// Firebase (App Check → Gérer les jetons de debug).
Future<void> activateAppCheck() => FirebaseAppCheck.instance.activate(
  providerWeb: ReCaptchaEnterpriseProvider(recaptchaSiteKey),
  providerAndroid: kDebugMode
      ? const AndroidDebugProvider()
      : const AndroidPlayIntegrityProvider(),
  providerApple: kDebugMode
      ? const AppleDebugProvider()
      : const AppleDeviceCheckProvider(),
);

/// Prépare le jeton App Check en tâche de fond : le premier coup joué n'attend
/// plus sa génération. Toute erreur est ignorée.
void prefetchAppCheckToken() {
  FirebaseAppCheck.instance.getToken().then<void>((_) {}, onError: (_) {});
}
