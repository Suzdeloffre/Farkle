/// Re-registers the push token when the app comes back to the foreground.
///
/// On the web, the Firebase service worker can renew the token on its own
/// (for instance after a service worker update): the old token becomes
/// invalid and the page is not told. A PWA on a phone is rarely restarted,
/// only resumed, so the new token was never saved and the phone stopped
/// receiving notifications. Re-registering on resume fixes it; the throttle
/// keeps it to one write every few minutes.
class TokenRefresher {
  TokenRefresher(
    this._refresh, {
    this.minInterval = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final void Function() _refresh;
  final Duration minInterval;
  final DateTime Function() _now;
  DateTime? _last;

  /// Called on start-up and by the periodic timer: always refreshes.
  void refreshNow() {
    _last = _now();
    _refresh();
  }

  /// Called when the app is resumed: refreshes unless done very recently.
  void onResume() {
    final last = _last;
    if (last != null && _now().difference(last) < minInterval) return;
    refreshNow();
  }
}
