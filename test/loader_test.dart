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

void main() {
  // A-74
  testWidgets('A-74 le message est exact', (tester) async {
    await tester.pumpWidget(_host(const TavernLoader()));
    expect(
      find.text(
        'Vous entrez dans une taverne, mais un gros barbu vous empêche '
        "d'accéder aux tables de jeu, patientez…",
      ),
      findsOneWidget,
    );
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
    expect(find.text(tavernMessage), findsOneWidget);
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
