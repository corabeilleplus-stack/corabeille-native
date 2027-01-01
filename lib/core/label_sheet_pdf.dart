// Planches d'étiquettes d'un lot (parité du 28/12/2026) : même format que le site (/admin/etiquettes) :
// A4, 24 étiquettes 70 × 37 mm (3 colonnes, 8 rangées, marge haute et basse de 0,5 mm), un QR vers la
// page publique de vérification par article. Impression à 100 % (sans mise à l'échelle).
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Origine officielle imprimée dans les QR (jamais l'adresse de l'appareil).
const kCanonicalOrigin = 'https://corabeille.com';

String normalizeSerial(String raw) => raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// « CB12345678901 » → « CB-12345-67890-1 » (même découpage que le site).
String formatSerial(String raw) {
  final s = normalizeSerial(raw);
  if (s.length != 13) return s;
  return '${s.substring(0, 2)}-${s.substring(2, 7)}-${s.substring(7, 12)}-${s.substring(12)}';
}

String verificationUrl(String serial, {String origin = kCanonicalOrigin}) => '${origin.replaceFirst(RegExp(r'/$'), '')}/v/${formatSerial(serial)}';

/// Articles imprimables : aucun si le lot est rappelé ; sinon ceux en stock, ou tous sauf annulés.
List<Map<String, dynamic>> printableUnits(Map<String, dynamic> lot, List<Map<String, dynamic>> units, {required bool onlyInStock}) {
  if (lot['status'] == 'recalled') return const [];
  return units.where((u) => onlyInStock ? u['status'] == 'in_stock' : u['status'] != 'void').toList();
}

/// Coin haut gauche, en mm, de l'étiquette de rang [n] sur sa feuille. Les places sont calculées :
/// trois fois 70 mm dépassent la page d'un arrondi, et une mise en page automatique passait à deux
/// colonnes en perdant le bas de la planche.
(double, double) labelPlace(int n) => (n % 3 * 70, 0.5 + n ~/ 3 * 37);

Future<Uint8List> buildLabelSheetPdf({
  required Map<String, dynamic> lot,
  required List<Map<String, dynamic>> units,
  required String Function(String code) lotLabel,
  required String Function(String date) bestBeforeLabel,
  bool guides = false,
  (pw.Font, pw.Font)? fonts,
}) async {
  final f = fonts ??
      (
        pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')),
      );
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: f.$1, bold: f.$2), title: 'Étiquettes ${lot['code'] ?? ''}', author: 'CORABEILLE');
  final product = (lot['products'] is Map ? (lot['products'] as Map)['name'] : null) ?? '';
  final bb = DateTime.tryParse('${lot['best_before'] ?? ''}');
  final bestBefore = bb == null ? null : '${bb.month.toString().padLeft(2, '0')}/${bb.year}';
  const mm = PdfPageFormat.mm;
  for (var i = 0; i < units.length; i += 24) {
    final page = units.sublist(i, (i + 24).clamp(0, units.length));
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(children: [
        for (final (n, u) in page.indexed)
          pw.Positioned(
            left: labelPlace(n).$1 * mm,
            top: labelPlace(n).$2 * mm,
            child: pw.Container(
              width: 70 * mm,
              height: 37 * mm,
              padding: const pw.EdgeInsets.symmetric(vertical: 2.5 * mm, horizontal: 3 * mm),
              decoration: guides ? pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.2 * mm, style: pw.BorderStyle.dashed)) : null,
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: verificationUrl('${u['serial']}'), width: 25 * mm, height: 25 * mm),
                pw.SizedBox(width: 2.5 * mm),
                pw.Expanded(
                  child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text('CORABEILLE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.4, letterSpacing: 0.8)),
                    pw.Text('$product', maxLines: 1, overflow: pw.TextOverflow.clip, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.4)),
                    if ('${lot['unit_label'] ?? ''}'.isNotEmpty) pw.Text('${lot['unit_label']}', style: const pw.TextStyle(fontSize: 7.4)),
                    pw.Text(lotLabel('${lot['code'] ?? ''}'), style: const pw.TextStyle(fontSize: 7.4)),
                    if (bestBefore != null) pw.Text(bestBeforeLabel(bestBefore), style: const pw.TextStyle(fontSize: 7.4)),
                    pw.SizedBox(height: 0.6 * mm),
                    pw.Text(formatSerial('${u['serial']}'), style: pw.TextStyle(font: pw.Font.courierBold(), fontSize: 7)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    ));
  }
  return doc.save();
}
