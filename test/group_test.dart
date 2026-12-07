import 'package:farkle/app.dart';
import 'package:farkle/online/online_service.dart';
import 'package:farkle/social/social_service.dart';
import 'package:farkle/widgets/die_face.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

late String me;

/// Ouvre l'appli connectée ; [friends] : uid → pseudo de mes amis.
Future<(FakeOnlineService, FakeSocialService)> openApp(
  WidgetTester tester, {
  Map<String, String> friends = const {},
  void Function(FakeOnlineService online, String me)? setup,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService()..passwords['moi@x.fr'] = 'motdepasse';
  await accounts.signIn(email: 'moi@x.fr', password: 'motdepasse');
  me = accounts.currentUser!.uid;
  accounts.pseudos[me] = 'Moi';
  final social = FakeSocialService(me: me, players: {...friends});
  for (final uid in friends.keys) {
    social.links[pairId(me, uid)] = (requester: me, accepted: true);
  }
  final online = FakeOnlineService();
  setup?.call(online, me);
  await tester.pumpWidget(
    FarkleApp(accounts: accounts, social: social, online: online),
  );
  await tester.pumpAndSettle();
  return (online, social);
}

DieLook lookOf(WidgetTester tester, int i) =>
    tester.widget<DieFace>(find.byKey(ValueKey('die-$i'))).look;

OnlineTable table({
  required String host,
  required Map<String, Seat> seats,
  TableStatus status = TableStatus.lobby,
  String id = 't1',
}) => OnlineTable(
  id: id,
  host: host,
  members: seats.keys.toList(),
  seats: seats,
  pseudos: {for (final u in seats.keys) u: u == host ? 'Hôte' : u},
  status: status,
  gameId: status == TableStatus.started ? id : null,
);

const joined = Seat(status: SeatStatus.joined, didactic: true);
const invited = Seat(status: SeatStatus.invited);

Future<void> openFirstGame(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('A-20 la sélection du joueur actif est publiée (150 ms)', (
    tester,
  ) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) => o.put(sampleGame(me: me)),
    );
    await openFirstGame(tester, 'Contre Bob');
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.tap(find.byKey(const ValueKey('die-0')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(online.selections, isEmpty, reason: 'clics regroupés');
    await tester.pump(const Duration(milliseconds: 100));
    expect(online.selections, ['0'], reason: 'une seule écriture');
  });

  testWidgets('A-20 les autres voient la sélection en direct', (tester) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) => o.put(sampleGame(me: me, current: 'bob')),
    );
    await openFirstGame(tester, 'Contre Bob');
    expect(lookOf(tester, 1), DieLook.rolled);
    online.setLive(const LiveSelection(by: 'bob', selection: {1, 2}));
    await tester.pump();
    await tester.pump();
    expect(lookOf(tester, 1), DieLook.selected);
    expect(lookOf(tester, 2), DieLook.selected);
    expect(
      tester.widget<DieFace>(find.byKey(const ValueKey('die-1'))).onTap,
      isNull,
    );
    // Sélection ancienne d'un autre joueur : ignorée.
    online.setLive(const LiveSelection(by: 'cat', selection: {3}));
    await tester.pump();
    await tester.pump();
    expect(lookOf(tester, 3), DieLook.rolled);
    expect(lookOf(tester, 1), DieLook.rolled);
  });

  testWidgets('A-23 ouvrir une partie réveille le serveur', (tester) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) => o.put(sampleGame(me: me)),
    );
    expect(online.warmups, isEmpty);
    await openFirstGame(tester, 'Contre Bob');
    expect(online.warmups, ['g1']);
  });

  testWidgets('A-25 l’accueil n’écoute plus les parties sous une partie', (
    tester,
  ) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) => o.put(sampleGame(me: me)),
    );
    expect(online.activeGamesListeners, 1);
    await openFirstGame(tester, 'Contre Bob');
    expect(online.activeGamesListeners, 0);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(online.activeGamesListeners, 1);
  });

  testWidgets('A-30 choisir des amis (5 au plus) et inviter', (tester) async {
    final (online, _) = await openApp(
      tester,
      friends: {
        'ann': 'Anne',
        'bob': 'Bob',
        'cat': 'Cathy',
        'dan': 'Dan',
        'eve': 'Eve',
        'fay': 'Fay',
      },
      setup: (o, me) =>
          o.putTable(table(host: me, seats: {me: joined, 'bob': invited})),
    );
    await tester.tap(find.text('Invitations'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group-game')));
    await tester.pumpAndSettle();

    // Recherche par pseudo.
    await tester.enterText(find.byKey(const ValueKey('friend-search')), 'ca');
    await tester.pump();
    expect(find.byKey(const ValueKey('friend-cat')), findsOneWidget);
    expect(find.byKey(const ValueKey('friend-bob')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('friend-search')), '');
    await tester.pump();

    for (final uid in ['ann', 'bob', 'cat', 'dan', 'eve']) {
      await tester.tap(find.byKey(ValueKey('friend-$uid')));
      await tester.pump();
    }
    expect(find.text('Invités : 5 / 5'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('friend-fay')));
    await tester.pump();
    expect(find.byKey(const ValueKey('chip-fay')), findsNothing);

    // Une pastille se retire.
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const ValueKey('chip-eve')),
            matching: find.byType(Icon),
          )
          .last,
    );
    await tester.pump();
    expect(find.text('Invités : 4 / 5'), findsOneWidget);

    await tester.tap(find.text('Strict'));
    await tester.pump();
    await tester.tap(find.text('Inviter'));
    await tester.pumpAndSettle();
    expect(online.calls, ['create ann,bob,cat,dan strict']);
    expect(find.text('Salon'), findsOneWidget);
  });

  testWidgets('A-31 salon : statuts, présence, retirer, lancer', (
    tester,
  ) async {
    late FakeOnlineService fake;
    final (online, _) = await openApp(
      tester,
      setup: (o, me) {
        fake = o;
        o.putTable(
          table(
            host: me,
            seats: {
              me: joined,
              'bob': invited,
              'cat': const Seat(status: SeatStatus.declined),
            },
          ),
        );
        o.setPresence('table:t1', {'bob'});
      },
    );
    await tester.tap(find.text('Invitations'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('table-t1')));
    await tester.pumpAndSettle();
    expect(find.text('En attente'), findsOneWidget);
    expect(find.text('Refusé'), findsOneWidget);
    expect(find.text('Hôte'), findsOneWidget);
    Color dot(String uid) =>
        tester.widget<Icon>(find.byKey(ValueKey('presence-$uid'))).color!;
    expect(dot('bob'), isNot(dot('cat')), reason: 'bob présent, cat absent');
    expect(online.presentOn, contains('table:t1'));

    // Un seul joueur a rejoint : on ne peut pas lancer.
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('start-table')))
          .onPressed,
      isNull,
    );

    fake.putTable(
      table(
        host: me,
        seats: {
          me: joined,
          'bob': joined,
          'cat': const Seat(status: SeatStatus.declined),
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('remove-bob')));
    await tester.pump();
    expect(online.calls, ['removeTable t1 bob']);
    await tester.tap(find.byKey(const ValueKey('start-table')));
    await tester.pump();
    expect(online.calls.last, 'start t1');

    // Le salon est lancé : la partie s'ouvre.
    fake.put(sampleGroupGame(me: me));
    fake.putTable(
      table(
        host: me,
        status: TableStatus.started,
        seats: {me: joined, 'bob': joined},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('À vous de jouer'), findsOneWidget);
  });

  testWidgets('A-31 invité : accepter avec son mode, ou refuser', (
    tester,
  ) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) =>
          o.putTable(table(host: 'hote', seats: {'hote': joined, me: invited})),
    );
    await tester.tap(find.text('Invitations'));
    await tester.pumpAndSettle();
    expect(find.text('En attente de votre réponse'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('table-t1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('start-table')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('accept-table')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mode strict'));
    await tester.pumpAndSettle();
    expect(online.calls, ['respond t1 yes']);
  });

  testWidgets(
    'A-95 présence sans signal périodique : entrée, arrière-plan, retour, sortie',
    (tester) async {
      final (online, _) = await openApp(
        tester,
        setup: (o, me) {
          o.put(sampleGroupGame(me: me, current: 'bob'));
          o.setPresence('game:t1', {'bob'});
        },
      );
      await openFirstGame(tester, 'Partie à 3 joueurs');
      expect(online.presenceLog, ['enter game:t1']);
      Color dot(String uid) =>
          tester.widget<Icon>(find.byKey(ValueKey('presence-$uid'))).color!;
      expect(dot('bob'), isNot(dot('cat')), reason: 'bob présent, cat absent');

      // Aucune écriture répétée en restant sur l'écran.
      await tester.pump(const Duration(minutes: 5));
      expect(online.presenceLog, ['enter game:t1']);

      // Appli en arrière-plan puis de retour.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(online.presentOn, isNot(contains('game:t1')));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(online.presentOn, contains('game:t1'));

      // Quitter l'écran retire la présence.
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(online.presenceLog.last, 'leave game:t1');
      expect(online.presentOn, isEmpty);
    },
  );

  testWidgets('A-33 compte à rebours puis demande de délai au serveur', (
    tester,
  ) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) => o.put(
        sampleGroupGame(
          me: me,
          current: 'bob',
          turnStartedAt: DateTime.now().subtract(
            const Duration(minutes: 3, seconds: 20),
          ),
        ),
      ),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    expect(find.text('Temps restant : 0:00'), findsOneWidget);
    expect(online.warmups, ['t1']);
    expect(online.presentOn, contains('game:t1'));
    await tester.pump(const Duration(seconds: 1));
    expect(online.calls, contains('claim t1'));
  });

  testWidgets('A-33 le délai restant s’affiche', (tester) async {
    await openApp(
      tester,
      setup: (o, me) => o.put(
        sampleGroupGame(
          me: me,
          turnStartedAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      ),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    final text = tester
        .widget<Text>(
          find.byKey(const ValueKey('countdown')).evaluate().isEmpty
              ? find.textContaining('Temps restant')
              : find.descendant(
                  of: find.byKey(const ValueKey('countdown')),
                  matching: find.byType(Text),
                ),
        )
        .data!;
    expect(text, matches(RegExp(r'Temps restant : (2:00|1:5\d)')));
  });

  testWidgets('A-33 l’hôte décide : retirer le joueur trop lent', (
    tester,
  ) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) =>
          o.put(sampleGroupGame(me: me, current: 'bob', askHostRemove: 'bob')),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    expect(find.text('Retirer Bob ?'), findsOneWidget);
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(online.calls, contains('removeGame t1 bob'));
  });

  testWidgets('A-33 l’hôte peut aussi garder le joueur', (tester) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) =>
          o.put(sampleGroupGame(me: me, current: 'bob', askHostRemove: 'bob')),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();
    expect(online.calls, contains('keep t1 bob'));
  });

  testWidgets('A-33 un non-hôte n’a pas la question', (tester) async {
    await openApp(
      tester,
      setup: (o, me) => o.put(
        sampleGroupGame(
          me: me,
          host: 'bob',
          current: 'cat',
          askHostRemove: 'cat',
        ),
      ),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    expect(find.text('Retirer Cat ?'), findsNothing);
    expect(find.textContaining('l’hôte décide'), findsOneWidget);
  });

  testWidgets('A-34 indication du dernier tour', (tester) async {
    await openApp(
      tester,
      setup: (o, me) => o.put(sampleGroupGame(me: me, finalRoundBy: 'cat')),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    expect(find.byKey(const ValueKey('final-round')), findsOneWidget);
    expect(find.textContaining('Dernier tour'), findsOneWidget);
  });

  testWidgets('A-35 joueur retiré : ligne grisée et mention « retiré »', (
    tester,
  ) async {
    await openApp(
      tester,
      setup: (o, me) => o.put(sampleGroupGame(me: me, removed: ['bob'])),
    );
    await openFirstGame(tester, 'Partie à 3 joueurs');
    expect(find.textContaining('(retiré)'), findsOneWidget);
    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byKey(const ValueKey('score-bob')),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, lessThan(1));
    expect(find.byKey(const ValueKey('presence-bob')), findsNothing);
    expect(find.byKey(const ValueKey('presence-cat')), findsOneWidget);
  });

  testWidgets('A-35 l’historique montre les parties de groupe', (tester) async {
    final (online, _) = await openApp(
      tester,
      setup: (o, me) => o.put(sampleGame(me: me)),
    );
    online.entries.add(
      const HistoryEntry(
        gameId: 'h1',
        opponentPseudo: '',
        won: false,
        myScore: 900,
        opponentScore: 0,
        myDidactic: true,
        opponentDidactic: true,
        abandoned: false,
        isGroup: true,
        rank: 2,
        scores: {'me': 900, 'bob': 4100, 'cat': 200},
        pseudos: {'me': 'Moi', 'bob': 'Bob', 'cat': 'Cat'},
        removed: ['cat'],
      ),
    );
    await tester.tap(find.text('Historique de mes parties'));
    await tester.pumpAndSettle();
    expect(find.text('Partie à 3 joueurs : 2e place'), findsOneWidget);
    expect(find.text('Bob : 4100'), findsOneWidget);
    expect(find.text('Cat : 200 (retiré)'), findsOneWidget);
  });

  testWidgets('A-36 un duel existant n’a ni groupe ni compte à rebours', (
    tester,
  ) async {
    await openApp(tester, setup: (o, me) => o.put(sampleGame(me: me)));
    await openFirstGame(tester, 'Contre Bob');
    expect(find.textContaining('Temps restant'), findsNothing);
    expect(find.byKey(const ValueKey('score-bob')), findsNothing);
    expect(find.text('Abandonner'), findsOneWidget);
  });

  test(
    'A-36 un ancien document de partie se lit sans les champs de groupe',
    () {
      final g = OnlineGame.fromMap('old', {
        'players': ['a', 'b'],
        'pseudos': {'a': 'A', 'b': 'B'},
        'didactic': {'a': true, 'b': true},
        'scores': {'a': 0, 'b': 0},
        'turns': {'a': [], 'b': []},
        'current': 'a',
        'round': 1,
        'turn': {
          'dice': [1, 1, 1, 1, 1, 1],
          'locked': [],
          'turnScore': 0,
          'phase': 'awaitingRoll',
          'isFirstRoll': true,
        },
        'status': 'active',
      });
      expect(g.isGroup, isFalse);
      expect(g.removed, isEmpty);
      expect(g.turnLimitSec, 86400);
      expect(g.finalRoundBy, isNull);
      expect(g.askHostRemove, isNull);
    },
  );

  test('A-30 un document de groupe se lit avec ses champs', () {
    final g = OnlineGame.fromMap('t1', {
      'kind': 'group',
      'host': 'a',
      'tableId': 't1',
      'players': ['a', 'b', 'c'],
      'removed': ['c'],
      'turnLimitSec': 180,
      'finalRound': {'by': 'b'},
      'askHostRemove': 'a',
      'pseudos': {'a': 'A', 'b': 'B', 'c': 'C'},
      'didactic': {'a': true, 'b': true, 'c': false},
      'scores': {'a': 0, 'b': 4000, 'c': 0},
      'turns': {'a': [], 'b': [], 'c': []},
      'current': 'a',
      'round': 3,
      'turn': {
        'dice': [1, 1, 1, 1, 1, 1],
        'locked': [],
        'turnScore': 0,
        'phase': 'awaitingRoll',
        'isFirstRoll': true,
      },
      'status': 'active',
    });
    expect(g.isGroup, isTrue);
    expect(g.removed, ['c']);
    expect(g.turnDuration, const Duration(minutes: 3));
    expect(g.finalRoundBy, 'b');
    expect(g.askHostRemove, 'a');
    expect(g.activePlayers, ['a', 'b']);
  });
}
