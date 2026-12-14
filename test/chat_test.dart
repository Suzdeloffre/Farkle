import 'package:farkle/app.dart';
import 'package:farkle/chat/chat_crypto.dart';
import 'package:farkle/chat/chat_panel.dart';
import 'package:farkle/chat/chat_service.dart';
import 'package:farkle/online/online_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';
import 'fakes/fake_chat_service.dart';

late String me;

Future<FakeChatService> openGame(
  WidgetTester tester, {
  FakeChatService? chat,
  OnlineGameBuilder? build,
  FakeOnlineService? online,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService()..passwords['moi@x.fr'] = 'motdepasse';
  await accounts.signIn(email: 'moi@x.fr', password: 'motdepasse');
  me = accounts.currentUser!.uid;
  accounts.pseudos[me] = 'Moi';
  online ??= FakeOnlineService();
  online.put((build ?? (m) => sampleGame(me: m))(me));
  final service = chat ?? FakeChatService();
  await tester.pumpWidget(
    FarkleApp(
      accounts: accounts,
      social: FakeSocialService(me: me),
      online: online,
      chat: service,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Contre Bob'));
  await tester.pumpAndSettle();
  return service;
}

typedef OnlineGameBuilder = OnlineGame Function(String me);

void main() {
  group('chiffrement', () {
    Future<(ChatKeyPair, ChatKeyPair)> pairs() async =>
        (await ChatCrypto.newKeyPair(), await ChatCrypto.newKeyPair());

    test(
      'A-60 aller-retour : chaque appareil destinataire lit le message',
      () async {
        final (a, b) = await pairs();
        final sealed = await ChatCrypto.seal(
          text: 'Salut 🎲 !',
          gameId: 'g1',
          from: 'alice',
          recipients: {'devA': a.publicKey, 'devB': b.publicKey},
        );
        expect(sealed.ct, isNot(contains('Salut')));
        for (final (dev, kp) in [('devA', a), ('devB', b)]) {
          expect(
            await ChatCrypto.open(
              message: sealed,
              gameId: 'g1',
              from: 'alice',
              deviceId: dev,
              keyPair: kp,
            ),
            'Salut 🎲 !',
          );
        }
      },
    );

    test('A-61 appareil sans enveloppe : illisible', () async {
      final (a, b) = await pairs();
      final sealed = await ChatCrypto.seal(
        text: 'secret',
        gameId: 'g1',
        from: 'alice',
        recipients: {'devA': a.publicKey},
      );
      expect(
        () => ChatCrypto.open(
          message: sealed,
          gameId: 'g1',
          from: 'alice',
          deviceId: 'devB',
          keyPair: b,
        ),
        throwsA(isA<ChatCryptoException>()),
      );
      // Même avec l'identifiant d'un autre appareil, la mauvaise clé échoue.
      expect(
        () => ChatCrypto.open(
          message: sealed,
          gameId: 'g1',
          from: 'alice',
          deviceId: 'devA',
          keyPair: b,
        ),
        throwsA(isA<ChatCryptoException>()),
      );
    });

    test('A-62 message altéré, rejoué ailleurs ou usurpé : refusé', () async {
      final (a, _) = await pairs();
      final sealed = await ChatCrypto.seal(
        text: 'bonjour',
        gameId: 'g1',
        from: 'alice',
        recipients: {'devA': a.publicKey},
      );
      Future<String> open(
        SealedMessage m, {
        String g = 'g1',
        String f = 'alice',
      }) => ChatCrypto.open(
        message: m,
        gameId: g,
        from: f,
        deviceId: 'devA',
        keyPair: a,
      );
      // Un octet du texte chiffré modifié.
      final bytes = sealed.ct.split('');
      bytes[2] = bytes[2] == 'A' ? 'B' : 'A';
      final tampered = SealedMessage(
        nonce: sealed.nonce,
        ct: bytes.join(),
        eph: sealed.eph,
        keys: sealed.keys,
      );
      await expectLater(open(tampered), throwsA(isA<ChatCryptoException>()));
      await expectLater(
        open(sealed, g: 'g2'),
        throwsA(isA<ChatCryptoException>()),
      );
      await expectLater(
        open(sealed, f: 'mallory'),
        throwsA(isA<ChatCryptoException>()),
      );
      expect(await open(sealed), 'bonjour');
    });
  });

  group('écran de partie', () {
    testWidgets('A-63 bouton chat ; message reçu : pop-up puis pastille', (
      tester,
    ) async {
      final chat = await openGame(tester);
      expect(find.byKey(const ValueKey('chat-button')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-badge')), findsNothing);

      chat.receive('g1', from: 'bob', text: 'Bien joué');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('chat-toast')), findsOneWidget);
      expect(find.text('Bien joué'), findsOneWidget);
      expect(find.text('Bob'), findsWidgets);
      expect(find.byKey(const ValueKey('chat-badge')), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('A-64 le pop-up disparaît seul après environ 4 s', (
      tester,
    ) async {
      final chat = await openGame(tester);
      chat.receive('g1', from: 'bob', text: 'Coucou');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('chat-toast')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const ValueKey('chat-toast')), findsNothing);
      // La pastille reste tant que le message n'est pas lu.
      expect(find.byKey(const ValueKey('chat-badge')), findsOneWidget);
    });

    testWidgets('A-65 ouvrir le panneau marque les messages comme vus', (
      tester,
    ) async {
      final chat = await openGame(tester);
      chat.receive('g1', from: 'bob', text: 'Un');
      chat.receive('g1', from: 'bob', text: 'Deux');
      await tester.pump();
      await tester.pump(const Duration(seconds: 5)); // pop-up gone
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      expect(find.text('Un'), findsOneWidget);
      expect(find.text('Deux'), findsOneWidget);
      expect(chat.markedSeen.length, 2);
      expect(chat.of('g1').every((m) => m.seenBy.contains(me)), isTrue);
      expect(find.byKey(const ValueKey('chat-toast')), findsNothing);
      // Un nouveau message pendant que le panneau est ouvert est vu aussi.
      chat.receive('g1', from: 'bob', text: 'Trois');
      await tester.pumpAndSettle();
      expect(chat.markedSeen.length, 3);
    });

    testWidgets('A-66 envoi, ✓ puis ✓✓ quand l’autre joueur a vu', (
      tester,
    ) async {
      final chat = await openGame(tester);
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        'Hello 😀',
      );
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
      expect(find.text('Hello 😀'), findsOneWidget);
      final msg = chat.of('g1').single;
      expect(msg.from, me);
      expect(find.text('✓'), findsOneWidget);
      expect(find.text('✓✓'), findsNothing);
      chat.see('g1', msg.id, 'bob');
      await tester.pumpAndSettle();
      expect(find.text('✓✓'), findsOneWidget);
    });

    testWidgets('A-106 fin de partie : le chat dit si l’autre est parti', (
      tester,
    ) async {
      final online = FakeOnlineService();
      await openGame(tester, online: online);
      online.put(sampleGame(me: me, status: OnlineStatus.finished, winner: me));
      online.setPresence('game:g1', {me});
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bob a quitté la partie'), findsOneWidget);
      online.setPresence('game:g1', {me, 'bob'});
      await tester.pumpAndSettle();
      expect(find.text('Bob est encore sur la partie.'), findsOneWidget);
      expect(find.textContaining('a quitté'), findsNothing);
    });

    testWidgets('A-106 partie en cours : aucune mention de départ', (
      tester,
    ) async {
      final online = FakeOnlineService();
      await openGame(tester, online: online);
      online.setPresence('game:g1', {me});
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-notice')), findsNothing);
    });

    testWidgets('A-107 après l’envoi, le curseur reste dans le champ', (
      tester,
    ) async {
      final chat = await openGame(tester);
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('chat-input'));
      bool focused() => tester.widget<TextField>(input).focusNode!.hasFocus;
      await tester.enterText(input, 'Un');
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
      expect(focused(), isTrue);
      // Touche « envoyer » du clavier : le champ garde aussi le focus.
      await tester.enterText(input, 'Deux');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(focused(), isTrue);
      expect(chat.of('g1').length, 2);
    });

    testWidgets('A-67 message illisible sur cet appareil', (tester) async {
      final chat = await openGame(tester);
      chat.receive('g1', from: 'bob', text: null);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5)); // pop-up gone
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      expect(find.text(chatUnreadableText), findsOneWidget);
    });

    testWidgets('A-68 saisie limitée à 300 caractères', (tester) async {
      await openGame(tester);
      await tester.tap(find.byKey(const ValueKey('chat-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        'x' * 400,
      );
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('chat-input')),
      );
      expect(field.controller!.text.length, chatMaxLength);
    });

    testWidgets('A-69 sans service de chat, pas de bouton ; appareil publié', (
      tester,
    ) async {
      final chat = await openGame(tester);
      expect(chat.registered, isNotEmpty);
      // Message de moi : ni pop-up ni pastille.
      chat.receive('g1', from: me, text: 'moi');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('chat-toast')), findsNothing);
      expect(find.byKey(const ValueKey('chat-badge')), findsNothing);
    });
  });
}
