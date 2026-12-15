// Contrat signé (0184) en PDF, fabriqué sur l'appareil à partir du texte figé rendu par le serveur
// (hrContractView) : bandeau Or Miel, logo CORABEILLE tel quel, texte, empreinte SHA-256 et
// signatures. L'empreinte permet de vérifier que le texte n'a pas changé.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../strings.dart';

String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}')?.toUtc().add(const Duration(hours: 1));
  if (d == null) return '—';
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// Bloc des signatures (testé sans PDF).
List<String> contractSignatureLines(S s, Map<String, dynamic> c) => [
  '${s.t('hr_sha')} : ${c['body_sha256'] ?? ''}',
  c['employee_signed_at'] != null
      ? s.t('hr_signedBy', {'name': '${c['employee_name'] ?? '—'}', 'date': _date(c['employee_signed_at'])})
      : s.t('hr_notSignedEmployee'),
  c['admin_signed_at'] != null
      ? s.t('hr_countersignedBy', {'name': '${c['admin_name'] ?? '—'}', 'date': _date(c['admin_signed_at'])})
      : s.t('hr_notSignedAdmin'),
];

Future<Uint8List> buildContractPdf(S s, Map<String, dynamic> c) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf'));
  Uint8List? img;
  try {
    img = (await rootBundle.load('assets/brand/logo.png')).buffer.asUint8List();
  } catch (_) {}
  final gold = PdfColor.fromInt(0xFFD4AF37);
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    title: '${c['title'] ?? ''}',
    author: 'CORABEILLE',
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 0, 36, 32),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(height: 5, color: gold),
                pw.SizedBox(height: 10),
                pw.Row(
                  children: [
                    if (img != null) pw.Image(pw.MemoryImage(img), width: 36, height: 36),
                    if (img != null) pw.SizedBox(width: 10),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('CORABEILLE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)),
                          pw.Text(
                            '${c['title'] ?? ''}',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 10),
              ],
            )
          : pw.SizedBox(height: 20),
      build: (_) => [
        for (final para in '${c['body'] ?? ''}'.split('\n'))
          para.trim().isEmpty ? pw.SizedBox(height: 6) : pw.Text(para, style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 12),
        pw.Text(s.t('hr_signatures'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        for (final l in contractSignatureLines(s, c)) pw.Text(l, style: const pw.TextStyle(fontSize: 8.5)),
      ],
    ),
  );
  return doc.save();
}
