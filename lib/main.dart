import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'account/firebase_account_service.dart';
import 'app.dart';
import 'firebase_options.dart';
import 'notifications/push_service.dart';
import 'online/firebase_online_service.dart';
import 'security/app_check.dart';
import 'social/firebase_social_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await activateAppCheck();
  prefetchAppCheckToken();
  final push = pushService = PushService()..start();
  runApp(
    FarkleApp(
      accounts: FirebaseAccountService(beforeSignOut: push.forgetDevice),
      social: FirebaseSocialService(),
      online: FirebaseOnlineService(),
    ),
  );
}
