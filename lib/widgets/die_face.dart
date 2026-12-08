import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Apparence d'un dé selon son état.
enum DieLook {
  /// Avant le premier lancer.
  idle,

  /// Lancé, en jeu.
  rolled,

  /// Peut marquer (mis en évidence en mode didactique uniquement).
  scoring,

  /// Sélectionné par le joueur pour ce lancer.
  selected,

  /// Mis de côté lors d'un lancer précédent.
  locked,

  /// Dé d'un lancer sans aucun point (bust) : affiché en rouge.
  bust,
}

/// Un dé dessiné (fond, bordure et points).
class DieFace extends StatelessWidget {
  const DieFace({
    super.key,
    required this.value,
    required this.look,
    this.onTap,
    this.size = 62,
    this.lockedShade = 0,
  });

  final int value;
  final DieLook look;
  final VoidCallback? onTap;
  final double size;

  /// Rank of the validation that kept this die (only used for [DieLook.locked]).
  final int lockedShade;

  @override
  Widget build(BuildContext context) {
    final shade = MedColors
        .keptGreens[lockedShade.clamp(0, MedColors.keptGreens.length - 1)];
    final (bg, border, width) = switch (look) {
      DieLook.locked => (
        shade,
        HSLColor.fromColor(shade)
            .withLightness(
              (HSLColor.fromColor(shade).lightness - 0.18).clamp(0.0, 1.0),
            )
            .toColor(),
        2.5,
      ),
      DieLook.selected => (MedColors.greenLight, MedColors.green, 2.5),
      DieLook.scoring => (MedColors.scoringBg, MedColors.goldLight, 1.5),
      DieLook.bust => (MedColors.bustDie, MedColors.red, 3.0),
      DieLook.idle => (MedColors.dieIdle, MedColors.disabled, 1.5),
      DieLook.rolled => (MedColors.dieRolled, MedColors.disabled, 1.5),
    };
    final label = switch (look) {
      DieLook.locked => 'Dé $value, mis de côté',
      DieLook.selected => 'Dé $value, sélectionné',
      DieLook.bust => 'Dé $value, bust',
      _ => 'Dé $value',
    };
    return Semantics(
      label: label,
      button: onTap != null,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(color: border, width: width),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(
              dimension: size,
              child: Padding(
                padding: EdgeInsets.all(size * 0.14),
                child: CustomPaint(
                  painter: _PipsPainter(
                    value,
                    look == DieLook.bust ? MedColors.bustFace : MedColors.card,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PipsPainter extends CustomPainter {
  _PipsPainter(this.value, this.face);
  final int value;
  final Color face;

  // Positions des points sur une grille 3 × 3 (colonne, ligne).
  static const _layout = {
    1: [(1, 1)],
    2: [(0, 0), (2, 2)],
    3: [(0, 0), (1, 1), (2, 2)],
    4: [(0, 0), (2, 0), (0, 2), (2, 2)],
    5: [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2)],
    6: [(0, 0), (2, 0), (0, 1), (2, 1), (0, 2), (2, 2)],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.width * 0.18),
    );
    canvas.drawRRect(shape, Paint()..color = face);
    canvas.drawRRect(
      shape,
      Paint()
        ..color = MedColors.mid
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final pip = Paint()..color = value == 1 ? MedColors.red : MedColors.dark;
    final r = size.width * 0.09;
    for (final (c, l) in _layout[value] ?? const <(int, int)>[]) {
      canvas.drawCircle(
        Offset(size.width * (0.22 + c * 0.28), size.height * (0.22 + l * 0.28)),
        value == 1 ? r * 1.4 : r,
        pip,
      );
    }
  }

  @override
  bool shouldRepaint(_PipsPainter old) =>
      old.value != value || old.face != face;
}
