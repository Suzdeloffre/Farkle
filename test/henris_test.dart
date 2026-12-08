import 'package:farkle/screens/game_screen.dart';
import 'package:farkle/screens/setup_screen.dart';
import 'package:farkle/settings/game_timings.dart';
import 'package:farkle/settings/henris_mode_store.dart';
import 'package:farkle/widgets/die_face.dart';
import 'package:farkle_rules/farkle_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _ScriptedBot extends HenrisBot {
  _ScriptedBot(this.actions);
  final List<BotAction> actions;

  @override
  BotAction decide(TurnState turn, {required int myTotal}) =>
      actions.removeAt(0);
}

int _next = 0;
int _dice() => const [1, 2, 3, 4, 6, 6, 5, 2, 3, 4, 6, 6][_next++ % 12];

DieLook _look(WidgetTester tester, int i) =>
    tester.widget<DieFace>(find.byKey(ValueKey('die-$i'))).look;

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
}

/// Partie où Henris joue en premier, avec les délais PAR DÉFAUT.
Future<void> _pumpBotGame(WidgetTester tester) async {
  _bigScreen(tester);
  _next = 0;
  await tester.pumpWidget(
    MaterialApp(
      home: GameScreen(
        match: Match.start(const [
          PlayerScore(name: henrisName, isBot: true, didactic: false),
          PlayerScore(name: 'Alice'),
        ]),
        rollDie: _dice,
        bot: _ScriptedBot([
          const BotKeepAndReroll({0}),
          const BotBank({1}),
        ]),
      ),
    ),
  );
}

Future<void> _stop(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

Future<MemoryHenrisModeStore> _openDialog(
  WidgetTester tester, {
  bool? last,
}) async {
  _bigScreen(tester);
  final store = MemoryHenrisModeStore(last);
  await tester.pumpWidget(
    MaterialApp(home: SetupScreen(henrisModeStore: store)),
  );
  await tester.tap(find.byKey(const ValueKey('play-henris')));
  await tester.pumpAndSettle();
  return store;
}

bool _isHighlighted(WidgetTester tester, String key) => find
    .descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.textContaining('dernier choix'),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  /// Starts the bot's pause, waits it out and shows the roll.
  Future<void> rolled(WidgetTester tester) async {
    await tester.pump(); // starts the pause before the roll
    await tester.pump(henrisRollDelay);
  }

  testWidgets('A-40 Henris lance ses dés après sa pause de 0,8 s', (
    tester,
  ) async {
    await _pumpBotGame(tester);
    await rolled(tester);
    expect(_look(tester, 0), DieLook.rolled);
    await _stop(tester);
  });

  testWidgets('A-100 Henris attend avant de lancer, puis lance', (
    tester,
  ) async {
    await _pumpBotGame(tester);
    await tester.pump();
    await tester.pump(henrisRollDelay - const Duration(milliseconds: 1));
    expect(_look(tester, 0), DieLook.idle, reason: 'pause : rien lancé');
    await tester.pump(const Duration(milliseconds: 2));
    expect(_look(tester, 0), DieLook.rolled, reason: 'pause finie : lancé');
    await _stop(tester);
  });

  testWidgets('A-41 les dés s’affichent avant que Henris les sélectionne', (
    tester,
  ) async {
    await _pumpBotGame(tester);
    await rolled(tester);
    expect(_look(tester, 0), DieLook.rolled, reason: 'dés visibles d’abord');
    await tester.pump();
    expect(_look(tester, 0), DieLook.selected);
    await _stop(tester);
  });

  testWidgets('A-42 la sélection de Henris reste visible 1,5 s', (
    tester,
  ) async {
    await _pumpBotGame(tester);
    await rolled(tester);
    await tester.pump(); // sélection affichée
    await tester.pump(henrisSelectionDelay - const Duration(milliseconds: 100));
    expect(_look(tester, 0), DieLook.selected);
    await tester.pump(const Duration(milliseconds: 99));
    expect(_look(tester, 0), DieLook.selected, reason: '1,499 s : pas validé');
    await tester.pump(const Duration(milliseconds: 2));
    expect(_look(tester, 0), DieLook.locked, reason: '1,5 s : validé');
    await _stop(tester);
  });

  testWidgets('A-43 après validation, Henris relance aussitôt', (tester) async {
    await _pumpBotGame(tester);
    await rolled(tester);
    await tester.pump();
    await tester.pump(henrisSelectionDelay);
    // Le dé gardé est verrouillé et les 5 autres viennent d'être relancés.
    expect(_look(tester, 0), DieLook.locked);
    expect(_look(tester, 1), DieLook.rolled);
    await _stop(tester);
  });

  testWidgets('A-44 « Jouer contre Henris » ouvre le choix du mode', (
    tester,
  ) async {
    await _openDialog(tester);
    expect(find.byKey(const ValueKey('henris-mode-strict')), findsOneWidget);
    expect(find.byKey(const ValueKey('henris-mode-didactic')), findsOneWidget);
    expect(find.textContaining('Aucune aide'), findsOneWidget);
    expect(find.textContaining('mis en évidence'), findsOneWidget);
    expect(find.byType(GameScreen), findsNothing);
  });

  testWidgets('A-45 choisir Strict lance la partie avec le joueur strict', (
    tester,
  ) async {
    await _openDialog(tester);
    await tester.tap(find.byKey(const ValueKey('henris-mode-strict')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final game = tester.widget<GameScreen>(find.byType(GameScreen));
    expect(game.match.players[0].didactic, isFalse);
    expect(game.match.players[1].isBot, isTrue);
    await _stop(tester);
  });

  testWidgets('A-46 choisir Didactique lance la partie avec l’aide', (
    tester,
  ) async {
    await _openDialog(tester, last: false);
    await tester.tap(find.byKey(const ValueKey('henris-mode-didactic')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final game = tester.widget<GameScreen>(find.byType(GameScreen));
    expect(game.match.players[0].didactic, isTrue);
    await _stop(tester);
  });

  testWidgets('A-47 le dernier choix est mis en avant dans la fenêtre', (
    tester,
  ) async {
    await _openDialog(tester, last: false);
    expect(_isHighlighted(tester, 'henris-mode-strict'), isTrue);
    expect(_isHighlighted(tester, 'henris-mode-didactic'), isFalse);
  });

  testWidgets('A-48 le choix est mémorisé pour la fois suivante', (
    tester,
  ) async {
    final store = await _openDialog(tester);
    expect(
      _isHighlighted(tester, 'henris-mode-didactic'),
      isTrue,
      reason: 'par défaut : didactique',
    );
    await tester.tap(find.byKey(const ValueKey('henris-mode-strict')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(store.value, isFalse);
    await _stop(tester);
  });

  testWidgets('A-49 annuler ne lance rien et ne change pas la mémoire', (
    tester,
  ) async {
    final store = await _openDialog(tester, last: true);
    await tester.tap(find.byKey(const ValueKey('henris-mode-cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(GameScreen), findsNothing);
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(store.value, isTrue);
  });
}
