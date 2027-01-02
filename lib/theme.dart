// Charte officielle CORABEILLE v1.0 (septembre 2025), appliquée strictement (propriétaire,
// 10/12/2026) : Or Miel #D4AF37, Noir profond #000000, Blanc crème #F8F8F8 ; secondaires Vert
// Sauge #A0B099 et Brun Terre / Grège #B5A595 ; titres Playfair Display, texte Open Sans
// (14 points minimum) ; lignes fines dorées, motif d'alvéoles discret (lib/ui/honeycomb.dart).
// Lisibilité (contrastes vérifiés) : l'or pur ne sert jamais de texte sur fond clair (1,98:1) ;
// le texte doré y prend l'or miel foncé #7A5C0B (5,88:1). Sur noir, l'or de la charte se lit
// (9,99:1). Texte noir sur bouton or : 9,99:1 ; noir sur sauge : 9,16:1.
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'core/display.dart' show Density, FontChoice;

class Brand {
  static const gold = Color(0xFFD4AF37); // Or Miel
  static const goldTextLight = Color(0xFF7A5C0B); // or lisible sur crème (5,88:1)
  static const goldTextDark = Color(0xFFD4AF37); // or de la charte sur noir (9,99:1)
  static const wax = Color(0xFFF8F8F8); // Blanc crème
  static const black = Color(0xFF000000); // Noir profond
  static const ink = Color(0xFF000000); // texte sur crème
  static const sage = Color(0xFFA0B099); // Vert Sauge
  static const greige = Color(0xFFB5A595); // Brun Terre / Grège
  static const muted = Color(0xFF5E5A52); // texte secondaire sur crème (6,46:1)
  static const forest = Color(0xFF4F6148); // sauge foncée (texte ou icône sur crème)
  static const iconBg = Color(0xFF000000);
}

/// Couleurs d'état. Fond plein (texte blanc) : [dangerFill], [successFill]. Texte et icônes :
/// variantes claires sur fond sombre, sinon le contraste tombe sous 4,5:1.
abstract final class Status {
  static const dangerFill = Color(0xFFC62828);
  static const successFill = Color(0xFF2E7D32);
  static bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color danger(BuildContext c) => _dark(c) ? const Color(0xFFFF8A80) : dangerFill;
  static Color success(BuildContext c) => _dark(c) ? const Color(0xFF81C784) : successFill;
  static Color warning(BuildContext c) => _dark(c) ? const Color(0xFFFFD54F) : const Color(0xFF8A5A00);
}

