// Charte CORABEILLE (mêmes valeurs que le site, src/styles.css) : Or Miel mat, noir profond,
// blanc cire, vert forêt ; titres Playfair Display, texte Inter. Le texte doré utilise la
// teinte « or lisible » (contraste ≥ 4,5:1), jamais l'or brut.
import 'package:material_ui/material_ui.dart';

import 'core/display.dart' show Density, FontChoice;

class Brand {
  static const gold = Color(0xFFC49A4A); // hsl(41 49% 55%) Or mat
  static const goldTextLight = Color(0xFF745016); // hsl(36 75% 26%)
  static const goldTextDark = Color(0xFFD6B260); // hsl(41 60% 62%)
  static const wax = Color(0xFFF5EBD3); // hsl(40 65% 90%) Blanc cire
  static const black = Color(0xFF0A0A0A); // hsl(0 0% 4%)
  static const ink = Color(0xFF141414); // hsl(0 0% 8%)
  static const forest = Color(0xFF2E4C3F); // hsl(155 25% 24%)
  static const iconBg = Color(0xFF191912);
}

/// [highContrast] : bords et textes secondaires renforcés (réglage d'accessibilité).
/// [underline] : liens et boutons texte soulignés.
/// [font] : police de la charte, très lisible (Atkinson Hyperlegible) ou de l'appareil.
/// [wideSpacing] : lettres et lignes plus espacées (lecture facilitée, dyslexie).
/// [density] : interface serrée, normale ou aérée. [bigTargets] : zones de toucher de 56 points.
/// [strongFocus] : contour de sélection très visible (clavier, contacteurs).
ThemeData buildTheme(
  Brightness b, {
  bool highContrast = false,
  bool underline = false,
  FontChoice font = FontChoice.brand,
  bool wideSpacing = false,
  Density density = Density.normal,
  bool bigTargets = false,
  bool strongFocus = false,
}) {
  final bodyFamily = switch (font) {
    FontChoice.brand => 'Inter',
    FontChoice.readable => 'Atkinson Hyperlegible',
    FontChoice.device => null,
  };
  final headingFamily = switch (font) {
    FontChoice.brand => 'Playfair Display',
    FontChoice.readable => 'Atkinson Hyperlegible',
    FontChoice.device => null,
  };
  final target = bigTargets ? 56.0 : 48.0;
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(
    brightness: b,
    primary: Brand.gold,
    onPrimary: Brand.black,
    secondary: dark ? const Color(0xFF3D6553) : Brand.forest,
    onSecondary: Colors.white,
    error: dark ? const Color(0xFFEB6060) : const Color(0xFFB01C1C),
    onError: Colors.white,
    surface: dark ? Brand.black : Brand.wax,
    onSurface: dark ? Brand.wax : Brand.ink,
    surfaceContainerLowest: dark ? Brand.ink : Colors.white,
    surfaceContainerLow: dark
        ? const Color(0xFF181818)
        : const Color(0xFFFAF4E6),
    surfaceContainer: dark ? const Color(0xFF1F1F1F) : const Color(0xFFF2E9D2),
    outline: highContrast
        ? (dark ? Brand.wax : Brand.ink)
        : (dark ? const Color(0xFF2A2A2A) : const Color(0xFFDCD2BE)),
    outlineVariant: dark ? const Color(0xFF242424) : const Color(0xFFE6DDCB),
    onSurfaceVariant: highContrast
        ? (dark ? Brand.wax : Brand.ink)
        : (dark ? const Color(0xFFBFB39C) : const Color(0xFF575757)),
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: bodyFamily,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: switch (density) {
      Density.compact => VisualDensity.compact,
      Density.normal => VisualDensity.standard,
      Density.comfortable => const VisualDensity(horizontal: 2, vertical: 2),
    },
    materialTapTargetSize: MaterialTapTargetSize.padded,
    focusColor: strongFocus ? Brand.gold.withValues(alpha: 0.55) : null,
  );
  final spaced = wideSpacing
      ? base.textTheme.apply(letterSpacingDelta: 0.6, heightFactor: 1.2)
      : base.textTheme;
  final heading = headingFamily == null
      ? spaced
      : spaced.apply(fontFamily: headingFamily);
  final focusSide = strongFocus
      ? WidgetStateProperty.resolveWith<BorderSide?>(
          (st) => st.contains(WidgetState.focused)
              ? BorderSide(color: dark ? Brand.wax : Brand.ink, width: 3)
              : null,
        )
      : null;
  final linkStyle = underline
      ? const TextStyle(decoration: TextDecoration.underline)
      : null;
  return base.copyWith(
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: linkStyle,
        minimumSize: Size(target, target),
      ).copyWith(side: focusSide),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: Size(target, target)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: Size(target, target)),
    ),
    listTileTheme: ListTileThemeData(minTileHeight: bigTargets ? 64 : null),
    textTheme: spaced.copyWith(
      displaySmall: heading.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: heading.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: heading.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleLarge: heading.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: heading.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: Brand.gold.withValues(alpha: 0.25),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: bodyFamily,
          fontSize: 12,
          color: scheme.onSurface,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.gold,
        foregroundColor: Brand.black,
        minimumSize: Size(44, target),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ).copyWith(side: focusSide),
    ),
  );
}

/// Couleur du texte doré lisible selon le fond.
Color goldText(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Brand.goldTextDark
    : Brand.goldTextLight;
