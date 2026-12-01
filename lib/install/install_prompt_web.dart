import 'dart:js_interop';

@JS('farkleInstall')
external _FarkleInstall? get _install;

extension type _FarkleInstall._(JSObject _) implements JSObject {
  external bool canPrompt();
  external bool isStandalone();
  external bool isIos();
  external JSPromise<JSString> prompt();
}

/// Dans le navigateur : bouton « Installer » (Android, ordinateur) ou
/// marche à suivre (iPhone, où Apple ne permet pas de bouton).
class InstallPrompt {
  const InstallPrompt();

  bool get isWeb => true;
  bool get isStandalone => _install?.isStandalone() ?? false;
  bool get isIos => _install?.isIos() ?? false;
  bool get canPrompt => _install?.canPrompt() ?? false;

  /// Renvoie 'accepted', 'dismissed' ou 'unavailable'.
  Future<String> prompt() async {
    final install = _install;
    if (install == null) return 'unavailable';
    return (await install.prompt().toDart).toDart;
  }
}
