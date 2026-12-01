import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Règles complètes, consultables avant et pendant la partie.
class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const RulesScreen()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text(
          'Règles du Farkle',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _RulesSection(
              title: 'Objectif',
              body:
                  'Soyez le premier joueur à atteindre $targetScore points. '
                  'À votre tour, lancez 6 dés, choisissez les dés qui rapportent '
                  'des points, puis décidez de relancer ou de mettre vos points '
                  'en banque.',
            ),
            const _RulesSection(
              title: "Déroulement d'un tour",
              body:
                  '1. Touchez « Lancer les dés » pour commencer votre tour.\n'
                  '2. Sélectionnez au moins un dé qui rapporte des points. '
                  'Chaque dé sélectionné doit rapporter des points.\n'
                  '3. Choisissez ensuite :\n'
                  '   • Banquer : encaisser vos points et passer la main.\n'
                  '   • Garder et relancer : relancer les dés non sélectionnés.\n\n'
                  'Les combinaisons comptent pour le lancer en cours uniquement, '
                  "pas pour l'ensemble du tour.",
            ),
            const _RulesSection(
              title: 'Barème',
              monospace: true,
              body:
                  'As (1) seul      →    100 pts\n'
                  'Cinq (5) seul    →     50 pts\n\n'
                  'Suites :\n'
                  '  1-2-3-4-5      →    500 pts\n'
                  '  2-3-4-5-6      →    750 pts\n'
                  '  1-2-3-4-5-6    →  1 500 pts\n\n'
                  'Brelans (3 dés identiques) :\n'
                  '  Brelan de 1    →  1 000 pts\n'
                  '  Brelan de 2    →    200 pts\n'
                  '  Brelan de 3    →    300 pts\n'
                  '  Brelan de 4    →    400 pts\n'
                  '  Brelan de 5    →    500 pts\n'
                  '  Brelan de 6    →    600 pts\n\n'
                  'Chaque dé supplémentaire double la valeur :\n'
                  '  Carré de 4     =    800 pts\n'
                  '  Quinte de 4    =  1 600 pts, etc.\n\n'
                  'Un lancer se compte toujours de la façon qui rapporte le plus : '
                  '1-2-3-4-5-5 vaut 550 pts (suite + un 5).',
            ),
            const _RulesSection(
              title: 'Bust (échec)',
              body:
                  "Si, après un lancer, aucun dé ne marque, c'est un bust.\n"
                  'Vous perdez TOUS les points accumulés ce tour et passez la main.\n\n'
                  'Exemple : vous relancez 3 dés et obtenez 2, 3, 4 → bust !\n\n'
                  "Exception : si le tout premier lancer du tour ne marque rien, "
                  'vous relancez les 6 dés sans pénalité.',
            ),
            const _RulesSection(
              title: 'Relancer les 6 dés',
              body:
                  'Si vous parvenez à mettre les 6 dés de côté, vous relancez '
                  '6 dés neufs en conservant les points accumulés. Attention : '
                  'si ce nouveau lancer est un bust, vous perdez tout ce qui a '
                  'été accumulé pendant le tour.',
            ),
            const _RulesSection(
              title: 'Mode didactique ou strict',
              body:
                  'Chaque joueur choisit son mode avant la partie, et ce choix '
                  'est affiché à tous.\n'
                  '• Didactique : les dés qui peuvent marquer sont mis en '
                  'évidence, et les combinaisons et points sont calculés.\n'
                  "• Strict : aucune aide. Une sélection interdite est refusée, "
                  'sans dire pourquoi.',
            ),
            const _RulesSection(
              title: 'Stratégie',
              body:
                  '• Relancer avec peu de dés augmente fortement le risque de bust.\n'
                  '• Avec 1 ou 2 dés restants, le risque de bust est très élevé.\n'
                  '• Les 1 et les 5 sont les seuls dés qui marquent seuls.\n'
                  '• Avec 3 dés, tenter un brelan est risqué mais peut valoir le coup.',
            ),
            const _RulesSection(
              title: 'Fin de partie',
              body:
                  "Dès qu'un joueur atteint ou dépasse $targetScore points en "
                  'banquant, la partie se termine et le classement final '
                  "s'affiche.",
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: filledStyle(MedColors.dark, fg: MedColors.gold),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer les règles'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RulesSection extends StatelessWidget {
  const _RulesSection({
    required this.title,
    required this.body,
    this.monospace = false,
  });

  final String title;
  final String body;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Card(
        color: MedColors.card,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: MedColors.dark,
                ),
              ),
              const Divider(color: MedColors.parchmentText, height: 14),
              Text(
                body,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: MedColors.mid,
                  fontFamily: monospace ? 'monospace' : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
