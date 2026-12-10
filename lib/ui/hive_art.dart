// Illustrations animées originales (propriétaire, 10/12/2026 : guide animé « comme les
// applications pro », dans l'esprit des dessins d'abeilles et d'alvéoles qu'il a choisis).
// Tout est dessiné (aucune image copiée) : alvéole qui se remplit de miel avec une vague et une
// goutte qui tombe, grappe d'alvéoles qui apparaît, abeille qui arrive en vol courbe, logo et
// nom révélés. Mouvement réduit (réglage de l'appareil) ou essais : image fixe, finale.
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'bee.dart' show BeePainter;
import 'brand_video.dart';

bool get _isTest {
  try {
    return Platform.environment.containsKey('FLUTTER_TEST');
  } catch (_) {
    return false;
  }
}

bool stillMotion(BuildContext context) =>
    _isTest || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

const _honey = Color(0xFFE8A317);
const _honeyDeep = Color(0xFFB8740A);
const _honeyLight = Color(0xFFF6CE5A);

Path hexPath(Offset c, double r) {
  final p = Path();
  for (var i = 0; i < 6; i++) {
    final a = math.pi / 180 * (60 * i - 90);
    final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
    i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
  }
  return p..close();
}

/// Alvéole dorée avec miel qui ondule et goutte qui tombe ; [t] de 0 à 1 (boucle).
class _HoneyCellPainter extends CustomPainter {
  _HoneyCellPainter({required this.t, required this.fill, required this.dark});
  final double t;
  final double fill;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * 0.42;
    final c = Offset(size.width / 2, size.height * 0.46);
    final hex = hexPath(c, r);
    // Ombre douce.
    canvas.drawPath(
      hexPath(c + const Offset(0, 6), r),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.45 : 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    // Cire (fond de l'alvéole).
    canvas.drawPath(
      hex,
      Paint()
        ..shader = RadialGradient(
          colors: [
            dark ? const Color(0xFF2A2214) : const Color(0xFFFFF6DE),
            dark ? const Color(0xFF15110A) : const Color(0xFFF3E2B5),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    // Miel : niveau [fill] avec vague.
    canvas.save();
    canvas.clipPath(hex);
    final top = c.dy + r - 2 * r * fill;
    final wave = Path()..moveTo(c.dx - r, size.height);
    for (var x = -r; x <= r; x += 2) {
      final y =
          top + math.sin((x / r) * math.pi * 2 + t * math.pi * 2) * r * 0.05;
      wave.lineTo(c.dx + x, y);
    }
    wave
      ..lineTo(c.dx + r, size.height)
      ..close();
    canvas.drawPath(
      wave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [_honeyLight, _honey, _honeyDeep],
        ).createShader(Rect.fromLTRB(c.dx - r, top, c.dx + r, c.dy + r)),
    );
    // Reflet.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx - r * 0.35, top + r * 0.25),
        width: r * 0.35,
        height: r * 0.12,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.restore();
    // Bord doré fin, double.
    canvas.drawPath(
      hex,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..color = Brand.gold,
    );
    canvas.drawPath(
      hexPath(c, r * 0.9),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Brand.gold.withValues(alpha: 0.5),
    );
    // Coulure sous l'alvéole puis goutte qui tombe.
    final base = Offset(c.dx + r * 0.18, c.dy + r * 0.98);
    final drip = (t * 1.25).clamp(0.0, 1.0);
    final stretch = r * 0.18 * math.min(1, drip * 2);
    final runner = Path()
      ..moveTo(base.dx - r * 0.06, base.dy - 2)
      ..quadraticBezierTo(
        base.dx,
        base.dy + stretch * 1.4,
        base.dx + r * 0.06,
        base.dy - 2,
      )
      ..close();
    canvas.drawPath(runner, Paint()..color = _honey);
    if (drip > 0.5) {
      final fall = (drip - 0.5) / 0.5;
      final y =
          base.dy + stretch + fall * fall * (size.height - base.dy - stretch);
      final opacity = (1 - fall).clamp(0.0, 1.0);
      final drop = Path()
        ..moveTo(base.dx, y - r * 0.09)
        ..quadraticBezierTo(
          base.dx + r * 0.07,
          y + r * 0.02,
          base.dx,
          y + r * 0.06,
        )
        ..quadraticBezierTo(
          base.dx - r * 0.07,
          y + r * 0.02,
          base.dx,
          y - r * 0.09,
        );
      canvas.drawPath(drop, Paint()..color = _honey.withValues(alpha: opacity));
    }
  }

  @override
  bool shouldRepaint(_HoneyCellPainter old) =>
      old.t != t || old.fill != fill || old.dark != dark;
}

/// Alvéole de miel animée, avec une icône au centre et une abeille qui tourne autour.
class HoneyCell extends StatefulWidget {
  const HoneyCell({
    super.key,
    this.icon,
    this.size = 220,
    this.fill = 0.55,
    this.bee = true,
    this.dark = true,
  });
  final IconData? icon;
  final double size;
  final double fill;
  final bool bee;
  final bool dark;
  @override
  State<HoneyCell> createState() => _HoneyCellState();
}

class _HoneyCellState extends State<HoneyCell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (stillMotion(context)) {
      _c.value = 0.35;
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
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final a = t * math.pi * 2;
          final orbit = Offset(
            math.cos(a) * s * 0.46,
            math.sin(a) * s * 0.20 - s * 0.05,
          );
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _HoneyCellPainter(
                    t: t,
                    fill: widget.fill,
                    dark: widget.dark,
                  ),
                ),
              ),
              if (widget.icon != null)
                Transform.translate(
                  offset: Offset(0, -s * 0.06),
                  child: Icon(
                    widget.icon,
                    size: s * 0.26,
                    color: Brand.black.withValues(alpha: 0.82),
                  ),
                ),
              if (widget.bee)
                Transform.translate(
                  offset: orbit,
                  child: Transform.rotate(
                    angle: a + math.pi,
                    child: SizedBox(
                      width: s * 0.2,
                      height: s * 0.2,
                      child: CustomPaint(
                        painter: BeePainter(
                          flap: (math.sin(t * math.pi * 40) + 1) / 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Ouverture animée (une fois, avant le guide) : grappe d'alvéoles qui apparaît, miel qui
/// remplit le centre, logo révélé, abeille qui arrive en vol courbe, nom CORABEILLE lettre par
/// lettre. Environ 2,8 s ; un toucher la passe.
class IntroAnimation extends StatefulWidget {
  const IntroAnimation({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<IntroAnimation> createState() => _IntroAnimationState();
}

class _IntroAnimationState extends State<IntroAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.value > 0) return;
    if (stillMotion(context)) {
      _c.value = 1;
    } else {
      _c.forward().whenComplete(_finish);
    }
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _c.value = 1;
        _finish();
      },
      child: BrandVideoBackground(
        film: BrandFilm.pollen,
        veil: 0.35,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final size = MediaQuery.sizeOf(context);
            final unit = math.min(size.width, size.height) * 0.11;
            final cells = <Offset>[
              Offset.zero,
              for (var i = 0; i < 6; i++)
                Offset(
                  math.cos(math.pi / 3 * i) * unit * 1.74,
                  math.sin(math.pi / 3 * i) * unit * 1.74,
                ),
            ];
            final logo = Curves.easeOutBack.transform(_seg(t, 0.38, 0.70));
            final beeT = Curves.easeInOutCubic.transform(_seg(t, 0.45, 0.85));
            final word = _seg(t, 0.62, 0.98);
            // Vol courbe de l'abeille (de bas à gauche vers le haut à droite du logo).
            final p0 = Offset(-size.width * 0.55, size.height * 0.35);
            final p1 = Offset(-size.width * 0.1, -size.height * 0.45);
            final p2 = Offset(unit * 1.9, -unit * 1.6);
            final bx =
                (1 - beeT) * (1 - beeT) * p0.dx +
                2 * (1 - beeT) * beeT * p1.dx +
                beeT * beeT * p2.dx;
            final by =
                (1 - beeT) * (1 - beeT) * p0.dy +
                2 * (1 - beeT) * beeT * p1.dy +
                beeT * beeT * p2.dy;
            const name = 'CORABEILLE';
            final shown = (word * name.length).floor();
            return Stack(
              alignment: Alignment.center,
              children: [
                for (var i = 0; i < cells.length; i++)
                  Transform.translate(
                    offset: cells[i] - Offset(0, unit * 0.6),
                    child: Opacity(
                      opacity:
                          _seg(t, 0.02 + i * 0.04, 0.20 + i * 0.04) *
                          (1 - logo * 0.6),
                      child: CustomPaint(
                        size: Size.square(unit * 2.1),
                        painter: _CellOutline(
                          fill: i == 0 ? _seg(t, 0.2, 0.45) : 0,
                        ),
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(0, -unit * 0.6),
                  child: Transform.scale(
                    scale: 0.4 + 0.6 * logo,
                    child: Opacity(
                      opacity: logo.clamp(0.0, 1.0),
                      child: Image.asset(
                        'assets/brand/logo.png',
                        width: unit * 2.6,
                        height: unit * 2.6,
                      ),
                    ),
                  ),
                ),
                if (beeT > 0)
                  Transform.translate(
                    offset: Offset(bx, by - unit * 0.6),
                    child: Transform.rotate(
                      angle: beeT < 1 ? 0.9 - beeT * 0.9 : 0,
                      child: SizedBox(
                        width: unit * 0.9,
                        height: unit * 0.9,
                        child: CustomPaint(
                          painter: BeePainter(
                            flap: (math.sin(t * math.pi * 60) + 1) / 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(0, unit * 2.35),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        for (var i = 0; i < name.length; i++)
                          TextSpan(
                            text: name[i],
                            style: TextStyle(
                              color: Brand.gold.withValues(
                                alpha: i < shown ? 1 : 0,
                              ),
                            ),
                          ),
                      ],
                    ),
                    style: TextStyle(
                      fontFamily: 'Playfair Display',
                      fontSize: unit * 0.52,
                      fontWeight: FontWeight.w700,
                      letterSpacing: unit * 0.08,
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(0, unit * 2.95),
                  child: Opacity(
                    opacity: _seg(t, 0.85, 1),
                    child: Container(
                      width: unit * 3.2,
                      height: 1,
                      color: Brand.gold.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CellOutline extends CustomPainter {
  _CellOutline({required this.fill});
  final double fill;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final hex = hexPath(c, r);
    if (fill > 0) {
      canvas.save();
      canvas.clipPath(hex);
      canvas.drawRect(
        Rect.fromLTRB(c.dx - r, c.dy + r - 2 * r * fill, c.dx + r, c.dy + r),
        Paint()..color = _honey.withValues(alpha: 0.85),
      );
      canvas.restore();
    }
    canvas.drawPath(
      hex,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Brand.gold,
    );
  }

  @override
  bool shouldRepaint(_CellOutline old) => old.fill != fill;
}
