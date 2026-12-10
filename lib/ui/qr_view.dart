// QR code CORABEILLE dessiné dans l'application (module `qr`, sans service extérieur) : même
// marque que le site (QrSvg) — correction d'erreur H, cadre or miel, logo au centre, légende
// « CORABEILLE » à partir de 140 points.
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../theme.dart';

class QrView extends StatelessWidget {
  const QrView(this.data, {super.key, this.size = 220});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final image = QrImage(
      QrCode(payload: QrPayload.fromString(data), errorCorrectLevel: QrErrorCorrectLevel.high),
    );
    final caption = size >= 140;
    return Semantics(
      label: 'QR CORABEILLE',
      child: Container(
        width: size,
        padding: EdgeInsets.all(size * 0.05),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Brand.gold, width: 3),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(child: CustomPaint(painter: _QrPainter(image))),
                  FractionallySizedBox(
                    widthFactor: 0.22,
                    heightFactor: 0.22,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: Brand.gold, width: 2),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: ClipOval(child: Image.asset('assets/brand/logo.png', fit: BoxFit.cover)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (caption)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'CORABEILLE',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    fontSize: size * 0.06,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final n = image.moduleCount;
    final cell = size.width / n;
    final dark = Paint()..color = const Color(0xFF191912);
    for (var x = 0; x < n; x++) {
      for (var y = 0; y < n; y++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + 0.4, cell + 0.4), dark);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
