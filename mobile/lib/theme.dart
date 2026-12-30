import 'package:flutter/material.dart';

/// Couleurs reprises du design Stitch.
abstract final class Couleurs {
  static const encre = Color(0xFF17151A);
  static const encreDouce = Color(0xFF57535E);
  static const blanc = Color(0xFFFFFFFF);
  static const beige = Color(0xFFF8F3EA);
  static const trait = Color(0xFFE6E2DC);
  static const orange = Color(0xFFFF8A1F);
  static const lime = Color(0xFFE1EDA0);
  static const beurre = Color(0xFFFFD84D);
  static const lilas = Color(0xFFD5C8FF);
  static const ciel = Color(0xFFBFE0FA);
  static const peche = Color(0xFFFFE0CC);
  static const sauge = Color(0xFFDCE8DF);
}

abstract final class Textes {
  static TextStyle _style(double taille, double ligne, FontWeight graisse) =>
      TextStyle(
        fontFamily: 'InstrumentSans',
        fontSize: taille,
        height: ligne / taille,
        fontWeight: graisse,
        color: Couleurs.encre,
      );
  static final geant = _style(
    36,
    38,
    FontWeight.w700,
  ).copyWith(letterSpacing: -0.6);
  static final grand = _style(
    28,
    32,
    FontWeight.w700,
  ).copyWith(letterSpacing: -0.4);
  static final moyen = _style(
    22,
    28,
    FontWeight.w700,
  ).copyWith(letterSpacing: -0.2);
  static final titre = _style(18, 24, FontWeight.w700);
  static final corps = _style(16, 24, FontWeight.w400);
  static final corpsDoux = corps.copyWith(color: Couleurs.encreDouce);
  static final bouton = _style(16, 22, FontWeight.w600);
  static final etiquette = _style(14, 20, FontWeight.w600);
  static final petit = _style(12, 16, FontWeight.w600);
  static const code = TextStyle(
    fontFamily: 'SourceCodePro',
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.4,
    color: Couleurs.encreDouce,
    fontVariations: [FontVariation('wght', 600)],
  );
}

OutlineInputBorder _bord(Color couleur, [double largeur = 1]) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: couleur, width: largeur),
    );

final themeApp = ThemeData(
  useMaterial3: true,
  fontFamily: 'InstrumentSans',
  scaffoldBackgroundColor: Couleurs.beige,
  colorScheme: ColorScheme.fromSeed(seedColor: Couleurs.lime).copyWith(
    primary: Couleurs.encre,
    onPrimary: Couleurs.blanc,
    surface: Couleurs.blanc,
    onSurface: Couleurs.encre,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Couleurs.beige,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    hintStyle: Textes.corpsDoux,
    border: _bord(Couleurs.trait),
    enabledBorder: _bord(Couleurs.trait),
    focusedBorder: _bord(Couleurs.encre, 2),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: Couleurs.encre,
    contentTextStyle: Textes.corps.copyWith(color: Couleurs.blanc),
  ),
);
