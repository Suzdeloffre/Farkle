import 'package:farkle/account/account_service.dart';
import 'package:farkle/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

Future<FakeAccountService> openApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService();
  await tester.pumpWidget(
    FarkleApp(
      accounts: accounts,
      social: FakeSocialService(),
      online: FakeOnlineService(),
    ),
  );
  await tester.pumpAndSettle();
  return accounts;
}

void main() {
  group('validatePseudo', () {
    test('accepte les pseudos simples', () {
      expect(validatePseudo('Alice_42'), isNull);
      expect(validatePseudo('a-b'), isNull);
    });
    test('refuse les pseudos trop courts, trop longs ou accentués', () {
      expect(validatePseudo('ab'), isNotNull);
      expect(validatePseudo('a' * 21), isNotNull);
      expect(validatePseudo('Hélène'), isNotNull);
      expect(validatePseudo('a b c'), isNotNull);
    });
  });

  testWidgets('création de compte, choix du pseudo, déconnexion', (
    tester,
  ) async {
    final accounts = await openApp(tester);
    expect(find.text('Partie locale'), findsOneWidget);

    await tester.tap(find.text('Se connecter ou créer un compte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pas encore de compte ? En créer un'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('email')), 'a@b.fr');
    await tester.enterText(find.byKey(const ValueKey('password')), 'court');
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('8 caractères minimum.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('password')),
      'motdepasse',
    );
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(accounts.currentUser?.email, 'a@b.fr');
    expect(find.text('Choisir mon pseudo'), findsOneWidget);

    await tester.tap(find.text('Choisir mon pseudo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('pseudo')), 'Hélène');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Lettres sans accent, chiffres, - et _ uniquement.'),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(const ValueKey('pseudo')), 'Helene');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Connecté en tant que Helene'), findsOneWidget);

    await tester.tap(find.text('Mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('a@b.fr'), findsOneWidget);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Se connecter ou créer un compte'), findsOneWidget);
  });

  testWidgets('pseudo déjà pris et mauvais mot de passe', (tester) async {
    final accounts = await openApp(tester);
    accounts.passwords['x@y.fr'] = 'motdepasse';
    accounts.pseudos['quelqu-un'] = 'Alice';

    await tester.tap(find.text('Se connecter ou créer un compte'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('email')), 'x@y.fr');
    await tester.enterText(find.byKey(const ValueKey('password')), 'faux');
    await tester.tap(find.widgetWithText(FilledButton, 'Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Email ou mot de passe incorrect.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('password')),
      'motdepasse',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Se connecter'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choisir mon pseudo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('pseudo')), 'alice');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Ce pseudo est déjà pris.'), findsOneWidget);
  });
}
