// Charte CORABEILLE (mêmes valeurs que le site, src/styles.css) : Or Miel mat, noir profond,
// blanc cire, vert forêt ; titres Playfair Display, texte Inter. Le texte doré utilise la
// teinte « or lisible » (contraste ≥ 4,5:1), jamais l'or brut.
import 'package:material_ui/material_ui.dart';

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
ThemeData buildTheme(
  Brightness b, {
  bool highContrast = false,
  bool underline = false,
}) {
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
    fontFamily: 'Inter',
    scaffoldBackgroundColor: scheme.surface,
  );
  final heading = base.textTheme.apply(fontFamily: 'Playfair Display');
  final linkStyle = underline
      ? const TextStyle(decoration: TextDecoration.underline)
      : null;
  return base.copyWith(
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: linkStyle),
    ),
    textTheme: base.textTheme.copyWith(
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
        TextStyle(fontFamily: 'Inter', fontSize: 12, color: scheme.onSurface),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.gold,
        foregroundColor: Brand.black,
        minimumSize: const Size(44, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

/// Couleur du texte doré lisible selon le fond.
Color goldText(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Brand.goldTextDark
    : Brand.goldTextLight;
