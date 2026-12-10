// Abeille 3D photoréaliste (propriétaire, 10/12/2026 : « une abeille totalement en 3D
// photoréaliste avec de vraies ombres et de vraies ailes »). Rendue avec Blender (Cycles) à
// partir d'un modèle original (tool/abeille3d/bee.py) : poils, bandes, yeux composés, pattes
// articulées, ailes translucides irisées à nervures, ombre réelle. En vol : boucle de battement
// d'ailes (WebP animé) avec un léger flottement ; au repos ou en mouvement réduit : image fixe.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'hive_art.dart' show stillMotion;

const kBeeFlying = 'assets/bee/abeille_vol.webp';
const kBeeResting = 'assets/bee/abeille.png';

class RealBee extends StatefulWidget {
  const RealBee({super.key, this.size = 120, this.flying = true, this.hover = true});
  final double size;
  final bool flying;

  /// Léger flottement vertical (vol stationnaire).
  final bool hover;
  @override
  State<RealBee> createState() => _RealBeeState();
}

class _RealBeeState extends State<RealBee> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = stillMotion(context);
    if (!_still && widget.hover && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      widget.flying && !_still ? kBeeFlying : kBeeResting,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Abeille',
    );
    if (_still || !widget.hover) return image;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value * 2 * math.pi;
        return Transform.translate(
          offset: Offset(math.sin(t) * widget.size * 0.03, math.sin(t * 2) * widget.size * 0.05),
          child: Transform.rotate(angle: math.sin(t) * 0.04, child: child),
        );
      },
      child: image,
    );
  }
}
