import 'package:flutter/material.dart';

/// Palette tirée des maquettes (fond vert très sombre, focus jaune, accent rouge).
class AppColors {
  static const bg = Color(0xFF0C1410);
  static const bgTop = Color(0xFF111C17);
  static const bgBottom = Color(0xFF0A110D);
  static const card = Color(0xFF13241B);
  static const cardFocused = Color(0xFF1A3125);
  static const navItem = Color(0xFF16231C);
  static const navItemFocused = Color(0xFF2A4135);
  static const focus = Color(0xFFFFD100);
  static const accent = Color(0xFFE3262B); // rouge CRTV / « EN DIRECT »
  static const green = Color(0xFF28C76F);
  static const text = Color(0xFFF2F2F2);
  static const textDim = Color(0xFFBFC4C1);
  static const textMuted = Color(0xFF8D9690);
  static const progressTrack = Color(0x33FFFFFF);
}

/// Dimensions de référence : toute l'UI est conçue en 1920×1080 puis mise à l'échelle.
class Design {
  static const double width = 1920;
  static const double height = 1080;
  static const double gutter = 107;
  static const double navHeight = 150;
  static const double focusBorder = 2;

  /// Hauteur réservée en bas à la barre d'aide télécommande.
  static const double hintsHeight = 96;
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: base.colorScheme.copyWith(
      primary: AppColors.focus,
      secondary: AppColors.accent,
      surface: AppColors.card,
    ),
    textTheme: base.textTheme.apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    focusColor: Colors.transparent,
    highlightColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
  );
}

class AppText {
  static const sectionTitle = TextStyle(fontSize: 34, fontWeight: FontWeight.w400, color: AppColors.text);
  static const sectionSubtitle = TextStyle(fontSize: 26, color: AppColors.textDim);
  static const cardTitle = TextStyle(fontSize: 24, fontWeight: FontWeight.w500, color: AppColors.text, height: 1.25);
  static const cardMeta = TextStyle(fontSize: 18, color: AppColors.textMuted, letterSpacing: .3);
  static const kicker =
      TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: AppColors.textMuted, letterSpacing: .8);
}
