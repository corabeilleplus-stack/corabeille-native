// Miellerie : étiquettes internes, collées sur les seaux, les fûts et les bacs. Le QR contient le
// code du lot. Le format est une donnée : celui de l'imprimante d'étiquettes (104 mm, prévu au cahier
// des charges) s'ajoutera ici, sans changer le dessin.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _mm = PdfPageFormat.mm;

class LabelSheet {
  const LabelSheet(this.page, {required this.columns, required this.rows});
  final PdfPageFormat page;
  final int columns;
  final int rows;

  int get perPage => columns * rows;
  double get width => page.width / columns;
  double get height => page.height / rows;
}

/// Feuille A4 de 8 étiquettes de 105 × 74 mm, sans marge.
const kA4Eight = LabelSheet(PdfPageFormat.a4, columns: 2, rows: 4);

/// [lines] : ce qui s'écrit sous le code. [first] : première place libre de la feuille, à partir de 1.
Future<Uint8List> buildLotLabels({
  required String code,
  required List<String> lines,
  int copies = 1,
  int first = 1,
  LabelSheet sheet = kA4Eight,
  (pw.Font, pw.Font)? fonts,
}) async {
  final f = fonts ??
      (
        pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')),
      );
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: f.$1, bold: f.$2), title: code, author: 'CORABEILLE');
  final label = pw.Padding(
    padding: const pw.EdgeInsets.all(8 * _mm),
    child: pw.Row(children: [
      pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.quartile),
        data: code,
        width: 34 * _mm,
        height: 34 * _mm,
      ),
      pw.SizedBox(width: 5 * _mm),
      pw.Expanded(
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.FittedBox(child: pw.Text(code, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold))),
            pw.SizedBox(height: 2 * _mm),
            for (final l in lines) pw.Text(l, maxLines: 2, style: const pw.TextStyle(fontSize: 11)),
          ],
        ),
      ),
    ]),
  );
  final end = first - 1 + copies;
  for (var start = 0; start < end; start += sheet.perPage) {
    doc.addPage(pw.Page(
      pageFormat: sheet.page,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Column(children: [
        for (var r = 0; r < sheet.rows; r++)
          pw.Row(children: [
            for (var c = 0; c < sheet.columns; c++)
              pw.SizedBox(
                width: sheet.width,
                height: sheet.height,
                child: switch (start + r * sheet.columns + c) { final i when i >= first - 1 && i < end => label, _ => null },
              ),
          ]),
      ]),
    ));
  }
  return doc.save();
}
