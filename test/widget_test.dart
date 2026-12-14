import 'dart:math';

import 'package:farkle/app.dart';
import 'package:farkle/screens/game_screen.dart';
import 'package:farkle/settings/game_timings.dart';
import 'package:farkle/widgets/dice_board.dart';
import 'package:farkle/widgets/die_face.dart';
import 'package:farkle_rules/farkle_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

/// Dés prévus à l'avance, pour des parties reproductibles.
class ScriptedDice {
  ScriptedDice(List<int> values) : _values = [...values];
  final List<int> _values;
  int roll() => _values.removeAt(0);
}

/// Bot de test : joue les gestes prévus à l'avance.
class ScriptedBot extends HenrisBot {
  ScriptedBot(this.actions);
  final List<BotAction> actions;

  @override
  BotAction decide(TurnState turn, {required int myTotal}) =>
      actions.removeAt(0);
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
    // A-111 : plus de tableau entre les tours, le tour passe directement.
    expect(find.text('Tableau des scores'), findsNothing);
    expect(find.text('Alice a mis 100 points en banque.'), findsOneWidget);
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

  testWidgets('A-12 bust : dés rouges, puis « Bust ! », puis le tour passe', (
    tester,
  ) async {
    await startGame(tester, ScriptedDice([1, 2, 3, 4, 6, 6, 2, 3, 4, 6, 2]));
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Garder et relancer'));
    await tester.pump();

    // Temps 1 : dés rouges, pas encore de message.
    expect(lookOf(tester, 0), DieLook.locked);
    for (var i = 1; i < 6; i++) {
      expect(lookOf(tester, i), DieLook.bust);
    }
    expect(find.text('Bust !'), findsNothing);

    // Les dés restent rouges bustRedDiceDelay (1,5 s) avant le message.
    await tester.pump(bustRedDiceDelay - const Duration(milliseconds: 100));
    expect(find.text('Bust !'), findsNothing);

    // Temps 2 : message rouge, boutons bloqués, le tour n'a pas encore passé.
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Bust !'), findsOneWidget);
    expect(find.text('Tableau des scores'), findsNothing);
    final bank = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Banquer'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(bank.onPressed, isNull);

    // Le message dure bustMessageDuration (1,2 s) : encore là juste avant.
    await tester.pump(bustMessageDuration - const Duration(milliseconds: 200));
    expect(find.text('Bust !'), findsOneWidget);
    expect(find.text('Tableau des scores'), findsNothing);

    // Temps 3 : le tour passe.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('last-turn')), findsOneWidget);
    expect(find.textContaining('a fait un bust'), findsOneWidget);
  });

  testWidgets('A-11 dés gardés dans la colonne de gauche', (tester) async {
    await startGame(
      tester,
      ScriptedDice([
        1,
        2,
        3,
        4,
        6,
        6,
        5,
        2,
        3,
        4,
        6,
        1,
        1,
        1,
        5,
        5,
        5,
        1,
        2,
        3,
        4,
        6,
        6,
      ]),
    );
    Finder inColumn(int i) => find.descendant(
      of: find.byKey(const ValueKey('locked-column')),
      matching: find.byKey(ValueKey('die-$i')),
    );
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    expect(inColumn(0), findsNothing, reason: 'rien de gardé au départ');

    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Garder et relancer'));
    await tester.pump();
    expect(inColumn(0), findsOneWidget);
    expect(inColumn(1), findsNothing, reason: 'dés relancés au centre');
    expect(lookOf(tester, 0), DieLook.locked);
  });

