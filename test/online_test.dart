import 'dart:async';

import 'package:farkle/settings/game_timings.dart';
import 'package:farkle/app.dart';
import 'package:farkle/online/online_service.dart';
import 'package:farkle/widgets/die_face.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

late String me;

/// Service dont les coups n'aboutissent que quand on ouvre [gate].
class SlowOnlineService extends FakeOnlineService {
  final gate = Completer<void>();

  @override
  Future<void> bank(String gameId, Set<int> selection) async {
    await gate.future;
    return super.bank(gameId, selection);
  }
}

/// Copie de [g] avec un autre dernier événement.
OnlineGame withEvent(OnlineGame g, GameEventInfo e) => OnlineGame(
  id: g.id,
  players: g.players,
  pseudos: g.pseudos,
  didactic: g.didactic,
  scores: g.scores,
  turns: g.turns,
  current: g.current,
  round: g.round,
  turn: g.turn,
  status: g.status,
  winner: g.winner,
  lastEvent: e,
);

Future<FakeOnlineService> openWithGame(
  WidgetTester tester,
  OnlineGame Function(String me) build, {
  FakeOnlineService? service,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService()..passwords['moi@x.fr'] = 'motdepasse';
  await accounts.signIn(email: 'moi@x.fr', password: 'motdepasse');
  me = accounts.currentUser!.uid;
  accounts.pseudos[me] = 'Moi';
  final online = (service ?? FakeOnlineService())..put(build(me));
  await tester.pumpWidget(
    FarkleApp(
      accounts: accounts,
      social: FakeSocialService(me: me),
      online: online,
    ),
  );
  await tester.pumpAndSettle();
  return online;
}

DieLook lookOf(WidgetTester tester, int i) =>
    tester.widget<DieFace>(find.byKey(ValueKey('die-$i'))).look;

void main() {
  testWidgets('partie en cours sur l’accueil, puis ouverture', (tester) async {
    await openWithGame(tester, (me) => sampleGame(me: me));
    expect(find.text('Parties en cours'), findsOneWidget);
    expect(find.text('Contre Bob'), findsOneWidget);
    expect(find.textContaining('à vous de jouer'), findsOneWidget);
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    expect(find.text('À vous de jouer'), findsOneWidget);
    expect(find.text('Bob a mis 450 points en banque.'), findsOneWidget);
    // Les deux modes sont affichés.
    expect(find.text('Aide didactique'), findsOneWidget);
    expect(find.text('Mode strict'), findsOneWidget);
  });

  testWidgets('didactique : aide affichée, coup envoyé au serveur', (
    tester,
  ) async {
    final online = await openWithGame(tester, (me) => sampleGame(me: me));
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    expect(lookOf(tester, 0), DieLook.scoring);
    expect(find.text('Combinaisons de ce lancer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Banquer  (+100 pts)'));
    await tester.pumpAndSettle();
    expect(online.moves, ['bank 0']);
  });

  testWidgets(
    'strict : aucune aide, refus du serveur affiché sans explication',
    (tester) async {
      final online = await openWithGame(
        tester,
        (me) => sampleGame(me: me, myDidactic: false),
      );
      await tester.tap(find.text('Contre Bob'));
      await tester.pumpAndSettle();
      expect(lookOf(tester, 0), DieLook.rolled);
      expect(find.text('Combinaisons de ce lancer'), findsNothing);

      online.refuseWith = 'invalid-selection';
      await tester.tap(find.byKey(const ValueKey('die-1'))); // un 2
      await tester.pump();
      await tester.tap(find.text('Banquer'));
      await tester.pumpAndSettle();
      expect(find.text('Sélection invalide.'), findsOneWidget);
      expect(online.moves, isEmpty);
    },
  );

  testWidgets('tour de l’adversaire : rien à jouer', (tester) async {
    await openWithGame(tester, (me) => sampleGame(me: me, current: 'bob'));
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Au tour de Bob'), findsOneWidget);
    expect(find.text('En attente de Bob…'), findsOneWidget);
    expect(find.text('Banquer'), findsNothing);
    expect(
      tester.widget<DieFace>(find.byKey(const ValueKey('die-0'))).onTap,
      isNull,
    );
  });

  testWidgets('abandon confirmé, puis partie terminée', (tester) async {
    final online = await openWithGame(tester, (me) => sampleGame(me: me));
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abandonner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abandonner').last);
    await tester.pumpAndSettle();
    expect(online.moves, ['abandon']);
    online.put(
      sampleGame(me: me, status: OnlineStatus.abandoned, winner: 'bob'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Défaite'), findsOneWidget);
    expect(find.text('Vous avez abandonné.'), findsOneWidget);
  });

  testWidgets('historique : bilan et modes', (tester) async {
    final online = await openWithGame(tester, (me) => sampleGame(me: me));
    online.entries.addAll([
      const HistoryEntry(
        gameId: 'a',
        opponentPseudo: 'Bob',
        won: true,
        myScore: 4050,
        opponentScore: 1200,
        myDidactic: false,
        opponentDidactic: true,
        abandoned: false,
      ),
      const HistoryEntry(
        gameId: 'b',
        opponentPseudo: 'Alice',
        won: false,
        myScore: 800,
        opponentScore: 4100,
        myDidactic: true,
        opponentDidactic: true,
        abandoned: false,
      ),
    ]);
    await tester.tap(find.text('Historique de mes parties'));
    await tester.pumpAndSettle();
    expect(find.text('1 victoire sur 2 parties'), findsOneWidget);
    expect(find.text('Victoire contre Bob'), findsOneWidget);
    expect(find.text('4050 – 1200'), findsOneWidget);
  });

  testWidgets('A-13 bust de l’adversaire : dés rouges, puis message', (
    tester,
  ) async {
    final online = await openWithGame(
      tester,
      (me) => sampleGame(me: me, current: 'bob'),
    );
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Bust !'), findsNothing);

    // Le serveur annonce le bust de Bob ; c'est maintenant à moi.
    online.put(
      withEvent(
        sampleGame(me: me, rolled: false),
        const GameEventInfo(type: 'bust', by: 'bob', dice: [2, 3, 4, 6, 2, 3]),
      ),
    );
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      expect(lookOf(tester, i), DieLook.bust);
    }
    expect(find.text('Bust !'), findsNothing);
    final bank = find.ancestor(
      of: find.text('Lancer les dés'),
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(bank).onPressed, isNull);

    await tester.pump(bustRedDiceDelay - const Duration(milliseconds: 100));
    expect(find.text('Bust !'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Bust !'), findsOneWidget);
    expect(find.text('Bob a fait un bust.'), findsOneWidget);

    // Le message dure bustMessageDuration (1,2 s).
    await tester.pump(bustMessageDuration - const Duration(milliseconds: 200));
    expect(find.text('Bust !'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Bust !'), findsNothing);
    expect(tester.widget<FilledButton>(bank).onPressed, isNotNull);
  });

  testWidgets('A-13 un ancien bust à l’ouverture ne rejoue pas la séquence', (
    tester,
  ) async {
    await openWithGame(
      tester,
      (me) => withEvent(
        sampleGame(me: me),
        const GameEventInfo(type: 'bust', by: 'bob', dice: [2, 3, 4, 6, 2, 3]),
      ),
    );
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Bust !'), findsNothing);
    expect(lookOf(tester, 0), DieLook.scoring);
  });

  testWidgets('A-14 les dés roulent pendant l’attente du serveur', (
    tester,
  ) async {
    final service = SlowOnlineService();
    await openWithGame(tester, (me) => sampleGame(me: me), service: service);
    await tester.tap(find.text('Contre Bob'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rolling-1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump();
    await tester.tap(find.text('Banquer  (+100 pts)'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('rolling-1')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    service.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rolling-1')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(service.moves, ['bank 0']);
  });
}
