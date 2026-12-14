/// Hides the HTML splash screen of `web/index.html` once the app is ready.
///
/// On the web it calls `window.farkleHideSplash()`; elsewhere it does nothing.
library;

export 'splash_stub.dart' if (dart.library.js_interop) 'splash_web.dart';
