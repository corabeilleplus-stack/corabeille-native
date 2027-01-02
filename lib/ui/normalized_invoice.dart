// Facture normalisée e-MCF (30/12/2026), comme le site (src/components/invoice/NormalizedInvoice.jsx)
// et sur le modèle de la facture du serveur de la DGI : vendeur, client, articles avec groupe de
// taxation, ventilation des impôts, AIB, taxe spécifique, total, paiements, éléments de sécurité
// (QR, code MECeF/DGI, NIM, compteurs, heure), bandeau « TEST FACTURE » en mode test.
// Étiquettes fi_* : en français dans les deux langues (exigence de l'auto-déclaration de la DGI).
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import 'qr_view.dart';
import '../theme.dart';

int _n0(Object? v) => (v is num ? v : num.tryParse('${v ?? ''}') ?? 0).round();

/// Montant en francs CFA, espaces entre milliers, sans décimales (comme la DGI).
String fiMoney(Object? v) {
  final s = _n0(v).abs().toString();
  final b = StringBuffer(_n0(v) < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}

/// Quantité : jusqu'à 3 décimales, virgule française.
String fiQty(Object? q) {
  final v = (q is num ? q : num.tryParse('${q ?? ''}') ?? 0).toDouble();
  final r = (v * 1000).round() / 1000;
  return (r == r.roundToDouble() ? r.toInt().toString() : r.toString()).replaceAll('.', ',');
}

/// Lignes de la ventilation à partir des montants de la DGI.
List<({String group, num rate, int total, int base, int tax})> fiBreakdown(Map<String, dynamic> a) {
  final rows = <({String group, num rate, int total, int base, int tax})>[];
  void add(String g, Object? total, Object? base, Object? tax, num rate) {
    if (_n0(total) != 0) rows.add((group: g, rate: rate, total: _n0(total), base: _n0(base), tax: _n0(tax)));
  }

  add('A', a['taa'], a['taa'], 0, (a['ta'] as num?) ?? 0);
  add('B', a['tab'], a['hab'], a['vab'], (a['tb'] as num?) ?? 18);
  add('C', a['tac'], a['tac'], 0, (a['tc'] as num?) ?? 0);
  add('D', a['tad'], a['had'], a['vad'], (a['td'] as num?) ?? 18);
  add('E', a['tae'], a['tae'], 0, 0);
  add('F', a['taf'], a['taf'], 0, 0);
  return rows;
}

const _ink = Color(0xFF111111);
const _muted = Color(0xFF4B5563);
const _red = Color(0xFFDC2626);

class NormalizedInvoiceView extends StatelessWidget {
  const NormalizedInvoiceView({super.key, required this.seller, required this.invoice});
  final Map<String, dynamic> seller;
  final Map<String, dynamic> invoice;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final a = jsonMap(invoice['amounts']);
    final sec = invoice['security'] is Map ? jsonMap(invoice['security']) : null;
    final test = invoice['mode'] != 'production';
    final client = jsonMap(invoice['client']);
    final aib = invoice['aib'] == 'A' ? 1 : invoice['aib'] == 'B' ? 5 : null;
    const base = TextStyle(color: _ink, fontSize: 12, height: 1.35);
    final bold = base.copyWith(fontWeight: FontWeight.w700);
    final small = base.copyWith(fontSize: 10.5, color: _muted);
    Widget banner() => Container(
      key: const Key('fi-test-banner'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(border: Border.all(color: _red, width: 2)),
      child: Text(s.t('fi_testBanner'), textAlign: TextAlign.center, style: bold.copyWith(color: _red)),
    );
    Widget section(String k) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(s.t(k), style: small.copyWith(letterSpacing: 1)),
    );
    Widget row(List<Widget> cells, {bool head = false}) => Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: head ? _muted : const Color(0xFFE5E7EB))),
      ),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells),
    );
    Widget cell(String t, {int flex = 1, bool right = false, TextStyle? style}) => Expanded(
      flex: flex,
      child: Text(t, textAlign: right ? TextAlign.right : TextAlign.left, style: style ?? base),
    );
    final items = jsonList(invoice['items']);
    final payments = jsonList(invoice['payments']);
    return DefaultTextStyle(
      style: base,
      child: Container(
        key: const Key('normalized-invoice'),
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (test) banner(),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${seller['name'] ?? ''}', style: bold.copyWith(fontSize: 16)),
                  Text(s.t('fi_ifu', {'v0': '${seller['ifu'] ?? ''}'})),
                  if ('${seller['rccm'] ?? ''}'.isNotEmpty) Text(s.t('fi_rccm', {'v0': '${seller['rccm']}'})),
                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(s.t('fi_title_${invoice['type'] ?? 'FV'}'), style: bold.copyWith(fontSize: 14)),
                  Text(s.t('fi_number', {'v0': '${invoice['number'] ?? ''}'})),
                  if (sec?['datetime'] != null) Text(s.t('fi_date', {'v0': '${sec!['datetime']}'})),
                  Text(s.t('fi_seller', {'v0': '${invoice['operator'] ?? ''}'})),
                ]),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              _box([
                if ('${seller['address'] ?? ''}'.isNotEmpty) Text(s.t('fi_address', {'v0': '${seller['address']}'})),
                if ('${seller['contact'] ?? ''}'.isNotEmpty) Text(s.t('fi_contact', {'v0': '${seller['contact']}'})),
                if (sec?['nim'] != null) Text(s.t('fi_emcf', {'v0': '${sec!['nim']}'})),
              ]),
              _box([
                Text(s.t('fi_client'), style: bold),
                Text(s.t('fi_name', {'v0': '${client['name'] ?? ''}'})),
                Text(s.t('fi_ifu', {'v0': '${client['ifu'] ?? ''}'})),
                Text(s.t('fi_address', {'v0': '${client['address'] ?? ''}'})),
                Text(s.t('fi_contact', {'v0': '${client['contact'] ?? ''}'})),
              ]),
            ]),
            if ('${invoice['reference'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(s.t('fi_reference', {'v0': '${invoice['reference']}'})),
              ),
            const SizedBox(height: 10),
            row([
              cell('#', style: bold),
              cell(s.t('fi_colName'), flex: 5, style: bold),
              cell(s.t('fi_colPrice'), flex: 2, right: true, style: bold),
              cell(s.t('fi_colQty'), flex: 2, right: true, style: bold),
              cell(s.t('fi_colAmount'), flex: 3, right: true, style: bold),
            ], head: true),
            for (var i = 0; i < items.length; i++)
              row([
                cell('${i + 1}'),
                Expanded(
                  flex: 5,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${items[i]['code'] != null ? '${items[i]['code']} · ' : ''}${items[i]['name'] ?? ''}'),
                    if (items[i]['priceModification'] != null)
                      Text(
                        s.t('fi_origPrice', {
                          'v0': '${items[i]['priceModification']}',
                          'v1': fiMoney(items[i]['originalPrice']),
                        }),
                        style: small,
                      ),
                    if (_n0(items[i]['taxSpecific']) > 0)
                      Text(s.t('fi_taxSpecificLine', {'v0': fiMoney(items[i]['taxSpecific'])}), style: small),
                  ]),
                ),
                cell(fiMoney(items[i]['price']), flex: 2, right: true),
                cell(fiQty(items[i]['quantity']), flex: 2, right: true),
                cell(
                  '${fiMoney(_n0(items[i]['price']) * ((items[i]['quantity'] as num?) ?? 0))} [${items[i]['taxGroup'] ?? ''}]',
                  flex: 3,
                  right: true,
                ),
              ]),
            section('fi_breakdown'),
            row([
              cell(s.t('fi_colGroup'), flex: 4, style: bold),
              cell(s.t('fi_colTotal'), flex: 2, right: true, style: bold),
              cell(s.t('fi_colBase'), flex: 2, right: true, style: bold),
              cell(s.t('fi_colTax'), flex: 2, right: true, style: bold),
            ], head: true),
            for (final r in fiBreakdown(a))
              row([
                cell('${s.t('fi_g_${r.group}')}${r.rate != 0 ? ' (${r.rate}%)' : ''}', flex: 4),
                cell(fiMoney(r.total), flex: 2, right: true),
                cell(fiMoney(r.base), flex: 2, right: true),
                cell(fiMoney(r.tax), flex: 2, right: true),
              ]),
            if (_n0(a['ts']) > 0)
              row([
                cell(s.t('fi_taxSpecific'), flex: 4),
                cell(fiMoney(a['ts']), flex: 2, right: true),
                cell('', flex: 2),
                cell(fiMoney(a['ts']), flex: 2, right: true),
              ]),
            if (aib != null)
              row([
                cell(s.t('fi_aib', {'v0': '$aib'}), flex: 4),
                cell(fiMoney(a['aib']), flex: 2, right: true),
                cell('', flex: 2),
                cell(fiMoney(a['aib']), flex: 2, right: true),
              ]),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  s.t('fi_total', {'v0': fiMoney(invoice['total'])}),
                  key: const Key('fi-total'),
                  style: base.copyWith(fontSize: 16, letterSpacing: 2, decoration: TextDecoration.underline),
                ),
              ),
            ),
            section('fi_payments'),
            row([
              cell(s.t('fi_colPayment'), flex: 3, style: bold),
              cell(s.t('fi_colPaid'), flex: 2, right: true, style: bold),
            ], head: true),
            for (final p in payments)
              row([
                cell(s.has('fi_p_${p['name']}') ? s.t('fi_p_${p['name']}') : '${p['name'] ?? ''}', flex: 3),
                cell(fiMoney(p['amount']), flex: 2, right: true),
              ]),
            for (final l in jsonList(invoice['extra']).take(3))
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('$l')),
            section('fi_security'),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFF9CA3AF)), borderRadius: BorderRadius.circular(Radii.xs)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (test) banner(),
                if (sec?['code'] != null)
                  Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if ('${sec!['qr'] ?? ''}'.isNotEmpty) QrView('${sec['qr']}', size: 160),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.t('fi_code')),
                      Text('${sec['code']}', key: const Key('fi-code'), style: bold),
                      Text('${s.t('fi_nim')}  ${sec['nim'] ?? ''}'),
                      Text('${s.t('fi_counters')}  ${sec['counters'] ?? ''}'),
                      Text('${s.t('fi_time')}  ${sec['datetime'] ?? ''}'),
                    ]),
                  ])
                else
                  Text(s.t('fi_notProcessed'), textAlign: TextAlign.center, style: base.copyWith(color: const Color(0xFFB91C1C))),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box(List<Widget> children) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(border: Border.all(color: const Color(0xFF9CA3AF)), borderRadius: BorderRadius.circular(Radii.xs)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    ),
  );
}
