import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../online/turn_log.dart';
import '../theme/app_theme.dart';
import '../widgets/die_face.dart';
import 'game_screen.dart' show ModeBadge;

/// One player's line on the score board.
class ScoreBoardRow {
  const ScoreBoardRow({
    required this.name,
    required this.total,
    required this.didactic,
    this.isBot = false,
    this.removed = false,
    this.history = const [],
  });

  final String name;
  final int total;
  final bool didactic;
  final bool isBot;
  final bool removed;

  /// Points of each finished turn (0 = bust).
  final List<int> history;

  bool get bustedLastTurn => history.isNotEmpty && history.last == 0;
}

/// Most recent turns shown in detail.
const scoreBoardRecentTurns = 12;

/// Score board, opened from the game header (local and online): totals, then
/// the detail of the last turns (each throw, the dice kept and their points).
class ScoreTableScreen extends StatelessWidget {
  const ScoreTableScreen({
    super.key,
    required this.players,
    required this.round,
    this.log = const [],
    this.nameOf,
  });

  /// Builds the rows of a local match.
  static List<ScoreBoardRow> rowsOf(Match match) => [
    for (final p in match.players)
      ScoreBoardRow(
        name: p.name,
        total: p.total,
        didactic: p.didactic,
        isBot: p.isBot,
        history: p.history,
      ),
  ];

  final List<ScoreBoardRow> players;
  final int round;
  final List<TurnLogEntry> log;

  /// Name shown for [TurnLogEntry.by] (default: the value itself).
  final String Function(String by)? nameOf;

  @override
  Widget build(BuildContext context) {
    final ranking = [...players]..sort((a, b) => b.total.compareTo(a.total));
    final best = ranking.isEmpty ? 0 : ranking.first.total;
    final recent = log.reversed.take(scoreBoardRecentTurns).toList();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Tableau des scores',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: MedColors.dark,
                    ),
                  ),
                  Text(
                    'Pendant le tour $round',
                    style: const TextStyle(
                      fontSize: 13,
                      color: MedColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final p in ranking)
                          _PlayerRow(
                            player: p,
                            leading: p.total == best && best > 0,
                          ),
                        const SizedBox(height: 14),
                        const Text(
                          'Derniers tours',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: MedColors.dark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (recent.isEmpty)
                          const Text(
                            'Aucun tour terminé pour le moment.',
                            style: TextStyle(
                              fontSize: 13,
                              color: MedColors.textMuted,
                            ),
                          ),
                        for (final (i, e) in recent.indexed)
                          _TurnCard(
                            key: ValueKey('turn-log-$i'),
                            entry: e,
                            name: nameOf?.call(e.by) ?? e.by,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: filledStyle(MedColors.dark, fg: MedColors.gold),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Retour à la partie'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Detail of one finished turn.
class _TurnCard extends StatelessWidget {
  const _TurnCard({super.key, required this.entry, required this.name});

  final TurnLogEntry entry;
  final String name;

  @override
  Widget build(BuildContext context) {
    final (result, color) = switch (entry.outcome) {
      TurnOutcome.banked => ('+${entry.points} pts', MedColors.green),
      TurnOutcome.bust => ('Bust', MedColors.red),
      TurnOutcome.timeout => ('Délai dépassé', MedColors.red),
    };
    final steps = entry.steps;
    return Card(
      color: entry.outcome == TurnOutcome.banked
          ? MedColors.card
          : MedColors.bustBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tour ${entry.round} · $name',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: MedColors.dark,
                    ),
                  ),
                ),
                Text(
                  result,
                  style: TextStyle(fontWeight: FontWeight.bold, color: color),
                ),
              ],
            ),
            for (final (i, s) in steps.indexed)
              _StepRow(
                step: s,
                last: i == steps.length - 1,
                outcome: entry.outcome,
              ),
          ],
        ),
      ),
    );
  }
}

/// One throw: dice kept are highlighted, with what they scored.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.last,
    required this.outcome,
  });

  final TurnStep step;
  final bool last;
  final TurnOutcome outcome;

  @override
  Widget build(BuildContext context) {
    // Mark the dice kept: one die per kept value.
    final left = [...step.kept];
    final kept = [for (final v in step.dice) left.remove(v)];
    final String note;
    final Color noteColor;
    if (step.kept.isNotEmpty) {
      note = '+${scoreForDice(step.kept)}';
      noteColor = MedColors.green;
    } else if (last && outcome == TurnOutcome.bust) {
      note = 'aucun point';
      noteColor = MedColors.red;
    } else if (!last) {
      note = 'relance gratuite';
      noteColor = MedColors.textMuted;
    } else {
      note = '';
      noteColor = MedColors.textMuted;
    }
    final bust = last && outcome == TurnOutcome.bust;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 3,
              runSpacing: 3,
              children: [
                for (final (i, v) in step.dice.indexed)
                  DieFace(
                    value: v,
                    size: 26,
                    look: bust
                        ? DieLook.bust
                        : kept[i]
                        ? DieLook.locked
                        : DieLook.rolled,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            note,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: noteColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.player, required this.leading});
  final ScoreBoardRow player;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    final busted = player.bustedLastTurn;
    final bg = player.total >= targetScore
        ? MedColors.winnerBg
        : busted
        ? MedColors.bustBg
        : leading
        ? MedColors.leaderBg
        : MedColors.card;
    final recent = player.history.length > 4
        ? player.history.sublist(player.history.length - 4)
        : player.history;

    return Opacity(
      opacity: player.removed ? 0.5 : 1,
      child: Card(
        color: bg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.removed
                              ? '${player.name} (retiré)'
                              : player.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: busted ? MedColors.red : MedColors.dark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 6,
                          children: [
                            ModeBadge(didactic: player.didactic, onDark: false),
                            if (!busted && leading)
                              const Text(
                                'En tête',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: MedColors.gold,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${player.total}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: MedColors.dark,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      recent.map((p) => p == 0 ? 'BUST' : '+$p').join(' › '),
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 10,
                        color: MedColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (player.total / targetScore).clamp(0.0, 1.0),
                color: player.total >= targetScore
                    ? MedColors.green
                    : MedColors.gold,
                backgroundColor: MedColors.parchmentText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
