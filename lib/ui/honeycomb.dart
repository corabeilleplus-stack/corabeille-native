// Motif d'alvéoles de la charte (10 à 20 % d'opacité) : fond discret des en-têtes et des marges
// sur grand écran. Dessiné, aucune image ; ne capte jamais le toucher.
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class HoneycombPainter extends CustomPainter {
  HoneycombPainter({required this.color, this.cell = 22, this.stroke = 1});
  final Color color;
  final double cell;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final w = sqrt(3) * cell;
    final h = 1.5 * cell;
    for (var row = -1; row * h < size.height + cell; row++) {
      for (var col = -1; col * w < size.width + w; col++) {
        final cx = col * w + (row.isOdd ? w / 2 : 0);
        final cy = row * h;
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final a = pi / 180 * (60 * i - 30);
          final p = Offset(cx + cell * cos(a), cy + cell * sin(a));
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        path.close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(HoneycombPainter old) => old.color != color || old.cell != cell;
}

/// Fond d'alvéoles derrière [child] ([opacity] entre 0,10 et 0,20 comme la charte).
class Honeycomb extends StatelessWidget {
  const Honeycomb({super.key, required this.child, this.opacity = 0.12, this.cell = 22});
  final Widget child;
  final double opacity;
  final double cell;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: HoneycombPainter(color: Brand.gold.withValues(alpha: opacity.clamp(0.10, 0.20)), cell: cell),
    child: child,
  );
}
