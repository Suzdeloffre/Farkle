import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'die_face.dart';

/// Texte affiché pendant les chargements longs.
const tavernMessage =
    'Vous entrez dans une taverne, mais un gros barbu vous empêche '
    "d'accéder aux tables de jeu, patientez…";

/// Messages shown in turn while loading (same list as `web/index.html`).
const tavernMessages = [
  tavernMessage,
  'Le tavernier astique une chope en vous fixant du coin de l’œil…',
  'On cherche une chaise qui ne grince pas, patientez…',
  'Le ménestrel accorde son luth, juste une minute…',
  'Un nain triche déjà aux dés dans le coin, on s’en occupe…',
  'La soupe du jour sent étrangement le dragon, ne posez pas de questions…',
  'On souffle sur les dés pour la chance, ça prend un instant…',
  'Le videur consulte sa liste d’invités, il lit lentement…',
  'On rallume les chandelles et on chasse les rats, presque fini…',
  'Un barde raconte sa vie à votre place, ça devrait bientôt finir…',
  'Le gobelet de dés est introuvable, on fouille derrière le comptoir…',
];

/// Delay between two messages.
const _messageDelay = Duration(milliseconds: 3500);

/// Faces shown in turn while the die rolls.
const _faces = [3, 5, 1, 6, 2, 4];

/// Loading screen: a rolling die and the tavern message.
///
/// With "reduce animations" (`MediaQuery.disableAnimations`) the die stays
/// still and no ticker runs.
class TavernLoader extends StatefulWidget {
  const TavernLoader({super.key, this.message});

  /// When set, only this message is shown; otherwise [tavernMessages] rotate.
  final String? message;

  @override
  State<TavernLoader> createState() => _TavernLoaderState();
}

class _TavernLoaderState extends State<TavernLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  final _random = math.Random();
  Timer? _timer;
  late int _index = _random.nextInt(tavernMessages.length);

  @override
  void initState() {
    super.initState();
    if (widget.message == null) {
      _timer = Timer.periodic(_messageDelay, (_) => _nextMessage());
    }
  }

  void _nextMessage() {
    if (!mounted) return;
    setState(() {
      // Never the same message twice in a row.
      _index =
          (_index + 1 + _random.nextInt(tavernMessages.length - 1)) %
          tavernMessages.length;
    });
  }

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
    _timer?.cancel();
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
            AnimatedSwitcher(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              child: Text(
                widget.message ?? tavernMessages[_index],
                key: ValueKey(widget.message ?? _index),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  color: MedColors.dark,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
