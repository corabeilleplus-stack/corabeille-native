// Rapport d'intervention + facture des urgences abeilles, fabriqué sur l'appareil (module pdf,
// accord du propriétaire le 14/12/2026), avec les mêmes rubriques que le site
// (src/lib/bee-alert-report.js) : rapport, situation, déroulement, puis page de facture (lieu
// public : virement à CORABEILLE ; lieu privé : Mobile Money, reçu une fois payée).
// Polices et logo de la charte (Atkinson Hyperlegible, logo tel quel). Données relues par le
// serveur (beeAlertInvoicePrepare, beeAlertDetail ou beeAlertInvoiceView) : rien n'est inventé.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../strings.dart';

String _xof(num? n) =>
    '${(n ?? 0).round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F CFA';

String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (d == null) return '—';
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

const _steps = {'created', 'notified', 'ai_triage', 'classer', 'assigner', 'statut', 'service_alert', 'note'};

/// Lignes du rapport (testées sans PDF).
List<(String, String)> beeReportLines(S s, Map<String, dynamic> data) {
  final a = data['alert'] is Map ? Map<String, dynamic>.from(data['alert'] as Map) : <String, dynamic>{};
  final place = [a['address'], a['district'], a['city']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ');
  final lat = (a['lat'] as num?)?.toDouble();
  final lng = (a['lng'] as num?)?.toDouble();
  return [
    (s.t('bp_invoice'), '${data['invoice_number'] ?? '—'}'),
    (s.t('bp_report_code'), '${data['code'] ?? a['code'] ?? '—'}'),
    (s.t('bp_date'), _date(a['created_at'])),
    (s.t('bm_kind'), s.t('bm_k_${a['kind'] ?? 'autre'}')),
    (s.t('bp_danger'), a['danger'] == true ? s.t('bp_yes') : s.t('bp_no')),
    (s.t('bp_place'), place.isEmpty ? '—' : place),
    (s.t('bp_position'), lat == null || lng == null ? '—' : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
    (s.t('bp_amount'), _xof(data['amount'] as num?)),
  ];
}

List<String> beeStepLines(S s, List<dynamic>? events) => [
  for (final e in events ?? const [])
    if (e is Map && _steps.contains(e['kind']))
      '${_date(e['at'])} — ${s.t('bp_step_${e['kind']}')}'
          '${e['kind'] == 'statut' && ((e['data'] is Map ? e['data']['value'] : null) ?? e['value']) != null ? ' : ${(e['data'] is Map ? e['data']['value'] : null) ?? e['value']}' : ''}',
];

/// PDF : rapport puis facture. [fonts] et [logo] permettent aux tests de se passer des ressources.
Future<Uint8List> buildBeeReportPdf(
  S s,
  Map<String, dynamic> data, {
  (pw.Font, pw.Font)? fonts,
  Uint8List? logo,
}) async {
  final f = fonts ??
      (
        pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')),
      );
  Uint8List? img = logo;
  if (img == null && fonts == null) {
    try {
      img = (await rootBundle.load('assets/brand/logo.png')).buffer.asUint8List();
    } catch (_) {}
  }
  final gold = PdfColor.fromInt(0xFFD4AF37);
  final grey = PdfColor.fromInt(0xFF646464);
  final a = data['alert'] is Map ? Map<String, dynamic>.from(data['alert'] as Map) : <String, dynamic>{};
  final priv = a['place_kind'] == 'private';
  final report = '${data['report'] ?? ''}'.trim();
  final situation = '${a['ai_summary'] ?? a['description'] ?? ''}'.trim();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: f.$1, bold: f.$2), title: '${data['invoice_number'] ?? data['code'] ?? ''}', author: 'CORABEILLE');

  pw.Widget header(String title) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Container(height: 5, color: gold),
    pw.SizedBox(height: 10),
    pw.Row(children: [
      if (img != null) pw.Image(pw.MemoryImage(img), width: 36, height: 36),
      if (img != null) pw.SizedBox(width: 10),
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('CORABEILLE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)),
        pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
      ]),
    ]),
    pw.SizedBox(height: 14),
  ]);

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(42, 0, 42, 36),
    header: (c) => c.pageNumber == 1 ? header(s.t('bp_title')) : pw.SizedBox(height: 24),
    build: (_) => [
      for (final (k, v) in beeReportLines(s, data))
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(width: 140, child: pw.Text(k, style: pw.TextStyle(color: grey, fontSize: 10))),
            pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 10))),
          ]),
        ),
      if (situation.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Text(s.t('bp_situation'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        pw.SizedBox(height: 4),
        pw.Text(situation, style: const pw.TextStyle(fontSize: 10)),
      ],
      pw.SizedBox(height: 10),
      pw.Text(s.t('bp_steps'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
      pw.SizedBox(height: 4),
      for (final line in beeStepLines(s, data['events'] as List?)) pw.Text(line, style: const pw.TextStyle(fontSize: 9.5)),
    ],
  ));

  final paidAt = data['paid_at'];
  final ref = '${data['payment_reference'] ?? ''}';
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(42, 0, 42, 36),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      header(s.t('bp_invoiceN', {'n': '${data['invoice_number'] ?? ''}'})),
      pw.Text(s.t('bp_invoiceFor', {'code': '${data['code'] ?? a['code'] ?? ''}', 'place': s.t(priv ? 'bp_private' : 'bp_public')}), style: const pw.TextStyle(fontSize: 11)),
      if (priv && '${data['payer_name'] ?? ''}'.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Text(s.t('bp_payer', {'n': '${data['payer_name']}'}), style: const pw.TextStyle(fontSize: 11)),
      ],
      pw.SizedBox(height: 10),
      pw.Text(s.t('bp_amountLine', {'x': _xof(data['amount'] as num?)}), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 10),
      pw.Text(
        paidAt != null
            ? s.t('bp_paid', {'d': _date(paidAt), 'ref': ref.isEmpty ? '' : s.t('bp_ref', {'r': ref})})
            : priv
            ? s.t('bp_payMobile')
            : s.t('bp_payTransfer'),
        style: const pw.TextStyle(fontSize: 11),
      ),
      if (report.isNotEmpty) ...[
        pw.SizedBox(height: 18),
        pw.Text(s.t('bp_beekeeper'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        pw.SizedBox(height: 4),
        pw.Text(report, style: const pw.TextStyle(fontSize: 10)),
      ],
    ]),
  ));
  return doc.save();
}
