import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Écran d'accueil provisoire. Les écrans du jeu (configuration, partie,
/// règles, scores) seront portés depuis la version Android à l'étape suivante.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Farkle',
                  style: text.displayMedium?.copyWith(
                      color: MedColors.dark, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text(
                'Premier à $targetScore points',
                style: text.titleMedium?.copyWith(color: MedColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
