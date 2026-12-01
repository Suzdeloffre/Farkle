import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/setup_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const FarkleApp());
}

class FarkleApp extends StatelessWidget {
  const FarkleApp({super.key, this.rollDie});

  /// Source des dés ; remplacée dans les tests pour des lancers prévisibles.
  final DieRoller? rollDie;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Farkle',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: SetupScreen(rollDie: rollDie),
    );
  }
}
