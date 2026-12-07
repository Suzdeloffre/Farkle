import 'package:farkle/notifications/token_refresher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Regression: the phone PWA lost its push token when the service worker
  // renewed it mid-session; the token is now re-registered on resume.
  test('A-91 retour au premier plan : le jeton est réenregistré (au plus toutes les 5 min)', () {
    var now = DateTime(2026, 12, 7, 9);
    var calls = 0;
    final r = TokenRefresher(() => calls++, now: () => now);

    r.onResume(); // first resume: refresh
    expect(calls, 1);
    now = now.add(const Duration(minutes: 2));
    r.onResume(); // too soon
    expect(calls, 1);
    now = now.add(const Duration(minutes: 4));
    r.onResume(); // 6 min later
    expect(calls, 2);
    r.refreshNow(); // timer / start-up: always
    expect(calls, 3);
  });
}
