import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'account/firebase_account_service.dart';
import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(FarkleApp(accounts: FirebaseAccountService()));
}
