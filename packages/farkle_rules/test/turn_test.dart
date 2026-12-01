import 'package:farkle_rules/farkle_rules.dart';
import 'package:test/test.dart';

/// Lanceur de dés qui renvoie une suite de valeurs fixée à l'avance.
DieRoller scripted(List<int> values) {
  final it = values.iterator;
  return () {
    if (!it.moveNext()) throw StateError('plus de valeurs prévues');
    return it.current;
  };
}

Matcher violates(RuleViolation v) => throwsA(
      isA<FarkleRuleException>().having((e) => e.violation, 'violation', v),
    );

void main() {
  test('un tour complet : lancer, garder, relancer, banquer', () {
    var t = TurnState.start().roll(scripted([1, 2, 3, 4, 6, 6]));
    expect(t.phase, TurnPhase.choosing);

    t = t.keepAndReroll({0}, scripted([5, 2, 3, 4, 6]));
    expect(t.turnScore, 100);
    expect(t.locked, {0});
    expect(t.dice, [1, 5, 2, 3, 4, 6]);

    t = t.bank({1});
    expect(t.phase, TurnPhase.banked);
    expect(t.turnScore, 150);
  });

  test('bust : les points du tour sont perdus', () {
    var t = TurnState.start().roll(scripted([1, 2, 3, 4, 6, 6]));
    t = t.keepAndReroll({0}, scripted([2, 3, 4, 6, 2]));
    expect(t.phase, TurnPhase.busted);
    expect(t.turnScore, 0);
    expect(() => t.bank(), violates(RuleViolation.wrongPhase));
  });

  test('dés brûlants : les 6 dés de côté, on relance les 6', () {
    var t = TurnState.start().roll(scripted([1, 1, 1, 5, 5, 5]));
    t = t.keepAndReroll({0, 1, 2, 3, 4, 5}, scripted([1, 2, 3, 4, 6, 6]));
    expect(t.turnScore, 1500);
    expect(t.locked, isEmpty);
    expect(t.phase, TurnPhase.choosing);
    expect(t.canRerollAll, isFalse, reason: "ce n'est plus le premier lancer");
  });

  test('dés brûlants suivis d\'un bust', () {
    var t = TurnState.start().roll(scripted([1, 1, 1, 5, 5, 5]));
    t = t.keepAndReroll({0, 1, 2, 3, 4, 5}, scripted([2, 2, 3, 3, 4, 6]));
    expect(t.phase, TurnPhase.busted);
    expect(t.turnScore, 0);
  });

  test('premier lancer sans point : relance gratuite des 6 dés', () {
    var t = TurnState.start().roll(scripted([2, 2, 3, 3, 4, 6]));
    expect(t.phase, TurnPhase.choosing);
    expect(t.canRerollAll, isTrue);
    t = t.rerollAll(scripted([1, 2, 3, 4, 6, 6]));
    expect(t.canRerollAll, isFalse);
  });

  group('actions interdites', () {
    late TurnState t;
    setUp(() => t = TurnState.start().roll(scripted([1, 2, 3, 4, 6, 6])));

    test('dé qui ne marque pas', () {
      expect(() => t.keepAndReroll({0, 1}, scripted([])),
          violates(RuleViolation.invalidSelection));
      expect(() => t.bank({1}), violates(RuleViolation.invalidSelection));
    });

    test('sélection vide pour relancer', () {
      expect(() => t.keepAndReroll({}, scripted([])),
          violates(RuleViolation.invalidSelection));
    });

    test('rien à mettre en banque', () {
      expect(() => t.bank(), violates(RuleViolation.nothingToBank));
    });

    test('dé inexistant ou déjà mis de côté', () {
      expect(() => t.bank({6}), violates(RuleViolation.invalidDie));
      final after = t.keepAndReroll({0}, scripted([5, 2, 3, 4, 6]));
      expect(() => after.bank({0}), violates(RuleViolation.invalidDie));
    });

    test('relancer avant le premier lancer, ou deux fois le premier', () {
      expect(
          () => TurnState.start().bank(), violates(RuleViolation.wrongPhase));
      expect(() => t.roll(scripted([])), violates(RuleViolation.wrongPhase));
      expect(
          () => t.rerollAll(scripted([])), violates(RuleViolation.wrongPhase));
    });
  });

  test('les états sont immuables', () {
    final t = TurnState.start().roll(scripted([1, 2, 3, 4, 6, 6]));
    expect(() => t.dice[0] = 5, throwsUnsupportedError);
    expect(() => t.locked.add(1), throwsUnsupportedError);
  });
}
