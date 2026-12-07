import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Demande le mode de jeu contre Henris.
///
/// Renvoie `true` (didactique), `false` (strict) ou `null` (annulé).
/// [lastDidactic] est le dernier choix mémorisé : son bouton est mis en avant.
Future<bool?> showHenrisModeDialog(
  BuildContext context, {
  required bool lastDidactic,
}) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    backgroundColor: MedColors.card,
    title: const Text(
      'Jouer contre Henris',
      style: TextStyle(color: MedColors.dark),
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ModeButton(
          key: const ValueKey('henris-mode-strict'),
          label: 'Strict',
          explanation: 'Aucune aide : à vous de repérer les dés qui marquent.',
          highlighted: !lastDidactic,
          onTap: () => Navigator.of(context).pop(false),
        ),
        const SizedBox(height: 12),
        _ModeButton(
          key: const ValueKey('henris-mode-didactic'),
          label: 'Didactique',
          explanation: 'Les dés qui marquent sont mis en évidence et les refus expliqués.',
          highlighted: lastDidactic,
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
    actions: [
      TextButton(
        key: const ValueKey('henris-mode-cancel'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler', style: TextStyle(color: MedColors.mid)),
      ),
    ],
  ),
);

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    super.key,
    required this.label,
    required this.explanation,
    required this.highlighted,
    required this.onTap,
  });

  final String label;
  final String explanation;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(4),
    );
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          highlighted ? '$label (dernier choix)' : label,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          explanation,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13),
        ),
      ],
    );
    return SizedBox(
      width: double.infinity,
      child: highlighted
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: MedColors.dark,
                foregroundColor: MedColors.gold,
                padding: const EdgeInsets.all(16),
                shape: shape,
              ),
              onPressed: onTap,
              child: child,
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: MedColors.dark,
                side: const BorderSide(color: MedColors.mid),
                padding: const EdgeInsets.all(16),
                shape: shape,
              ),
              onPressed: onTap,
              child: child,
            ),
    );
  }
}
