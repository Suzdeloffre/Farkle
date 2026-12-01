import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'game_screen.dart';

/// Tableau des scores, affiché après chaque tour ou consulté pendant un tour.
class ScoreTableScreen extends StatelessWidget {
  const ScoreTableScreen({
    super.key,
    required this.match,
    required this.round,
    this.midTurn = false,
  });

  final Match match;
  final int round;

  /// Consulté pendant un tour : on y revient au lieu de passer au suivant.
  final bool midTurn;

  @override
  Widget build(BuildContext context) {
    final ranking = match.ranking;
    final best = ranking.first.total;
    return Scaffold(
      body: SafeArea(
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
                midTurn ? 'Pendant le tour $round' : 'Après le tour $round',
                style: const TextStyle(
                  fontSize: 13,
                  color: MedColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),
              const Card(
                color: MedColors.dark,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(flex: 2, child: _HeaderText('Joueur')),
                      Expanded(
                        child: _HeaderText('Total', align: TextAlign.center),
                      ),
                      Expanded(
                        flex: 2,
                        child: _HeaderText(
                          'Derniers tours',
                          align: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: ListView(
                  children: [
                    for (final p in ranking)
                      _PlayerRow(
                        player: p,
                        leading: p.total == best && best > 0,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: filledStyle(MedColors.dark, fg: MedColors.gold),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(midTurn ? 'Retourner à mon tour' : 'Tour suivant'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.text, {this.align = TextAlign.start});
  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    style: const TextStyle(
      color: MedColors.gold,
      fontWeight: FontWeight.bold,
      fontSize: 13,
    ),
  );
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.player, required this.leading});
  final PlayerScore player;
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Card(
        color: bg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              if (busted)
                                const TextSpan(
                                  text: 'BUST  ',
                                  style: TextStyle(
                                    color: MedColors.red,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              TextSpan(
                                text: player.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: busted
                                      ? MedColors.red
                                      : MedColors.dark,
                                ),
                              ),
                            ],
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
