import 'package:farkle/app.dart';
import 'package:farkle/social/social_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

/// Ouvre l'appli avec un joueur connecté qui a déjà un pseudo.
Future<FakeSocialService> openSignedIn(
  WidgetTester tester, {
  FakeOnlineService? online,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService()..passwords['moi@x.fr'] = 'motdepasse';
  await accounts.signIn(email: 'moi@x.fr', password: 'motdepasse');
  accounts.pseudos[accounts.currentUser!.uid] = 'Moi';
  final social = FakeSocialService(
    me: accounts.currentUser!.uid,
    players: {'alice': 'Alice', 'bob': 'Bob'},
  );
  await tester.pumpWidget(
    FarkleApp(
      accounts: accounts,
      social: social,
      online: online ?? FakeOnlineService(),
    ),
  );
  await tester.pumpAndSettle();
  return social;
}

void main() {
  test('pairId ne dépend pas de l’ordre', () {
    expect(pairId('b', 'a'), 'a_b');
    expect(pairId('a', 'b'), 'a_b');
  });

  testWidgets('demande d’ami : pseudo inconnu, envoi, réception, acceptation', (
    tester,
  ) async {
    final social = await openSignedIn(tester);
    social.receiveFriendRequest('bob');
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget, reason: 'badge sur « Amis »');

    await tester.tap(find.text('Amis'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('friend-pseudo')), 'Zed');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun joueur ne porte ce pseudo.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('friend-pseudo')),
      'alice',
    );
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Demandes envoyées'), findsOneWidget);

    expect(find.text('veut devenir votre ami'), findsOneWidget);
    await tester.tap(find.byTooltip('Accepter'));
    await tester.pumpAndSettle();
    expect(find.text('Défier'), findsOneWidget);
  });

  testWidgets('défier un ami en choisissant son mode', (tester) async {
    final social = await openSignedIn(tester);
    social.links[pairId(social.me, 'bob')] = (requester: 'bob', accepted: true);
    await tester.tap(find.text('Amis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Défier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mode strict'));
    await tester.pumpAndSettle();
    final sent = social.invites.values.single;
    expect(sent.toUid, 'bob');
    expect(sent.fromDidactic, isFalse);
  });

  testWidgets('invitation reçue : mode de l’adversaire affiché, acceptation', (
    tester,
  ) async {
    final online = FakeOnlineService();
    final social = await openSignedIn(tester, online: online);
    social.receiveInvite('alice', didactic: true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invitations'));
    await tester.pumpAndSettle();
    expect(find.text('Alice vous défie'), findsOneWidget);
    expect(
      find.textContaining('Alice joue avec l’aide didactique'),
      findsOneWidget,
    );

    await tester.tap(find.text('Accepter'));
    await tester.pumpAndSettle();
    expect(
      find.text('Alice joue avec l’aide didactique.'),
      findsOneWidget,
      reason: 'rappelé au moment de choisir son mode',
    );
    // Le serveur créera la partie avec le même identifiant que l'invitation.
    final inviteId = social.invites.keys.single;
    online.put(sampleGame(me: social.me, id: inviteId));
    await tester.tap(find.text('Mode strict'));
    await tester.pumpAndSettle();
    final invite = social.invites.values.single;
    expect(invite.status, InviteStatus.accepted);
    expect(invite.toDidactic, isFalse);
    // La partie s'ouvre.
    expect(find.text('À vous de jouer'), findsOneWidget);
  });
}