/// Arrondis de la charte : un seul jeu de valeurs pour tous les écrans.
abstract final class Radii {
  static const double xs = 4; // repères, lignes de graphique
  static const double s = 8; // vignettes, étiquettes
  static const double m = 12; // photos, blocs
  static const double control = 14; // champs et boutons
  static const double l = 16; // cartes dans une page
  static const double xl = 20; // cartes, fenêtres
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
    FontChoice.brand => 'Open Sans',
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
    secondary: Brand.sage,
    onSecondary: Brand.black,
    tertiary: Brand.greige,
    onTertiary: Brand.black,
    error: dark ? const Color(0xFFEB6060) : const Color(0xFFB01C1C),
    onError: Colors.white,
    surface: dark ? Brand.black : Brand.wax,
    onSurface: dark ? Brand.wax : Brand.ink,
    surfaceContainerLowest: dark ? const Color(0xFF0D0D0D) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF141414) : const Color(0xFFF3F1EC),
    surfaceContainer: dark ? const Color(0xFF1B1B1B) : const Color(0xFFEDEAE3),
    surfaceContainerHigh: dark ? const Color(0xFF222222) : const Color(0xFFE6E2D9),
    outline: highContrast
        ? (dark ? Brand.wax : Brand.ink)
        : (dark ? const Color(0xFF3A352C) : Brand.greige),
    outlineVariant: dark ? const Color(0xFF2A2721) : const Color(0xFFE2DCD0),
    onSurfaceVariant: highContrast
        ? (dark ? Brand.wax : Brand.ink)
        : (dark ? const Color(0xFFC9C0AE) : Brand.muted),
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
    // Toucher doux (scintillement léger) et transitions d'écran fondues de 200–300 ms.
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    focusColor: strongFocus ? Brand.gold.withValues(alpha: 0.55) : null,
  );
  // Échelle (propriétaire, 10/12/2026) : titre 32, sous-titre 24, section 20, texte 16,
  // légende 14, micro 12 (jamais moins) ; interligne aéré pour une lecture douce.
  final scaled = base.textTheme.copyWith(
    displaySmall: base.textTheme.displaySmall?.copyWith(fontSize: 32, height: 1.2),
    headlineMedium: base.textTheme.headlineMedium?.copyWith(fontSize: 28, height: 1.2),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(fontSize: 24, height: 1.25),
    titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 20, height: 1.3),
    titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 18, height: 1.3),
    titleSmall: base.textTheme.titleSmall?.copyWith(fontSize: 15, height: 1.35),
    bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15, height: 1.45),
    bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 13, height: 1.4),
    labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 15, letterSpacing: 0.2),
    labelSmall: base.textTheme.labelSmall?.copyWith(fontSize: 12),
  );
  final spaced = wideSpacing
      ? scaled.apply(letterSpacingDelta: 0.6, heightFactor: 1.2)
      : scaled;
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
        foregroundColor: dark ? Brand.gold : Brand.goldTextLight,
        textStyle: linkStyle,
        minimumSize: Size(target, target),
      ).copyWith(side: focusSide),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: Size(target, target + 4),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        foregroundColor: dark ? Brand.gold : Brand.goldTextLight,
        side: BorderSide(color: Brand.gold.withValues(alpha: 0.8)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(target, target))),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: Size(target, target)),
    ),
    // Lignes de liste plus serrées (10/12/2026 : « afficher 2 à 3 fois plus d'informations sans
    // nuire à la lisibilité ») : marges verticales réduites, sous-titre en petit texte secondaire.
    // Les grandes zones de toucher (réglage d'accessibilité) restent prioritaires.
    listTileTheme: ListTileThemeData(
      // Jamais moins de 48 points, même en liste serrée (norme du propriétaire, 10/12/2026).
      minTileHeight: bigTargets ? 64 : 48,
      minVerticalPadding: bigTargets ? 12 : 6,
      horizontalTitleGap: 12,
      minLeadingWidth: 28,
      subtitleTextStyle: spaced.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    ),
    textTheme: spaced.copyWith(
      displaySmall: heading.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: heading.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: heading.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleLarge: heading.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: heading.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: spaced.titleSmall?.copyWith(fontWeight: FontWeight.w600),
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
        borderRadius: BorderRadius.circular(Radii.xl),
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
    dividerTheme: DividerThemeData(
      color: Brand.gold.withValues(alpha: dark ? 0.35 : 0.45),
      thickness: 0.8,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: const BorderSide(color: Brand.gold, width: 2),
      ),
    ),
    chipTheme: ChipThemeData(
      selectedColor: Brand.gold.withValues(alpha: 0.30),
      side: BorderSide(color: scheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: Brand.gold,
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      dividerColor: scheme.outlineVariant,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: Brand.gold.withValues(alpha: 0.35)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF1B1B1B) : Brand.black,
      contentTextStyle: TextStyle(fontFamily: bodyFamily, color: Brand.wax, fontSize: 14),
      actionTextColor: Brand.gold,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: Brand.gold.withValues(alpha: 0.30),
      selectedIconTheme: IconThemeData(color: dark ? Brand.gold : Brand.black),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Brand.gold,
      foregroundColor: Brand.black,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: TextStyle(fontFamily: bodyFamily, fontSize: 15, fontWeight: FontWeight.w600),
        backgroundColor: Brand.gold,
        foregroundColor: Brand.black,
        minimumSize: Size(44, target + 4),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        elevation: 0,
        animationDuration: const Duration(milliseconds: 150),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l)),
      ).copyWith(side: focusSide),
    ),
  );
}

/// Couleur du texte doré lisible selon le fond.
Color goldText(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Brand.goldTextDark
    : Brand.goldTextLight;
