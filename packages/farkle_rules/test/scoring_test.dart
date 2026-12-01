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
    expect(scoringDiceIndices([2, 1, 4, 5, 6, 6]), {1, 3});
    expect(scoringDiceIndices([4, 4, 2, 4, 3, 6]), {0, 1, 3});
  });

  test('describeScore', () {
    expect(describeScore([]), '');
    expect(describeScore([2, 3]), 'Aucun point');
    expect(describeScore([1, 4, 4, 4, 4]),
        '1x As = 100 pts  /  Carré de 4 = 800 pts');
  });

  group('suites', () {
    test('petites et grande suite', () {
      expect(scoreForDice([1, 2, 3, 4, 5]), 500);
      expect(scoreForDice([2, 3, 4, 5, 6]), 750);
      expect(scoreForDice([1, 2, 3, 4, 5, 6]), 1500);
    });

    test('la meilleure façon de compter est retenue', () {
      expect(scoreForDice([1, 2, 3, 4, 5, 5]), 550, reason: 'suite + un 5');
      expect(scoreForDice([5, 2, 3, 4, 5, 6]), 800, reason: 'suite 2-6 + un 5');
    });

    test('un dé de trop qui ne marque pas rend la sélection invalide', () {
      expect(isValidSelection([2, 3, 4, 5, 6]), isTrue);
      expect(isValidSelection([2, 3, 4, 5, 6, 6]), isFalse);
      expect(isValidSelection([2, 3, 4, 5]), isFalse);
    });

    test('mise en évidence et description (mode didactique)', () {
      expect(scoringDiceIndices([6, 2, 3, 4, 5, 6]), {0, 1, 2, 3, 4});
      expect(
        describeScore([1, 2, 3, 4, 5, 5]),
        'Petite suite (1 à 5) = 500 pts  /  1x Cinq = 50 pts',
      );
      expect(
          describeScore([3, 1, 2, 6, 5, 4]), 'Grande suite (1 à 6) = 1500 pts');
    });
  });
}
