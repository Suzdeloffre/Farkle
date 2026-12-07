import 'dart:async';

import 'package:farkle/account/account_service.dart';
import 'package:farkle/app.dart';
import 'package:farkle/online/shared_stream.dart';
import 'package:farkle/social/social_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

class _Counting extends FakeAccountService {
  int profileCalls = 0;
  @override
  Stream<Profile?> profile(String uid) {
    profileCalls++;
    return super.profile(uid);
  }
}

class _CountingSocial extends FakeSocialService {
  _CountingSocial({required super.me, required super.players});
  int friendsCalls = 0;
  int invitesCalls = 0;
  @override
  Stream<List<Friendship>> friendships() {
    friendsCalls++;
    return super.friendships();
  }

  @override
  Stream<List<Invite>> pendingInvites() {
    invitesCalls++;
    return super.pendingInvites();
  }
}

void main() {
  group('SharedStream', () {
    // A-70
    test('A-70 trois écouteurs, un seul abonnement amont', () async {
      var opens = 0;
      final src = StreamController<int>.broadcast();
      final shared = SharedStream<int>(() {
        opens++;
        return src.stream;
      });
      final seen = <List<int>>[[], [], []];
      final subs = [
        for (var i = 0; i < 3; i++) shared.stream.listen(seen[i].add),
      ];
      src.add(1);
      await Future<void>.delayed(Duration.zero);
      expect(opens, 1);
      expect(seen, [
        [1],
        [1],
        [1],
      ]);
      for (final s in subs) {
        await s.cancel();
      }
    });

    test('A-70 le même objet Stream est toujours renvoyé', () {
      final shared = SharedStream<int>(() => const Stream.empty());
      expect(identical(shared.stream, shared.stream), isTrue);
      final set = SharedStreams();
      expect(
        identical(
          set.of('k', () => const Stream<int>.empty()),
          set.of('k', () => const Stream<int>.empty()),
        ),
        isTrue,
      );
    });

    // A-71
    test(
      'A-71 le dernier écouteur ferme l’amont, le suivant le rouvre',
      () async {
        var opens = 0;
        var cancels = 0;
        final shared = SharedStream<int>(() {
          opens++;
          return (StreamController<int>(
            onCancel: () => cancels++,
          )..add(1)).stream;
        });
        final a = shared.stream.listen((_) {});
        final b = shared.stream.listen((_) {});
        await a.cancel();
        expect(cancels, 0);
        await b.cancel();
        await Future<void>.delayed(Duration.zero);
        expect(cancels, 1);
        final c = shared.stream.listen((_) {});
        expect(opens, 2);
        await c.cancel();
      },
    );

    // A-72
    test(
      'A-72 un écouteur tardif reçoit la dernière valeur sans relecture',
      () async {
        var opens = 0;
        final src = StreamController<int>.broadcast();
        final shared = SharedStream<int>(() {
          opens++;
          return src.stream;
        });
        final first = shared.stream.listen((_) {});
        src.add(7);
        await Future<void>.delayed(Duration.zero);
        final late = <int>[];
        final second = shared.stream.listen(late.add);
        await Future<void>.delayed(Duration.zero);
        expect(late, [7]);
        expect(opens, 1);
        await first.cancel();
        await second.cancel();
      },
    );

    test(
      'A-72 après une erreur, l’amont est rouvert au prochain écouteur',
      () async {
        var opens = 0;
        final shared = SharedStream<int>(() {
          opens++;
          return opens == 1
              ? Stream<int>.error(StateError('x'))
              : Stream<int>.value(2);
        });
        final errors = <Object>[];
        final s = shared.stream.listen((_) {}, onError: errors.add);
        await Future<void>.delayed(Duration.zero);
        expect(errors, hasLength(1));
        await s.cancel();
        final values = <int>[];
        final s2 = shared.stream.listen(values.add);
        await Future<void>.delayed(Duration.zero);
        expect(values, [2]);
        expect(opens, 2);
        await s2.cancel();
      },
    );
  });

  group('Accueil', () {
    Future<(_Counting, _CountingSocial, FakeOnlineService)> open(
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final accounts = _Counting()..passwords['moi@x.fr'] = 'motdepasse';
      await accounts.signIn(email: 'moi@x.fr', password: 'motdepasse');
      accounts.pseudos[accounts.currentUser!.uid] = 'Moi';
      final social = _CountingSocial(
        me: accounts.currentUser!.uid,
        players: {'alice': 'Alice'},
      );
      final online = FakeOnlineService();
      await tester.pumpWidget(
        FarkleApp(accounts: accounts, social: social, online: online),
      );
      await tester.pumpAndSettle();
      return (accounts, social, online);
    }

    // A-73
    testWidgets(
      'A-73 les flux ne sont pas recréés quand l’accueil se redessine',
      (tester) async {
        final (accounts, social, online) = await open(tester);
        expect(accounts.profileCalls, 1);
        expect(social.friendsCalls, 1);
        expect(social.invitesCalls, 1);
        expect(online.activeGamesListeners, 1);
        // Rebuilds: window resize and a profile change.
        tester.view.physicalSize = const Size(900, 2000);
        await tester.pumpAndSettle();
        await accounts.setPseudo('Moi3');
        await tester.pumpAndSettle();
        expect(accounts.profileCalls, 1);
        expect(social.friendsCalls, 1);
        expect(social.invitesCalls, 1);
        expect(online.activeGamesListeners, 1);
      },
    );
  });
}
