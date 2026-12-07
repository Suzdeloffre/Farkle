import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import 'account/account_scope.dart';
import 'account/account_service.dart';
import 'app_keys.dart';
import 'chat/chat_scope.dart';
import 'chat/chat_service.dart';
import 'online/online_scope.dart';
import 'online/online_service.dart';
import 'screens/home_screen.dart';
import 'social/social_scope.dart';
import 'social/social_service.dart';
import 'theme/app_theme.dart';

class FarkleApp extends StatelessWidget {
  const FarkleApp({
    super.key,
    required this.accounts,
    required this.social,
    required this.online,
    this.chat,
    this.rollDie,
  });

  /// Service de comptes (Firebase dans l'appli, faux service dans les tests).
  final AccountService accounts;

  /// Amis et invitations.
  final SocialService social;

  /// Parties en ligne.
  final OnlineService online;

  /// Chat chiffré (Firebase par défaut ; absent si Firebase n'est pas initialisé).
  final ChatService? chat;

  /// Source des dés ; remplacée dans les tests pour des lancers prévisibles.
  final DieRoller? rollDie;

  @override
  Widget build(BuildContext context) {
    return AccountScope(
      service: accounts,
      child: SocialScope(
        service: social,
        child: OnlineScope(
          service: online,
          child: ChatHost(
            service: chat,
            child: MaterialApp(
              navigatorKey: appNavigatorKey,
              title: 'Farkle',
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(),
              home: HomeScreen(rollDie: rollDie),
            ),
          ),
        ),
      ),
    );
  }
}
