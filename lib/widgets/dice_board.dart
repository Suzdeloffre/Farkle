import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'die_face.dart';

/// Plateau de dés partagé par la partie locale et la partie en ligne.
///
/// Les dés gardés (mis de côté) sont rangés dans la colonne de gauche
/// (`ValueKey('locked-column')`) ; seuls les dés en jeu restent au centre.
/// Après des dés chauds, plus aucun dé n'est gardé : les 6 reviennent au centre.
/// Chaque dé garde la clé `ValueKey('die-$i')`. Tient dans 360 dp de large.
class DiceBoard extends StatelessWidget {
  const DiceBoard({
    super.key,
    required this.dice,
    this.locked = const {},
    this.selected = const {},
    this.scoring = const {},
    this.rolled = true,
    this.canPick = false,
    this.didactic = false,
    this.onToggle,
    this.bust = false,
    this.rolling = false,
    this.lockedGroup = const {},
  });

  final List<int> dice;
  final Set<int> locked;
  final Set<int> selected;

  /// Dés qui peuvent marquer (mis en évidence en mode didactique seulement).
  final Set<int> scoring;

  /// Faux avant le premier lancer du tour.
  final bool rolled;

  /// Vrai quand le joueur peut choisir des dés.
  final bool canPick;

  /// Didactique : seuls les dés qui marquent sont touchables ; en strict,
  /// tous les dés en jeu le sont et les règles refusent l'interdit.
  final bool didactic;

  /// Appelé au toucher d'un dé ; null = plateau non touchable.
  final ValueChanged<int>? onToggle;

  /// Les dés en jeu s'affichent en rouge (lancer sans aucun point).
  final bool bust;

  /// Les dés en jeu « roulent » (attente de la réponse du serveur).
  final bool rolling;

  /// Pour chaque dé gardé (indice), le rang de la validation qui l'a mis de
  /// côté dans le tour : 0 = première validation, 1 = deuxième… Sert au
  /// dégradé de vert des dés gardés. Un dé gardé absent de la table prend le
  /// rang 0.
  final Map<int, int> lockedGroup;

  static const _maxSize = 80.0;
  static const _gap = 10.0; // DieFace padding (2 x 5)
  static const _lockedRatio = 0.6;

  /// Center die size that fits 3 dice per row plus both side columns.
  static double dieSizeFor(double width) {
    // 3 * (c + gap) + 2 * (c * ratio + gap + 4) <= width
    final c = (width - 3 * _gap - 2 * (_gap + 4)) / (3 + 2 * _lockedRatio);
    return c.clamp(40.0, _maxSize).floorToDouble();
  }

  DieLook _look(int i) {
    if (!rolled) return DieLook.idle;
    if (locked.contains(i)) return DieLook.locked;
    if (bust) return DieLook.bust;
    if (selected.contains(i)) return DieLook.selected;
    if (scoring.contains(i)) return DieLook.scoring;
    return DieLook.rolled;
  }

  Widget _die(int i, {required double size}) {
    final isSelected = selected.contains(i);
    final tappable =
        onToggle != null &&
        canPick &&
        !bust &&
        !locked.contains(i) &&
        (isSelected || !didactic || scoring.contains(i));
    if (rolling && !locked.contains(i)) {
      return _RollingDie(
        key: ValueKey('rolling-$i'),
        seed: i,
        builder: (value) => DieFace(
          key: ValueKey('die-$i'),
          value: value,
          look: DieLook.rolled,
          size: size,
        ),
      );
    }
    return DieFace(
      key: ValueKey('die-$i'),
      value: dice[i],
      look: _look(i),
      size: size,
      lockedShade: lockedGroup[i] ?? 0,
      onTap: tappable ? () => onToggle!(i) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lockedIdx =
        [
          for (var i = 0; i < dice.length; i++)
            if (rolled && locked.contains(i)) i,
        ]..sort((a, b) {
          final r = (lockedGroup[a] ?? 0).compareTo(lockedGroup[b] ?? 0);
          return r != 0 ? r : a.compareTo(b);
        });
    final active = [
      for (var i = 0; i < dice.length; i++)
        if (!rolled || !locked.contains(i)) i,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.hasBoundedWidth ? box.maxWidth : 400.0;
        final size = dieSizeFor(width);
        final lockedSize = (size * _lockedRatio).floorToDouble();
        final sideWidth = lockedSize + _gap + 4;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Colonne des dés gardés (largeur réservée même quand elle est vide).
            SizedBox(
              width: sideWidth,
              child: Column(
                key: const ValueKey('locked-column'),
                children: [
                  for (final i in lockedIdx) _die(i, size: lockedSize),
                ],
              ),
            ),
            Expanded(
              child: Center(
                // 3 dés par ligne.
                child: SizedBox(
                  width: 3 * (size + _gap) + 0.5,
                  child: Wrap(
                    key: const ValueKey('center-dice'),
                    alignment: WrapAlignment.center,
                    children: [for (final i in active) _die(i, size: size)],
                  ),
                ),
              ),
            ),
            SizedBox(width: sideWidth),
          ],
        );
      },
    );
  }
}

/// Dé qui « roule » : les faces changent et le dé penche légèrement.
/// L'animation ne tourne que tant que le widget est affiché.
class _RollingDie extends StatefulWidget {
  const _RollingDie({super.key, required this.seed, required this.builder});

  final int seed;
  final Widget Function(int value) builder;

  @override
  State<_RollingDie> createState() => _RollingDieState();
}

class _RollingDieState extends State<_RollingDie>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final step = (_c.value * 6).floor();
      final value = (step * 5 + widget.seed * 2) % 6 + 1;
      return Transform.rotate(
        angle: sin(_c.value * 2 * pi + widget.seed) * 0.25,
        child: widget.builder(value),
      );
    },
  );
}
