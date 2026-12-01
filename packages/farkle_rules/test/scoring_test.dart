import 'package:farkle_rules/farkle_rules.dart';
import 'package:test/test.dart';

void main() {
  group('scoreForDice', () {
    test('dés seuls', () {
      expect(scoreForDice([]), 0);
      expect(scoreForDice([1]), 100);
      expect(scoreForDice([5]), 50);
      expect(scoreForDice([1, 1, 5]), 250);
      expect(scoreForDice([2, 3, 4, 6]), 0);
    });

    test('brelans', () {
      expect(scoreForDice([1, 1, 1]), 1000);
      for (var f = 2; f <= 6; f++) {
        expect(scoreForDice([f, f, f]), f * 100);
      }
    });

    test('chaque dé au-delà de 3 double', () {
      expect(scoreForDice([4, 4, 4, 4]), 800);
      expect(scoreForDice([4, 4, 4, 4, 4]), 1600);
      expect(scoreForDice([1, 1, 1, 1, 1, 1]), 8000);
    });

    test('combinaisons mélangées', () {
      expect(scoreForDice([2, 2, 2, 1, 5, 3]), 350);
    });

    test('rejette une face invalide', () {
      expect(() => scoreForDice([7]), throwsArgumentError);
      expect(() => scoreForDice([0]), throwsArgumentError);
    });
  });

  group('hasScoringDie', () {
    test('détecte un bust', () {
      expect(hasScoringDie([2, 3, 4, 6, 2, 3]), isFalse);
      expect(hasScoringDie([2, 3, 4, 6, 2, 2]), isTrue);
      expect(hasScoringDie([2, 5]), isTrue);
      expect(hasScoringDie([]), isFalse);
    });
  });

  group('isValidSelection', () {
    test('accepte les sélections où chaque dé compte', () {
      expect(isValidSelection([1]), isTrue);
      expect(isValidSelection([5, 5]), isTrue);
      expect(isValidSelection([3, 3, 3]), isTrue);
      expect(isValidSelection([3, 3, 3, 3, 1]), isTrue);
    });

    test('refuse les dés morts et les sélections vides', () {
      expect(isValidSelection([]), isFalse);
      expect(isValidSelection([2]), isFalse);
      expect(isValidSelection([1, 2]), isFalse);
      expect(isValidSelection([3, 3]), isFalse);
      expect(isValidSelection([3, 3, 1]), isFalse);
    });
  });

  test('scoringDiceIndices met en évidence 1, 5 et brelans', () {
    expect(scoringDiceIndices([2, 1, 4, 5, 6, 3]), {1, 3});
    expect(scoringDiceIndices([4, 4, 2, 4, 3, 6]), {0, 1, 3});
  });

  test('describeScore', () {
    expect(describeScore([]), '');
    expect(describeScore([2, 3]), 'Aucun point');
    expect(describeScore([1, 4, 4, 4, 4]),
        '1x As = 100 pts  /  Carré de 4 = 800 pts');
  });
}
