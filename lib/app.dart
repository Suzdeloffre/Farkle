import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import 'account/account_scope.dart';
import 'account/account_service.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

class FarkleApp extends StatelessWidget {
  const FarkleApp({super.key, required this.accounts, this.rollDie});

  /// Service de comptes (Firebase dans l'appli, faux service dans les tests).
  final AccountService accounts;

  /// Source des dés ; remplacée dans les tests pour des lancers prévisibles.
  final DieRoller? rollDie;

  @override
  Widget build(BuildContext context) {
    return AccountScope(
      service: accounts,
      child: MaterialApp(
        title: 'Farkle',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: HomeScreen(rollDie: rollDie),
      ),
    );
  }
}
