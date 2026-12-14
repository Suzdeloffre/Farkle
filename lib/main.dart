import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'account/firebase_account_service.dart';
import 'app.dart';
import 'firebase_options.dart';
import 'notifications/push_service.dart';
import 'online/firebase_online_service.dart';
import 'security/app_check.dart';
import 'social/firebase_social_service.dart';
import 'theme/app_theme.dart';
import 'whats_new/whats_new.dart';
import 'widgets/splash.dart';
import 'widgets/tavern_loader.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Boot());
}

/// Starts Firebase, then shows the app.
///
/// While loading: on the web the HTML splash stays up (plain parchment
/// behind it); on Android the Flutter tavern loader is shown.
class _Boot extends StatefulWidget {
  const _Boot();

  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  late final Future<Widget> _app = _start();

  Future<Widget> _start() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Local cache: on the web it is off by default (IndexedDB, several tabs
    // allowed); on mobile it is already on.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      webPersistentTabManager: WebPersistentMultipleTabManager(),
    );
    await activateAppCheck();
    prefetchAppCheckToken();
    final push = pushService = PushService()..start();
    return FarkleApp(
      accounts: FirebaseAccountService(beforeSignOut: push.forgetDevice),
      social: FirebaseSocialService(),
      online: FirebaseOnlineService(),
      whatsNew: const PrefsWhatsNewStore(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _app,
      builder: (context, snap) {
        final app = snap.data;
        if (app != null) return _HideSplash(child: app);
        if (snap.hasError) {
          return _HideSplash(
            child: MaterialApp(
              title: 'Farkle',
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(),
              home: const Scaffold(
                body: Center(
                  child: Text(
                    'Impossible de démarrer l’appli. Rechargez la page.',
                  ),
                ),
              ),
            ),
          );
        }
        return MaterialApp(
          title: 'Farkle',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: Scaffold(body: kIsWeb ? null : const TavernLoader()),
        );
      },
    );
  }
}

/// Hides the HTML splash after the first frame of [child].
class _HideSplash extends StatefulWidget {
  const _HideSplash({required this.child});

  final Widget child;

  @override
  State<_HideSplash> createState() => _HideSplashState();
}

class _HideSplashState extends State<_HideSplash> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => hideSplash());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
