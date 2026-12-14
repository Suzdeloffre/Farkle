import 'dart:js_interop';

@JS('farkleHideSplash')
external JSFunction? get _hide;

/// Fades out and removes the HTML splash (idempotent on the JS side).
void hideSplash() {
  final hide = _hide;
  if (hide != null) hide.callAsFunction();
}
