/// Installation de l'appli web sur le téléphone (appli web installable).
///
/// Sur le web, s'appuie sur `window.farkleInstall` (web/index.html) ;
/// ailleurs (Android, iOS natifs, tests), rien à installer.
library;

export 'install_prompt_stub.dart'
    if (dart.library.js_interop) 'install_prompt_web.dart';
