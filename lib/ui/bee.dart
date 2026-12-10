// Abeille dessinée (charte : Or Miel, noir) : marque statique, abeille vivante qui se déplace
// dans des alvéoles (comme le bouton Urgence abeilles du site) et bulle flottante déplaçable.
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'real_bee.dart';

/// Dessin d'une abeille vue de dessus, tête vers le haut. [flap] de 0 à 1 ouvre les ailes.
class BeePainter extends CustomPainter {
  BeePainter({this.flap = 0.5, this.body = Brand.gold, this.ink = Brand.black});
  final double flap;
  final Color body;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h / 2);
    final wing = Paint()..color = Colors.white.withValues(alpha: 0.85);
    final wingLine = Paint()
      ..color = ink.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.02;
    final spread = 0.35 + 0.45 * flap;
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(c.dx, c.dy - h * 0.08);
      canvas.rotate(side * spread);
      final r = Rect.fromCenter(
        center: Offset(side * w * 0.2, -h * 0.14),
        width: w * 0.36,
        height: h * 0.42,
      );
      canvas.drawOval(r, wing);
      canvas.drawOval(r, wingLine);
      canvas.restore();
    }
    // Corps rayé
    final bodyRect = Rect.fromCenter(
      center: c.translate(0, h * 0.08),
      width: w * 0.42,
      height: h * 0.62,
    );
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.21)),
    );
    canvas.drawRect(bodyRect, Paint()..color = body);
    final stripe = Paint()..color = ink;
    for (var i = 0; i < 3; i++) {
      final y = bodyRect.top + bodyRect.height * (0.38 + i * 0.2);
      canvas.drawRect(
        Rect.fromLTWH(bodyRect.left, y, bodyRect.width, bodyRect.height * 0.09),
        stripe,
      );
    }
    canvas.restore();
    // Tête et dard
    canvas.drawCircle(
      c.translate(0, -h * 0.27),
      w * 0.15,
      Paint()..color = ink,
    );
    final sting = Path()
      ..moveTo(c.dx - w * 0.04, bodyRect.bottom - h * 0.02)
      ..lineTo(c.dx + w * 0.04, bodyRect.bottom - h * 0.02)
      ..lineTo(c.dx, bodyRect.bottom + h * 0.07)
      ..close();
    canvas.drawPath(sting, Paint()..color = ink);
    // Antennes
    final ant = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;
    for (final side in [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(c.dx + side * w * 0.05, c.dy - h * 0.38)
        ..quadraticBezierTo(
          c.dx + side * w * 0.12,
          c.dy - h * 0.5,
          c.dx + side * w * 0.2,
          c.dy - h * 0.48,
        );
      canvas.drawPath(p, ant);
    }
  }

  @override
  bool shouldRepaint(BeePainter old) => old.flap != flap || old.body != body;
}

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
