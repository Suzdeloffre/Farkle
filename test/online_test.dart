import 'package:farkle/app.dart';
import 'package:farkle/online/online_service.dart';
import 'package:farkle/widgets/die_face.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

late String me;

Future<FakeOnlineService> openWithGame(
  WidgetTester tester,
  OnlineGame Function(String me) build,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService()..passwords['moi@x.fr'] = 'motdepasse';
  await accounts.signIn(email: 'moi@x.fr', password: 'motdepasse');
  me = accounts.currentUser!.uid;
  accounts.pseudos[me] = 'Moi';
  final online = FakeOnlineService()..put(build(me));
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
}
