import 'dart:convert';
import 'dart:io';

import 'package:farkle_rules/farkle_rules.dart';
import 'package:test/test.dart';

/// Mêmes cas que functions/src/rules.test.ts : garantit que l'appli et le
/// serveur appliquent exactement les mêmes règles.
void main() {
  final vectors = jsonDecode(File('test/vectors.json').readAsStringSync())
      as Map<String, dynamic>;
  List<int> dice(Object? v) => (v as List).cast<int>();

  test('scoreForDice', () {
    for (final c in vectors['score'] as List) {
      expect(scoreForDice(dice(c[0])), c[1], reason: '${c[0]}');
    }
  });
  test('hasScoringDie', () {
    for (final c in vectors['hasScoringDie'] as List) {
      expect(hasScoringDie(dice(c[0])), c[1], reason: '${c[0]}');
    }
  });
  test('isValidSelection', () {
    for (final c in vectors['validSelection'] as List) {
      expect(isValidSelection(dice(c[0])), c[1], reason: '${c[0]}');
    }
  });
}
