import 'package:farkle/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("l'accueil affiche le titre et l'objectif", (tester) async {
    await tester.pumpWidget(const FarkleApp());
    expect(find.text('Farkle'), findsOneWidget);
    expect(find.text('Premier à 4000 points'), findsOneWidget);
  });
}
