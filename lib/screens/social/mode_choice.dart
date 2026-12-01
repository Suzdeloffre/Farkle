import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Demande au joueur son mode pour une partie en ligne.
/// Renvoie true (didactique), false (strict) ou null (annulé).
Future<bool?> askMode(
  BuildContext context, {
  required String title,
  String? opponentInfo,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        if (opponentInfo != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(
              opponentInfo,
              style: const TextStyle(color: MedColors.mid, fontSize: 13),
            ),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            'Votre choix sera affiché à votre adversaire.',
            style: TextStyle(color: MedColors.textMuted, fontSize: 12),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(true),
          child: const ListTile(
            leading: Icon(Icons.school_outlined),
            title: Text('Avec l’aide didactique'),
            subtitle: Text(
              'Dés qui marquent mis en évidence, points calculés.',
            ),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(false),
          child: const ListTile(
            leading: Icon(Icons.gavel_outlined),
            title: Text('Mode strict'),
            subtitle: Text('Aucune aide. Les coups interdits restent refusés.'),
          ),
        ),
      ],
    ),
  );
}

String modeLabel(bool didactic) =>
    didactic ? 'avec l’aide didactique' : 'en mode strict';
