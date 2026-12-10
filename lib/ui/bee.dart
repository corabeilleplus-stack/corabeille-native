// Abeille dessinée (charte : Or Miel, noir) : marque statique, abeille vivante qui se déplace
// dans des alvéoles (comme le bouton Urgence abeilles du site) et bulle flottante déplaçable.
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'real_bee.dart';

/// Abeille immobile (titres, icônes).
class BeeMark extends StatelessWidget {
  const BeeMark({super.key, this.size = 24});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Image.asset(kBeeResting, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
  );
}

/// Alvéoles dessinées en fond (nid d'abeille).
class HoneycombPainter extends CustomPainter {
  HoneycombPainter({required this.color, this.cell = 18, this.phase = 0});
  final Color color;
  final double cell;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final hx = cell * math.sqrt(3);
    final vy = cell * 1.5;
    for (var row = -1; row * vy < size.height + cell; row++) {
      for (var col = -1; col * hx < size.width + hx; col++) {
        final cx = col * hx + (row.isOdd ? hx / 2 : 0) + phase % hx;
        final cy = row * vy;
        final path = Path();
        for (var k = 0; k < 6; k++) {
          final a = math.pi / 6 + k * math.pi / 3;
          final pt = Offset(cx + cell * math.cos(a), cy + cell * math.sin(a));
          k == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(HoneycombPainter old) =>
      old.phase != phase || old.color != color;
}

/// Abeille vivante : bat des ailes et se promène d'alvéole en alvéole sans quitter le cadre.
/// Respecte « réduire les animations » du système.
class LiveBee extends StatefulWidget {
  const LiveBee({super.key, this.size = 56, this.background});
  final double size;
  final Color? background;
  @override
  State<LiveBee> createState() => _LiveBeeState();
}

class _LiveBeeState extends State<LiveBee> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  /// Pas d'animation sans fin si le système demande moins d'animations (ni pendant les tests
  /// automatiques, qui attendent que l'écran soit immobile).
  static final bool _testing = () {
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _testing;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bg = widget.background ?? Brand.black;
    return ClipOval(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = still ? 0.0 : _c.value;
            // Parcours en forme de huit (la « danse » des abeilles), dans les limites du cadre.
            final a = t * 2 * math.pi;
            final dx = math.sin(a) * widget.size * 0.16;
            final dy = math.sin(2 * a) * widget.size * 0.1;
            final heading = math.atan2(
              math.cos(2 * a) * 0.2,
              math.cos(a) * 0.16,
            );
            final flap = still ? 0.6 : (math.sin(t * 2 * math.pi * 40) + 1) / 2;
            return CustomPaint(
              painter: HoneycombPainter(
                color: Brand.gold.withValues(alpha: 0.35),
                cell: widget.size / 6,
              ),
              child: ColoredBox(
                color: bg.withValues(alpha: 0.0),
                child: Center(
                  child: Transform.translate(
                    offset: Offset(dx, dy),
                    // Abeille 3D : regarde dans le sens du vol (retournée quand elle repart).
                    child: Transform.flip(
                      flipX: math.cos(a) < 0 && heading.isFinite && flap >= 0,
                      child: RealBee(size: widget.size * 0.72, hover: false),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
