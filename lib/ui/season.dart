// Décor de saison autour du logo (halo et ornement) et bannière discrète. Le logo n'est jamais
// modifié : l'image reste la même, le décor est posé autour.
import 'package:material_ui/material_ui.dart';

import '../core/season.dart';
import '../strings.dart';
import 'common.dart';
import '../theme.dart';

class SeasonLogo extends StatelessWidget {
  const SeasonLogo({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    if (scope != null) Season.ensure(scope.api);
    final logo = Image.asset('assets/brand/logo.png', width: size, height: size);
    return ValueListenableBuilder<SeasonTheme?>(
      valueListenable: Season.notifier,
      builder: (context, th, _) {
        if (th == null) return logo;
        final glyph = th.glyph;
        return Semantics(
          label: 'CORABEILLE',
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (th.wreath) ...[
                Positioned(left: -size * 0.24, top: -size * 0.24, child: _Wreath(size: size * 1.48)),
                logo,
              ] else
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: th.accent, width: 2),
                    boxShadow: [BoxShadow(color: th.accent.withValues(alpha: 0.45), blurRadius: 10)],
                  ),
                  child: logo,
                ),
              if (th.hatAsset != null)
                Positioned(
                  top: -size * 0.42,
                  left: size * 0.1,
                  child: SeasonHat(asset: th.hatAsset!, width: size * 0.66),
                )
              else if (glyph.isNotEmpty)
                Positioned(
                  top: -size * 0.22,
                  right: -size * 0.22,
                  child: ExcludeSemantics(
                    child: Text(
                      glyph,
                      key: const Key('season-glyph'),
                      style: TextStyle(
                        fontSize: size * 0.42 < 11 ? 11 : size * 0.42,
                        height: 1,
                        color: th.accent,
                        shadows: const [Shadow(color: Colors.white, blurRadius: 3)],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class SeasonBanner extends StatefulWidget {
  const SeasonBanner({super.key});
  @override
  State<SeasonBanner> createState() => _SeasonBannerState();
}

class _SeasonBannerState extends State<SeasonBanner> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ValueListenableBuilder<SeasonTheme?>(
      valueListenable: Season.notifier,
      builder: (context, th, _) {
        final text = th?.banner(s.lang);
        if (th == null || text == null || Season.dismissed.contains(th.code)) return const SizedBox.shrink();
        return Card(
          key: const Key('season-banner'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.l),
            side: BorderSide(color: th.accent, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: Row(
              children: [
                if (th.glyph.isNotEmpty) ...[
                  ExcludeSemantics(child: Text(th.glyph, style: TextStyle(color: th.accent, fontSize: 20))),
                  const SizedBox(width: 10),
                ],
                Expanded(child: Text(text)),
                IconButton(
                  tooltip: s.t('season_close'),
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => Season.dismissed.add(th.code)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}


/// Accessoire de saison (image), légèrement incliné, sans interaction ni lecture d'écran.
class SeasonHat extends StatelessWidget {
  const SeasonHat({super.key, required this.asset, required this.width});
  final String asset;
  final double width;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Transform.rotate(
        angle: -0.24,
        child: Image.asset(asset, key: const Key('season-hat'), width: width, height: width * 0.9),
      ),
    ),
  );
}

/// Pose l'accessoire de saison sur le haut d'un bouton rond (bulle d'urgence).
class SeasonHatOn extends StatelessWidget {
  const SeasonHatOn({super.key, required this.size, required this.child});
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SeasonTheme?>(
    valueListenable: Season.notifier,
    builder: (context, th, _) {
      final hat = th?.hatAsset;
      if (hat == null) return child;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(top: -size * 0.34, left: 0, child: SeasonHat(asset: hat, width: size * 0.7)),
        ],
      );
    },
  );
}


class _Wreath extends StatelessWidget {
  const _Wreath({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Image.asset('assets/season/wreath.png', key: const Key('season-wreath'), width: size, height: size),
    ),
  );
}

/// Couronne de saison autour d'une photo ronde (profil) ; rien hors saison.
class SeasonFrame extends StatelessWidget {
  const SeasonFrame({super.key, required this.size, required this.child});
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SeasonTheme?>(
    valueListenable: Season.notifier,
    builder: (context, th, _) {
      if (th == null || !th.wreath) return child;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: -size * 0.24, top: -size * 0.24, child: _Wreath(size: size * 1.48)),
          child,
        ],
      );
    },
  );
}
