import 'package:farkle/app.dart';
import 'package:farkle/whats_new/whats_new.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_account_service.dart';
import 'fake_online_service.dart';
import 'fake_social_service.dart';

Future<void> openApp(
  WidgetTester tester, {
  required WhatsNewStore store,
  bool signedIn = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final accounts = FakeAccountService();
  accounts.passwords['a@example.com'] = 'secret1';
  if (signedIn) {
    await accounts.signIn(email: 'a@example.com', password: 'secret1');
  }
  await tester.pumpWidget(
    FarkleApp(
      accounts: accounts,
      social: FakeSocialService(),
      online: FakeOnlineService(),
      whatsNew: store,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test(
    'A-86 règle d’affichage : une fois par version, pas aux nouveaux joueurs',
    () {
      expect(shouldShowWhatsNew(lastSeen: null, signedIn: true), isTrue);
      expect(shouldShowWhatsNew(lastSeen: null, signedIn: false), isFalse);
      expect(shouldShowWhatsNew(lastSeen: '1.00', signedIn: false), isTrue);
      expect(
        shouldShowWhatsNew(lastSeen: appDisplayVersion, signedIn: true),
        isFalse,
      );
    },
  );

  testWidgets(
    'A-87 un joueur existant voit les nouveautés, puis « ✓ Fermer »',
    (tester) async {
      final store = MemoryWhatsNewStore();
      await openApp(tester, store: store);
      expect(
        find.text('Nouveautés de la version $appDisplayVersion'),
        findsOneWidget,
      );
      expect(find.text(releaseNotes.first), findsOneWidget);
      await tester.tap(find.byKey(const Key('whats-new-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('whats-new')), findsNothing);
      expect(store.value, appDisplayVersion);
    },
  );

  testWidgets('A-88 déjà fermée pour cette version : elle ne revient pas', (
    tester,
  ) async {
    await openApp(tester, store: MemoryWhatsNewStore(appDisplayVersion));
    expect(find.byKey(const Key('whats-new')), findsNothing);
  });

  testWidgets(
    'A-89 nouveau joueur (non connecté) : pas de fenêtre, version mémorisée',
    (tester) async {
      final store = MemoryWhatsNewStore();
      await openApp(tester, store: store, signedIn: false);
      expect(find.byKey(const Key('whats-new')), findsNothing);
      expect(store.value, appDisplayVersion);
    },
  );
}