  testWidgets('A-11 dés chauds : les 6 dés reviennent au centre', (
    tester,
  ) async {
    await startGame(tester, ScriptedDice([1, 1, 1, 5, 5, 5, 1, 2, 3, 4, 6, 6]));
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byKey(ValueKey('die-$i')));
    }
    await tester.pump();
    await tester.tap(find.text('Relancer les 6 dés'));
    await tester.pump();
    final column = find.byKey(const ValueKey('locked-column'));
    expect(
      find.descendant(of: column, matching: find.byType(DieFace)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('center-dice')),
        matching: find.byType(DieFace),
      ),
      findsNWidgets(6),
    );
  });

  testWidgets('A-11 plateau de 5 dés gardés dans 360 dp sans débordement', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: DiceBoard(
              dice: const [1, 5, 1, 5, 1, 2],
              locked: const {0, 1, 2, 3, 4},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(DiceBoard)).width, 360);
  });

  testWidgets('A-111 A-112 bouton Scores : détail des tours, pas de tableau '
      'entre les tours', (tester) async {
    await startGame(tester, ScriptedDice([1, 5, 5, 2, 3, 4, 5, 5, 2, 3, 4]));
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Garder et relancer'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('die-1')));
    await tester.tap(find.byKey(const ValueKey('die-2')));
    await tester.pump();
    await tester.tap(find.text('Banquer  (+200 pts)'));
    await tester.pumpAndSettle();
    expect(find.text('Tableau des scores'), findsNothing);
    expect(find.text('Bob'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('scores-button')));
    await tester.pumpAndSettle();
    expect(find.text('Tableau des scores'), findsOneWidget);
    expect(find.text('Tour 1 · Alice'), findsOneWidget);
    expect(find.text('+200 pts'), findsOneWidget);
    expect(find.text('+100'), findsNWidgets(2));
    await tester.tap(find.text('Retour à la partie'));
    await tester.pumpAndSettle();
    expect(find.text('Lancer les dés'), findsOneWidget);
  });

  testWidgets('A-108 Henris prend ses dés un par un', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final dice = ScriptedDice([1, 5, 5, 2, 3, 4]);
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          match: Match.start(const [
            PlayerScore(name: 'Henris', isBot: true, didactic: false),
            PlayerScore(name: 'Alice'),
          ]),
          rollDie: dice.roll,
          bot: ScriptedBot([
            const BotBank({0, 1, 2}),
          ]),
          botRollDelay: const Duration(milliseconds: 10),
          botSelectionDelay: const Duration(milliseconds: 10),
          botPickDelay: const Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pump(); // pause avant le lancer
    await tester.pump(const Duration(milliseconds: 10)); // lancer
    await tester.pump(); // premier dé choisi
    expect(lookOf(tester, 0), DieLook.selected);
    expect(lookOf(tester, 1), DieLook.rolled);
    await tester.pump(const Duration(milliseconds: 100));
    expect(lookOf(tester, 1), DieLook.selected);
    expect(lookOf(tester, 2), DieLook.rolled);
    await tester.pump(const Duration(milliseconds: 100));
    expect(lookOf(tester, 2), DieLook.selected);
    await tester.pumpAndSettle();
    expect(find.text('Henris a mis 200 points en banque.'), findsOneWidget);
  });

  testWidgets('A-10 Henris joue seul un tour, puis c’est au joueur', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final dice = ScriptedDice([1, 2, 3, 4, 6, 6, 5, 2, 3, 4, 6]);
    final bot = ScriptedBot([
      const BotKeepAndReroll({0}, folly: true),
      const BotBank({1}),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          match: Match.start(const [
            PlayerScore(name: 'Henris', isBot: true, didactic: false),
            PlayerScore(name: 'Alice'),
          ]),
          rollDie: dice.roll,
          bot: bot,
          botRollDelay: const Duration(milliseconds: 10),
          botSelectionDelay: const Duration(milliseconds: 10),
        ),
      ),
    );
    const step = Duration(milliseconds: 10);
    await tester.pump(); // démarre la pause avant le lancer
    await tester.pump(step); // lancer : dés affichés
    expect(lookOf(tester, 0), DieLook.rolled);
    expect(
      tester.widget<DieFace>(find.byKey(const ValueKey('die-0'))).onTap,
      isNull,
    );
    await tester.pump(); // sélection visible + phrase de bouffon
    expect(lookOf(tester, 0), DieLook.selected);
    await tester.tap(find.byKey(const ValueKey('die-1')), warnIfMissed: false);
    await tester.pump();
    expect(lookOf(tester, 1), DieLook.rolled, reason: 'dés non touchables');
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text && henrisQuips.any((q) => w.data?.contains(q) ?? false),
      ),
      findsOneWidget,
    );
    await tester.pump(step); // garde et relance
    expect(lookOf(tester, 0), DieLook.locked);
    await tester.pump(); // sélection de la banque
    expect(lookOf(tester, 1), DieLook.selected);
    await tester.pump(step); // banque
    await tester.pumpAndSettle();
    expect(find.text('Henris a mis 150 points en banque.'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(
              of: find.text('Lancer les dés'),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('A-10 le vrai Henris joue un tour complet sans erreur', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    for (var seed = 0; seed < 25; seed++) {
      final rng = Random(seed);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('seed-$seed'),
          home: GameScreen(
            match: Match.start(const [
              PlayerScore(name: henrisName, isBot: true, didactic: false),
              PlayerScore(name: 'Alice'),
            ]),
            rollDie: () => rng.nextInt(6) + 1,
            bot: HenrisBot(random: Random(seed)),
            botRollDelay: const Duration(milliseconds: 10),
            botSelectionDelay: const Duration(milliseconds: 10),
            botPickDelay: const Duration(milliseconds: 10),
            bustDelay: const Duration(milliseconds: 20),
            bustMessageDelay: const Duration(milliseconds: 20),
          ),
        ),
      );
      var done = false;
      for (var i = 0; i < 400 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        done = find.byKey(const ValueKey('last-turn')).evaluate().isNotEmpty;
      }
      expect(done, isTrue, reason: 'graine $seed : le tour de Henris finit');
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('A-10 Henris fait un bust : dés rouges, message, passage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final dice = ScriptedDice([1, 2, 3, 4, 6, 6, 2, 3, 4, 6, 2]);
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          match: Match.start(const [
            PlayerScore(name: 'Henris', isBot: true, didactic: false),
            PlayerScore(name: 'Alice'),
          ]),
          rollDie: dice.roll,
          bot: ScriptedBot([
            const BotKeepAndReroll({0}),
          ]),
          botRollDelay: const Duration(milliseconds: 10),
          botSelectionDelay: const Duration(milliseconds: 10),
          bustDelay: const Duration(milliseconds: 100),
          bustMessageDelay: const Duration(milliseconds: 60),
        ),
      ),
    );
    const step = Duration(milliseconds: 10);
    await tester.pump(); // démarre la pause avant le lancer
    await tester.pump(step); // lancer
    await tester.pump(); // sélection
    await tester.pump(step); // garde et relance : bust
    expect(lookOf(tester, 1), DieLook.bust);
    expect(find.text('Bust !'), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bust !'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.byKey(const ValueKey('last-turn')),
      findsNothing,
      reason: 'message 60 ms',
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    expect(find.text('Henris a fait un bust.'), findsOneWidget);
  });

  testWidgets('A-10 « Jouer contre Henris » : joueur nommé, Henris adverse', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      FarkleApp(
        accounts: FakeAccountService(),
        social: FakeSocialService(),
        online: FakeOnlineService(),
      ),
    );
    await tester.tap(find.text('Partie locale'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('play-henris')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('henris-mode-didactic')));
    await tester.pumpAndSettle();
    expect(find.text('Vous'), findsOneWidget);
    expect(find.text('Lancer les dés'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scores-button')));
    await tester.pumpAndSettle();
    expect(find.text(henrisName), findsOneWidget);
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

  testWidgets('A-102 les dés gardés ont le rang de leur validation', (
    tester,
  ) async {
    await startGame(
      tester,
      ScriptedDice([1, 2, 3, 4, 6, 6, 5, 2, 3, 4, 6, 1, 3, 3, 4, 6]),
    );
    Map<int, int> groups() =>
        tester.widget<DiceBoard>(find.byType(DiceBoard)).lockedGroup;
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    expect(groups(), isEmpty);
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Garder et relancer'));
    await tester.pump();
    expect(groups(), {0: 0});
    // Second roll: die 1 is the 5 (scores), keep it.
    await tester.tap(find.byKey(const ValueKey('die-1')));
    await tester.pump();
    await tester.tap(find.text('Garder et relancer'));
    await tester.pump();
    expect(groups(), {0: 0, 1: 1});
  });

  testWidgets('A-104 grand écran : boutons collés au plateau, largeur bornée', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          match: Match.start(const [
            PlayerScore(name: 'Alice'),
            PlayerScore(name: 'Bob'),
          ]),
          rollDie: ScriptedDice([1, 2, 3, 4, 6, 6]).roll,
        ),
      ),
    );
    await tester.tap(find.text('Lancer les dés'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    final board = tester.getRect(find.byType(DiceBoard));
    final button = find.ancestor(
      of: find.text('Garder et relancer'),
      matching: find.byType(FilledButton),
    );
    final buttonRect = tester.getRect(button);
    expect(buttonRect.top - board.bottom, lessThanOrEqualTo(48));
    expect(buttonRect.top, greaterThanOrEqualTo(board.bottom));
    expect(buttonRect.width, lessThanOrEqualTo(600));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
