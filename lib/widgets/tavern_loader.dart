import 'package:material_ui/material_ui.dart';

/// Texte affiché pendant les chargements longs.
const tavernMessage =
    'Vous entrez dans une taverne, mais un gros barbu vous empêche '
    "d'accéder aux tables de jeu, patientez…";

/// Animated loading screen: a rolling die and the tavern message.
/// Stub: the final animation is written by the loader task.
class TavernLoader extends StatelessWidget {
  const TavernLoader({super.key, this.message = tavernMessage});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
