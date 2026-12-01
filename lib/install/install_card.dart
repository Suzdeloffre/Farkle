import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'install_prompt.dart';

/// Carte « Installer l'appli » : visible dans le navigateur tant que l'appli
/// n'est pas installée sur l'appareil.
class InstallCard extends StatefulWidget {
  const InstallCard({super.key, this.prompt = const InstallPrompt()});

  final InstallPrompt prompt;

  @override
  State<InstallCard> createState() => _InstallCardState();
}

class _InstallCardState extends State<InstallCard> {
  bool _done = false;

  Future<void> _install() async {
    final p = widget.prompt;
    if (p.canPrompt) {
      final outcome = await p.prompt();
      if (outcome == 'accepted' && mounted) setState(() => _done = true);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Installer Farkle'),
        content: Text(
          p.isIos
              ? '1. Touchez le bouton Partager (carré avec une flèche) en bas de Safari.\n'
                    '2. Choisissez « Sur l’écran d’accueil ».\n'
                    '3. Touchez « Ajouter ».\n\n'
                    'Farkle s’ouvrira ensuite comme une appli, en plein écran.'
              : 'Ouvrez le menu du navigateur (⋮) et choisissez '
                    '« Installer l’application » ou « Ajouter à l’écran d’accueil ».\n\n'
                    'Sur Android, utilisez Chrome.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prompt;
    if (!p.isWeb || p.isStandalone || _done) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        color: MedColors.greenLight,
        child: ListTile(
          leading: const Icon(Icons.install_mobile, color: MedColors.green),
          title: const Text('Installer l’appli sur ce téléphone'),
          subtitle: const Text('Icône sur l’écran d’accueil, plein écran.'),
          trailing: FilledButton(
            style: filledStyle(
              MedColors.green,
              height: 36,
            ).copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 36))),
            onPressed: _install,
            child: const Text('Installer'),
          ),
        ),
      ),
    );
  }
}
