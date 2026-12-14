// Dossier de preuve d'un producteur (0179), fabriqué sur l'appareil à partir de ce que le serveur
// rend à l'administration (proofExport) : logo CORABEILLE tel quel en tête, producteur, contrôle
// de la chaîne, pièces et empreintes, sceaux, chronologie. Rien n'est inventé.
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

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(Object? v) => [for (final x in (v is List ? v : const [])) _map(x)];

/// Contenu du dossier (testé sans PDF).
({String name, List<(String, String)> head, String chain, List<String> docs, List<String> seals, List<List<String>> entries})
    proofSections(S s, Map<String, dynamic> d) {
  final prod = _map(d['producer']);
  final f = _map(d['fiscal']);
  final chain = _map(d['chain']);
  final name = '${prod['display_name'] ?? prod['farm_name'] ?? '—'}';
  return (
    name: name,
    head: [
      (s.t('pfa_choose'), name),
      (s.t('fx_legalName'), '${f['legal_name'] ?? '—'}'),
      (s.t('fx_regime'), f['regime'] == null ? '—' : s.t('fx_reg_${f['regime']}')),
      (s.t('fx_ifu'), '${f['ifu'] ?? '—'}'),
      (
        s.t('fxa_mandate'),
        f['mandate_accepted_at'] == null
            ? s.t('fxa_noMandate')
            : s.t('fx_signedOn', {'d': _date(f['mandate_accepted_at']), 'n': '${f['mandate_signed_name'] ?? ''}'}),
      ),
    ],
    chain: chain['ok'] == true
        ? s.t('pfa_chainOk', {'n': '${chain['checked'] ?? 0}'})
        : s.t('pfa_chainBroken', {'n': '${chain['broken_at'] ?? '?'}', 'r': '${chain['reason'] ?? '?'}'}),
    docs: [
      for (final x in _list(d['documents']))
        '${_date(x['registered_at'])} — ${'${x['uri']}'.split('/').last} — SHA-256 ${x['sha256']}',
    ],
    seals: [
      for (final x in _list(d['seals']))
        '${x['day']} — n° ${x['last_seq']} — ${x['seal_hash']} — ${x['chain_ok'] == true ? 'OK' : '!'}',
    ],
    entries: [
      for (final r in _list(d['rows']))
        [
          'n° ${r['seq']} — ${_date(r['created_at'])} — ${r['action']} ${r['source_table'] ?? ''}',
          [
            _map(r['context'])['role'],
            r['actor_id'],
            _map(r['context'])['ip'],
            if (_map(r['context'])['code'] != null) s.t('pf_withCode'),
          ].where((x) => x != null && '$x'.isNotEmpty).join(' · '),
          '${r['prev_hash']} → ${r['hash']}',
        ].where((x) => x.isNotEmpty).toList(),
    ],
  );
}

Future<Uint8List> buildProofPdf(S s, Map<String, dynamic> d, {(pw.Font, pw.Font)? fonts, Uint8List? logo}) async {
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
  final x = proofSections(s, d);
  final gold = PdfColor.fromInt(0xFFD4AF37);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: f.$1, bold: f.$2), title: s.t('pfa_pdfTitle'), author: 'CORABEILLE');
  pw.Widget h(String t) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 10, bottom: 4),
    child: pw.Text(t, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
  );
  pw.Widget small(String t, {bool bold = false}) =>
      pw.Text(t, style: pw.TextStyle(fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 0, 36, 32),
    header: (c) => c.pageNumber == 1
        ? pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Container(height: 5, color: gold),
            pw.SizedBox(height: 10),
            pw.Row(children: [
              if (img != null) pw.Image(pw.MemoryImage(img), width: 36, height: 36),
              if (img != null) pw.SizedBox(width: 10),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('CORABEILLE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)),
                pw.Text('${s.t('pfa_pdfTitle')} — ${x.name}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
                pw.Text(s.t('pfa_pdfGenerated', {'d': _date(d['generated_at'])}), style: const pw.TextStyle(fontSize: 9)),
              ]),
            ]),
            pw.SizedBox(height: 10),
          ])
        : pw.SizedBox(height: 20),
    build: (_) => [
      for (final (k, v) in x.head) pw.Text('$k : $v', style: const pw.TextStyle(fontSize: 10)),
      h(s.t('pfa_pdfChain')),
      pw.Text(x.chain, style: const pw.TextStyle(fontSize: 10)),
      h(s.t('pfa_pdfDocs')),
      for (final t in x.docs) small(t),
      h(s.t('pfa_pdfSeals')),
      for (final t in x.seals) small(t),
      h(s.t('pfa_pdfEntries')),
      for (final e in x.entries)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (var i = 0; i < e.length; i++) small(e[i], bold: i == 0),
          ]),
        ),
    ],
  ));
  return doc.save();
}
