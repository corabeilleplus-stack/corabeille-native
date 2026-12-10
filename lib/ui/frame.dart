// Mise en page selon l'appareil (propriétaire, 10/12/2026 : « design adapté à chaque appareil »).
// Téléphone : l'écran entier. Tablette et ordinateur : l'écran est centré sur une largeur de
// lecture confortable, entouré du motif d'alvéoles de la charte et d'un fin liseré doré, au lieu
// de s'étirer sur toute la largeur. Appliqué à chaque page ouverte par-dessus les onglets.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'honeycomb.dart';

/// Classes de largeur (mêmes seuils que Material 3).
enum ScreenClass { phone, tablet, desktop }

ScreenClass screenClassOf(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w >= 1200) return ScreenClass.desktop;
  if (w >= 700) return ScreenClass.tablet;
  return ScreenClass.phone;
}

class WideFrame extends StatelessWidget {
  const WideFrame({super.key, required this.child, this.maxWidth = 920});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width < maxWidth + 120) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? const Color(0xFF070707) : const Color(0xFFF1EFE9),
      child: Honeycomb(
        opacity: dark ? 0.10 : 0.14,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Brand.gold.withValues(alpha: 0.45), width: 0.8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.5 : 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: MediaQuery(
                    // L'écran centré se comporte comme un écran de cette largeur.
                    data: MediaQuery.of(context).copyWith(
                      size: Size(maxWidth, size.height - 32),
                    ),
                    child: child,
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
