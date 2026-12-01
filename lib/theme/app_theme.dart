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
    );
