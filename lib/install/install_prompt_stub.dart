/// Hors navigateur : l'appli est déjà installée, pas de bouton.
class InstallPrompt {
  const InstallPrompt();

  bool get isWeb => false;
  bool get isStandalone => true;
  bool get isIos => false;
  bool get canPrompt => false;

  /// Renvoie 'accepted', 'dismissed' ou 'unavailable'.
  Future<String> prompt() async => 'unavailable';
}
