import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'die_face.dart';

/// Texte affiché pendant les chargements longs.
const tavernMessage =
    'Vous entrez dans une taverne, mais un gros barbu vous empêche '
    "d'accéder aux tables de jeu, patientez…";

/// Faces shown in turn while the die rolls.
const _faces = [3, 5, 1, 6, 2, 4];

/// Loading screen: a rolling die and the tavern message.
///
/// With "reduce animations" (`MediaQuery.disableAnimations`) the die stays
/// still and no ticker runs.
class TavernLoader extends StatefulWidget {
  const TavernLoader({super.key, this.message = tavernMessage});

  final String message;

  @override
  State<TavernLoader> createState() => _TavernLoaderState();
}

class _TavernLoaderState extends State<TavernLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 130,
              child: still
                  ? const Align(
                      alignment: Alignment.bottomCenter,
                      child: DieFace(
                        key: ValueKey('tavern-die'),
                        value: 5,
                        look: DieLook.rolled,
                        size: 72,
                      ),
                    )
                  : AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final t = _controller.value;
                        // Two hops per turn, turning on itself, changing face.
                        final hop = math.sin(t * 2 * math.pi).abs();
                        return Align(
                          alignment: Alignment.bottomCenter,
                          child: Transform.translate(
                            offset: Offset(0, -50 * hop),
                            child: Transform.rotate(
                              angle: t * 2 * math.pi * 2,
                              child: DieFace(
                                key: const ValueKey('tavern-die'),
                                value: _faces[(t * 12).floor() % 6],
                                look: DieLook.rolled,
                                size: 72,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                color: MedColors.dark,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
