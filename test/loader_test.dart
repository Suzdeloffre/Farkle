import 'package:farkle/online/online_scope.dart';
import 'package:farkle/online/online_service.dart';
import 'package:farkle/screens/online/table_screen.dart';
import 'package:farkle/theme/app_theme.dart';
import 'package:farkle/widgets/tavern_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_online_service.dart';

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  theme: buildAppTheme(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: child),
  ),
);

String _shown(WidgetTester tester) {
  final texts = tester.widgetList<Text>(
    find.descendant(of: find.byType(TavernLoader), matching: find.byType(Text)),
  );
  return texts.single.data!;
}

void main() {
  // A-74
  testWidgets('A-74 le message est exact', (tester) async {
    await tester.pumpWidget(_host(const TavernLoader()));
    expect(tavernMessages, contains(tavernMessage));
    expect(tavernMessages.length, greaterThanOrEqualTo(10));
    expect(_shown(tester), isIn(tavernMessages));
    expect(find.byKey(const ValueKey('tavern-die')), findsOneWidget);
  });

  // A-75
  testWidgets('A-75 le dé tourne, et change de face', (tester) async {
    await tester.pumpWidget(_host(const TavernLoader()));
    final before = tester.getTopLeft(find.byKey(const ValueKey('tavern-die')));
    await tester.pump(const Duration(milliseconds: 190));
    final after = tester.getTopLeft(find.byKey(const ValueKey('tavern-die')));
    expect(after, isNot(before));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  // A-76
  testWidgets('A-76 « réduire les animations » : dé immobile', (tester) async {
    await tester.pumpWidget(_host(const TavernLoader(), reduce: true));
    final before = tester.getTopLeft(find.byKey(const ValueKey('tavern-die')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getTopLeft(find.byKey(const ValueKey('tavern-die'))), before);
    expect(tester.hasRunningAnimations, isFalse);
    expect(_shown(tester), isIn(tavernMessages));
  });

  // A-109
  testWidgets('A-109 les messages changent, sauf message explicite', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TavernLoader()));
    final first = _shown(tester);
    expect(tavernMessages, contains(first));
    await tester.pump(const Duration(milliseconds: 3600));
    await tester.pump(const Duration(milliseconds: 400));
    final second = _shown(tester);
    expect(tavernMessages, contains(second));
    expect(second, isNot(first));
    await tester.pumpWidget(const SizedBox());

    await tester.pumpWidget(_host(const TavernLoader(message: 'Fixe')));
    await tester.pump(const Duration(milliseconds: 7200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_shown(tester), 'Fixe');
    await tester.pumpWidget(const SizedBox());
  });

  // A-77
  testWidgets('A-77 le salon affiche le loader puis le remplace', (
    tester,
  ) async {
    final online = FakeOnlineService();
    await tester.pumpWidget(
      OnlineScope(
        service: online,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const TableScreen(tableId: 't1', me: 'moi'),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(TavernLoader), findsOneWidget);
    online.putTable(
      OnlineTable(
        id: 't1',
        host: 'moi',
        status: TableStatus.lobby,
        members: const ['moi'],
        pseudos: const {'moi': 'Moi'},
        seats: const {'moi': Seat(status: SeatStatus.joined)},
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(TavernLoader), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
