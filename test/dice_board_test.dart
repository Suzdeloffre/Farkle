import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:farkle/widgets/dice_board.dart';

Widget _board({
  Set<int> locked = const {},
  Map<int, int> group = const {},
  List<int> dice = const [1, 2, 3, 4, 5, 6],
}) => MaterialApp(
  home: Scaffold(
    body: DiceBoard(dice: dice, locked: locked, lockedGroup: group),
  ),
);

Color _bg(WidgetTester t, int i) => t
    .widget<Material>(
      find.descendant(
        of: find.byKey(ValueKey('die-$i')),
        matching: find.byType(Material),
      ),
    )
    .color!;

void main() {
  testWidgets('A-101 dés gardés : teinte par rang, même rang = même teinte, '
      'colonne triée', (t) async {
    await t.pumpWidget(_board(locked: {0, 1, 2}, group: {0: 2, 1: 0, 2: 2}));
    expect(_bg(t, 0), isNot(_bg(t, 1)));
    expect(_bg(t, 0), _bg(t, 2));
    final ys = [
      for (final i in [1, 0, 2])
        t.getTopLeft(find.byKey(ValueKey('die-$i'))).dy,
    ];
    expect(ys[0] < ys[1] && ys[1] < ys[2], isTrue);
  });

  testWidgets('A-103 dés plus grands (1280 dp) et sans débordement (360 dp)', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(_board());
    expect(
      t.getSize(find.byKey(const ValueKey('die-0'))).width,
      greaterThanOrEqualTo(76),
    );

    t.view.physicalSize = const Size(360, 800);
    await t.pumpWidget(_board(locked: {5}));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final ys = {
      for (final i in [0, 1, 2, 3, 4])
        t.getTopLeft(find.byKey(ValueKey('die-$i'))).dy,
    };
    expect(ys.length, 2); // 5 dice in play: 3 + 2
    expect(
      t.getTopLeft(find.byKey(const ValueKey('die-0'))).dy,
      t.getTopLeft(find.byKey(const ValueKey('die-2'))).dy,
    );
    expect(
      t.getTopLeft(find.byKey(const ValueKey('die-3'))).dy,
      greaterThan(t.getTopLeft(find.byKey(const ValueKey('die-2'))).dy),
    );
  });
}
