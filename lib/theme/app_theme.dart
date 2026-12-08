import 'package:material_ui/material_ui.dart';

/// Palette médiévale reprise de la version Android.
abstract final class MedColors {
  static const bg = Color(0xFFF2E8D5); // fond parchemin
  static const dark = Color(0xFF3B2A1A); // brun foncé / encre
  static const mid = Color(0xFF6B4C2A); // brun bois
  static const gold = Color(0xFFB8860B); // or terni
  static const red = Color(0xFF8B1A1A); // rouge bordeaux
  static const green = Color(0xFF2E5A1C); // vert forêt
  static const card = Color(0xFFFAF3E0); // parchemin clair
  static const textMuted = Color(0xFF7A6040); // texte secondaire
  static const goldLight = Color(0xFFD4A837); // or clair (mode didactique)
  static const greenLight = Color(0xFFD4E8C2); // vert clair (dé gardé)
  /// Kept-dice greens, one per validation rank (lightest first). Past the
  /// last entry the darkest is reused.
  static const keptGreens = <Color>[
    Color(0xFFD4E8C2),
    Color(0xFFA8D48A),
    Color(0xFF7BBA58),
    Color(0xFF4F9A3A),
    Color(0xFF2F7A28),
    Color(0xFF1A5A1E),
  ];
  static const parchmentText = Color(0xFFD4C4A0); // texte clair sur fond foncé
  static const disabled = Color(0xFFBFAA8A); // bouton désactivé, bordures
  static const scoringBg = Color(
    0xFFFFF0C0,
  ); // dé qui peut marquer (didactique)
  static const dieIdle = Color(0xFFEDE0C8); // dé avant le lancer
  static const dieRolled = Color(0xFFDDD0B8); // dé lancé
  static const winnerBg = Color(0xFFD6EAC8);
  static const bustBg = Color(0xFFEDD4D4);
  static const bustDie = Color(0xFFD98C8C); // cadre d'un dé en bust
  static const bustFace = Color(0xFFF2B8B8); // face d'un dé en bust
  static const leaderBg = Color(0xFFFAEFCC);
}

ThemeData buildAppTheme() => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: MedColors.mid,
    primary: MedColors.mid,
    secondary: MedColors.green,
    error: MedColors.red,
    surface: MedColors.card,
  ),
  scaffoldBackgroundColor: MedColors.bg,
  cardTheme: const CardThemeData(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
    ),
  ),
);

/// Bouton principal (fond foncé, texte doré ou blanc).
ButtonStyle filledStyle(
  Color bg, {
  Color fg = Colors.white,
  double height = 52,
}) => FilledButton.styleFrom(
  backgroundColor: bg,
  foregroundColor: fg,
  disabledBackgroundColor: MedColors.disabled,
  disabledForegroundColor: Colors.white70,
  minimumSize: Size.fromHeight(height),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
  ),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
);
