// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../app_keys.dart';
import '../screens/online/online_game_screen.dart';
import '../screens/social/friends_screen.dart';
import '../screens/social/invites_screen.dart';
import 'active_game.dart';
import 'notice_data.dart';

/// Shows foreground banners and opens the screen a notification points to.
class NoticeRouter {
  NoticeRouter({FirebaseAuth? auth, GlobalKey<NavigatorState>? navigatorKey})
    : _auth = auth,
      _key = navigatorKey ?? appNavigatorKey;

  final FirebaseAuth? _auth;
  final GlobalKey<NavigatorState> _key;
  OverlayEntry? _banner;
  Timer? _bannerTimer;

  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;

  /// Message received while the app is open.
  void onForeground(NoticeData notice) {
    if (!shouldShowBanner(notice, activeGameId.value)) return;
    _showBanner(notice);
  }

  void _showBanner(NoticeData notice) {
    final overlay = _key.currentState?.overlay;
    if (overlay == null) return;
    dismissBanner();
    final entry = OverlayEntry(
      builder: (context) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(12),
              color: Theme.of(context).colorScheme.inverseSurface,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  dismissBanner();
                  unawaited(open(notice));
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: ListTile(
                    leading: Icon(
                      Icons.notifications_active_outlined,
                      color: Theme.of(context).colorScheme.onInverseSurface,
                    ),
                    title: Text(
                      notice.title ?? '',
                      style: TextStyle(color: Theme.of(context).colorScheme.onInverseSurface),
                    ),
                    subtitle: Text(
                      notice.body ?? '',
                      style: TextStyle(color: Theme.of(context).colorScheme.onInverseSurface),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _banner = entry;
    overlay.insert(entry);
    _bannerTimer = Timer(const Duration(seconds: 6), dismissBanner);
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _banner?.remove();
    _banner = null;
  }

  /// Opens the screen for [notice] once the navigator and the player exist.
  Future<void> open(NoticeData notice) async {
    final uid = await _waitForUser();
    if (uid == null) return;
    var nav = _key.currentState;
    for (var i = 0; nav == null && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      nav = _key.currentState;
    }
    if (nav == null) return;
    final route = routeFor(notice, uid);
    if (route == null) return;
    // Already on that game: nothing to open.
    if (notice.isForGame(activeGameId.value)) return;
    unawaited(nav.push(route));
  }

  Future<String?> _waitForUser() async {
    final auth = _firebaseAuth;
    if (auth.currentUser != null) return auth.currentUser!.uid;
    try {
      final user = await auth
          .authStateChanges()
          .firstWhere((u) => u != null)
          .timeout(const Duration(seconds: 15));
      return user?.uid;
    } on TimeoutException {
      return null;
    }
  }

  /// Route for a notification, or null when it has no destination.
  Route<void>? routeFor(NoticeData n, String uid) {
    switch (n.screen) {
      case 'game':
        final id = n.gameId;
        if (id == null) return null;
        return MaterialPageRoute<void>(builder: (_) => OnlineGameScreen(gameId: id, me: uid));
      case 'invites':
      case 'table':
        return MaterialPageRoute<void>(builder: (_) => const InvitesScreen());
      case 'friends':
        return MaterialPageRoute<void>(builder: (_) => const FriendsScreen());
    }
    return null;
  }
}
