import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'game_screen.dart';
import 'setup_screen.dart';

/// Classement final, ou état de la partie si elle a été arrêtée en cours.
class FinalResultsScreen extends StatelessWidget {
  const FinalResultsScreen({super.key, required this.match, this.rollDie});

  final Match match;
  final DieRoller? rollDie;

  @override
  Widget build(BuildContext context) {
    final ranking = match.ranking;
    final winner = match.winner;
    final leader = winner ?? ranking.first;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text(
                winner != null ? 'Partie terminée' : 'Partie arrêtée',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: MedColors.dark,
                ),
              ),
              const SizedBox(height: 16),
              Card(
                color: MedColors.dark,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        winner != null ? 'Vainqueur' : 'En tête',
                        style: const TextStyle(
                          fontSize: 13,
                          color: MedColors.textMuted,
                        ),
                      ),
                      Text(
                        leader.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: MedColors.gold,
                        ),
                      ),
                      Text(
                        '${leader.total} points',
                        style: const TextStyle(
                          fontSize: 18,
                          color: MedColors.parchmentText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Classement',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: MedColors.dark,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    for (var rank = 0; rank < ranking.length; rank++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Card(
                          color: rank == 0 && winner != null
                              ? MedColors.winnerBg
                              : MedColors.card,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '${rank + 1}.',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: MedColors.textMuted,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    ranking[rank].name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: MedColors.dark,
                                    ),
                                  ),
                                ),
                                ModeBadge(
                                  didactic: ranking[rank].didactic,
                                  onDark: false,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${ranking[rank].total} pts',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: MedColors.dark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: filledStyle(MedColors.dark, fg: MedColors.gold),
                onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute<void>(
                    builder: (_) => SetupScreen(rollDie: rollDie),
                  ),
                  (route) => route.isFirst,
                ),
                child: const Text('Nouvelle partie'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                child: const Text(
                  "Retour à l'accueil",
                  style: TextStyle(color: MedColors.mid),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
