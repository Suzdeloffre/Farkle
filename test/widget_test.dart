import 'package:farkle/app.dart';
import 'package:farkle/widgets/die_face.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

/// Dés prévus à l'avance, pour des parties reproductibles.
class ScriptedDice {
  ScriptedDice(List<int> values) : _values = [...values];
  final List<int> _values;
  int roll() => _values.removeAt(0);
}

Future<void> startGame(
  WidgetTester tester,
  ScriptedDice dice, {
  bool firstPlayerStrict = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    FarkleApp(
      accounts: FakeAccountService(),
      social: FakeSocialService(),
      online: FakeOnlineService(),
      rollDie: dice.roll,
    ),
  );
  await tester.tap(find.text('Partie locale'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('name-0')), 'Alice');
  await tester.enterText(find.byKey(const ValueKey('name-1')), 'Bob');
  if (firstPlayerStrict) {
    await tester.tap(find.byKey(const ValueKey('didactic-0')));
  }
  await tester.tap(find.text('Commencer la partie'));
  await tester.pumpAndSettle();
}

DieLook lookOf(WidgetTester tester, int i) =>
    tester.widget<DieFace>(find.byKey(ValueKey('die-$i'))).look;

void main() {
  testWidgets('configuration : 2 à 10 joueurs', (tester) async {
    await tester.pumpWidget(
      FarkleApp(
        accounts: FakeAccountService(),
        social: FakeSocialService(),
        online: FakeOnlineService(),
      ),
    );
    await tester.tap(find.text('Partie locale'));
    await tester.pumpAndSettle();
    expect(find.text('Commencer la partie'), findsOneWidget);
    expect(find.text('Minimum 2 joueurs'), findsOneWidget);
    await tester.tap(find.text('+'));
    await tester.pump();
    expect(find.byKey(const ValueKey('name-2')), findsOneWidget);
  });

  testWidgets('mode didactique : mise en évidence, combinaisons, banque', (
    tester,
  ) async {
    await startGame(tester, ScriptedDice([1, 2, 3, 4, 6, 6]));
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Aide didactique'), findsOneWidget);

    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    expect(lookOf(tester, 0), DieLook.scoring);
    expect(lookOf(tester, 1), DieLook.rolled);
    expect(find.text('Combinaisons de ce lancer'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    expect(find.text('+100 pts'), findsOneWidget);

    await tester.tap(find.text('Banquer  (+100 pts)'));
    await tester.pumpAndSettle();
    expect(find.text('Tableau des scores'), findsOneWidget);
    expect(find.text('Après le tour 1'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);

    await tester.tap(find.text('Tour suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Bob'), findsOneWidget);
  });

  testWidgets('mode strict : aucune aide, sélection interdite refusée', (
    tester,
  ) async {
    await startGame(
      tester,
      ScriptedDice([1, 2, 3, 4, 6, 6]),
      firstPlayerStrict: true,
    );
    expect(find.text('Mode strict'), findsOneWidget);

    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    expect(
      lookOf(tester, 0),
      DieLook.rolled,
      reason: 'pas de mise en évidence',
    );
    expect(find.text('Combinaisons de ce lancer'), findsNothing);

    // Un 1 et un 2 : le 2 ne marque pas.
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.tap(find.byKey(const ValueKey('die-1')));
    await tester.pump();
    expect(
      find.text('Banquer'),
      findsOneWidget,
      reason: 'pas de montant annoncé',
    );

    await tester.tap(find.text('Banquer'));
    await tester.pump();
    expect(find.text('Sélection invalide.'), findsOneWidget);
    expect(find.text('Tableau des scores'), findsNothing);
  });

  testWidgets('bust : dialogue, puis tour perdu', (tester) async {
    await startGame(tester, ScriptedDice([1, 2, 3, 4, 6, 6, 2, 3, 4, 6, 2]));
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Garder et relancer'));
    await tester.pumpAndSettle();
    expect(find.text('Bust !'), findsOneWidget);

    await tester.tap(find.text('Compris'));
    await tester.pumpAndSettle();
    expect(find.textContaining('BUST', findRichText: true), findsWidgets);
  });

  testWidgets('quitter affiche le classement', (tester) async {
    await startGame(tester, ScriptedDice([]));
    await tester.tap(find.text('Quitter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitter').last);
    await tester.pumpAndSettle();
    expect(find.text('Partie arrêtée'), findsOneWidget);
    await tester.tap(find.text('Nouvelle partie'));
    await tester.pumpAndSettle();
    expect(find.text('Commencer la partie'), findsOneWidget);
  });
}
