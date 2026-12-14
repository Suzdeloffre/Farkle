/// Detail of finished turns, shown by the score board (local and online).
/// Same shape as the server's `log` field (`functions/src/game.ts`).
library;

/// One throw: the dice rolled and the values set aside from it.
class TurnStep {
  const TurnStep({required this.dice, this.kept = const []});

  /// Values of the dice rolled by this throw (dice set aside before excluded).
  final List<int> dice;

  /// Values set aside from this throw (empty: bust, free reroll or timeout).
  final List<int> kept;

  TurnStep withKept(List<int> values) => TurnStep(dice: dice, kept: values);

  static TurnStep fromMap(Map<dynamic, dynamic> m) =>
      TurnStep(dice: _ints(m['dice']), kept: _ints(m['kept']));
}

enum TurnOutcome { banked, bust, timeout }

class TurnLogEntry {
  const TurnLogEntry({
    required this.by,
    required this.round,
    required this.points,
    required this.outcome,
    required this.steps,
  });

  /// Player id (online) or name (local).
  final String by;
  final int round;
  final int points;
  final TurnOutcome outcome;
  final List<TurnStep> steps;

  /// Reads a server entry; null when it is not readable.
  static TurnLogEntry? tryParse(Object? raw) {
    try {
      final m = raw! as Map;
      return TurnLogEntry(
        by: m['by'] as String,
        round: (m['round'] as num).toInt(),
        points: (m['points'] as num?)?.toInt() ?? 0,
        outcome: switch (m['outcome']) {
          'bust' => TurnOutcome.bust,
          'timeout' => TurnOutcome.timeout,
          _ => TurnOutcome.banked,
        },
        steps: [
          for (final s in (m['steps'] as List? ?? const []))
            TurnStep.fromMap(s as Map),
        ],
      );
    } on Object {
      return null;
    }
  }
}

List<int> _ints(Object? l) =>
    l == null ? const [] : [for (final x in l as List) (x as num).toInt()];
