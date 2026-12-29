// Onglet Gestion du producteur (14/12/2026, plan unifié lot 3) : mêmes fonctions que le site —
// Gestion (producerManager sur la période : argent par mois, stock, récoltes et fabrications avec
// lot automatique, dépenses, sites ; producerStockMove, producerBatchAdd, producerExpenseAdd /
// producerExpenseCancel, producerSiteSave, seuils d'alerte producerStockAlerts /
// producerStockAlertSave ; relevé de la période en PDF à partager), Statistiques (producerStats)
// et Historique (producerHistory, filtres et recherche). Le serveur ne rend que les données du
// producteur vérifié connecté.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'bee_invoice.dart' show sharePdf;

const kUnits = ['kg', 'g', 'l', 'piece', 'sac', 'botte', 'plateau', 'autre'];
const kExpenseKinds = ['semences', 'intrants', 'emballage', 'main_oeuvre', 'transport', 'materiel', 'autre'];
const kSiteKinds = ['parcelle', 'atelier', 'elevage', 'autre'];
const kHistoryGroups = {
  'dossier': [
    'submitted',
    'contract_accepted',
    'document_added',
    'document_approved',
    'document_rejected',
    'review_verified',
    'review_rejected',
    'review_suspended',
    'review_reinstated',
    'visit_recorded',
  ],
  'produits': ['product_proposed', 'product_updated', 'product_withdrawn', 'move_deposit', 'move_return'],
  'colis': ['pickup_ready', 'pickup_collected', 'pickup_code_wrong'],
  'ventes': ['sale', 'reversal', 'review_added', 'vente_autre'],
  'argent': ['statement_issued', 'statement_paid', 'statement_cancelled', 'expense'],
  'production': ['recolte', 'fabrication', 'perte', 'ajustement'],
};

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Bornes de la période (même calcul que le site).
({String from, String to}) periodBounds(String p, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final from = switch (p) {
    'month' => DateTime(n.year, n.month, 1),
    'quarter' => DateTime(n.year, n.month - 2, 1),
    _ => DateTime(n.year, 1, 1),
  };
  return (from: _iso(from), to: _iso(n));
}

String _xof(num? n) => '${(n ?? 0).round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F CFA';
String _qty(Object? v) {
  final n = num.tryParse('${v ?? 0}') ?? 0;
  return n == n.roundToDouble() ? '${n.toInt()}' : '$n';
}

String _monthLabel(BuildContext context, String m) {
  final d = DateTime.tryParse('$m-01');
  if (d == null) return m;
  return DateFormat('MMM yyyy', Localizations.localeOf(context).languageCode).format(d);
}

void _snack(BuildContext context, String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Texte d'un événement de l'historique (mêmes gabarits que le site).
String historyText(S s, Map<String, dynamic> r) {
  final d = <String, String>{};
  jsonMap(r['data']).forEach((k, v) => d[k] = v == null ? '' : '$v');
  if (d['net_xof'] != null && d['net_xof']!.isNotEmpty) d['net_xof'] = _xof(num.tryParse(d['net_xof']!));
  if (d.containsKey('amount_xof')) d['amount_xof'] = d['amount_xof']!.isEmpty ? '—' : _xof(num.tryParse(d['amount_xof']!));
  if (d.containsKey('product') && d['product']!.isEmpty) d['product'] = s.t('pmg_product');
  if (d['unit'] != null && s.has('pmg_u_${d['unit']}')) d['unit'] = s.t('pmg_u_${d['unit']}');
  if (d['kind'] != null && s.has('pmg_doc_${d['kind']}')) d['kind'] = s.t('pmg_doc_${d['kind']}');
  final key = 'pmg_ev_${r['kind']}';
  return s.has(key) ? s.t(key, d) : '${r['kind']}';
}

class ProducerGestionTab extends StatefulWidget {
  const ProducerGestionTab({super.key, required this.products, this.producerId});
  final List<Map<String, dynamic>> products;

  /// Équipe : gestion de CE producteur, en lecture seule (producerGestionStaff).
  final String? producerId;
  @override
  State<ProducerGestionTab> createState() => _ProducerGestionTabState();
}

class _ProducerGestionTabState extends State<ProducerGestionTab> {
  String _part = 'gestion';
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SegmentedButton<String>(
            segments: [
              for (final k in const ['gestion', 'stats', 'historique']) ButtonSegment(value: k, label: Text(s.t('pmg_part_$k'))),
            ],
            selected: {_part},
            onSelectionChanged: (v) => setState(() => _part = v.first),
          ),
        ),
        Expanded(
          child: switch (_part) {
            'stats' => ProducerStatsPart(producerId: widget.producerId),
            'historique' => ProducerHistoryPart(producerId: widget.producerId),
            _ => ProducerManagerPart(products: widget.products, producerId: widget.producerId),
          },
        ),
      ],
    );
  }
}

// ── Gestion ───────────────────────────────────────────────────────────────────────────────

class ProducerManagerPart extends StatefulWidget {
  const ProducerManagerPart({super.key, required this.products, this.producerId});
  final List<Map<String, dynamic>> products;
  final String? producerId;
  @override
  State<ProducerManagerPart> createState() => _ProducerManagerPartState();
}

class _ProducerManagerPartState extends State<ProducerManagerPart> {
  String _period = 'month';
  Map<String, dynamic>? _d;
  Map<String, Map<String, dynamic>>? _alerts;
  Object? _error;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    final b = periodBounds(_period);
    try {
      final pid = widget.producerId;
      final d = jsonMap(
        await (pid == null ? api.fn('producerManager', {'from': b.from, 'to': b.to}) : api.fn('producerGestionStaff', {'producer_id': pid, 'part': 'manager', 'from': b.from, 'to': b.to})),
      );
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    if (widget.producerId != null) return;
    try {
      final a = await api.fn('producerStockAlerts', {});
      if (mounted && a is List) {
        setState(
          () => _alerts = {
            for (final x in a)
              if (x is Map) '${x['item']}': Map<String, dynamic>.from(x),
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => _alerts = null);
    }
  }

  Future<bool> _save(String fn, Map<String, dynamic> body) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _snack(context, s.t('pmg_saved'));
      await _load();
      return true;
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _move(Map<String, dynamic> item, String kind) async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MoveSheet(label: '${item['label'] ?? ''}', kind: kind),
    );
    if (v == null || !mounted) return;
    await _save('producerStockMove', {'kind': kind, 'item': item['item'], ...v});
  }

  Future<void> _alert(Map<String, dynamic> item) async {
    final s = S.of(context);
    final cur = _alerts?['${item['item']}'];
    final c = TextEditingController(text: cur == null ? '' : _qty(cur['threshold']));
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('pmg_alertLabel')),
        content: TextField(
          key: const Key('pmg-alert-field'),
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: s.t('pmg_u_${item['unit'] ?? 'autre'}')),
        ),
        actions: [
          if (cur != null) TextButton(onPressed: () => Navigator.pop(ctx, 'remove'), child: Text(s.t('pmg_alertRemove'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('pmg-alert-ok'), onPressed: () => Navigator.pop(ctx, c.text), child: Text(s.t('save'))),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), c.dispose);
    if (r == null || !mounted) return;
    if (r == 'remove') {
      await _save('producerStockAlertSave', {'item': item['item'], 'threshold': null});
      return;
    }
    final v = num.tryParse(r.trim().replaceAll(',', '.'));
    if (v == null || v <= 0) return;
    await _save('producerStockAlertSave', {'item': item['item'], 'threshold': v});
  }

  Future<void> _pdf() async {
    final s = S.of(context);
    final d = _d;
    if (d == null) return;
    final b = periodBounds(_period);
    final months = [for (final m in jsonList(d['money'])) (m['month'] == null ? '' : _monthLabel(context, '${m['month']}'), m)];
    try {
      final bytes = await buildMoneyPdf(s, from: b.from, to: b.to, months: months);
      await sharePdf(bytes, 'gestion-${b.from}-${b.to}.pdf');
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (d == null) return const Center(child: CircularProgressIndicator());
    final money = jsonList(d['money']);
    num sum(String k) => money.fold<num>(0, (a, m) => a + (num.tryParse('${m[k] ?? 0}') ?? 0));
    final stock = jsonList(d['stock']);
    final batches = jsonList(d['batches']);
    final sites = jsonList(d['sites']);
    final expenses = jsonList(d['expenses']);
    final ro = widget.producerId != null;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 40),
        children: [
          Text(s.t(ro ? 'pmg_introStaff' : 'pmg_intro'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<String>(
                    segments: [
                      for (final p in const ['month', 'quarter', 'year']) ButtonSegment(value: p, label: Text(s.t('pmg_p_$p'))),
                    ],
                    selected: {_period},
                    onSelectionChanged: (v) {
                      setState(() => (_period = v.first, _d = null));
                      unawaited(_load());
                    },
                  ),
                ),
              ),
              IconButton(key: const Key('pmg-pdf'), tooltip: s.t('pmg_pdf'), onPressed: _pdf, icon: const Icon(Icons.picture_as_pdf_outlined)),
            ],
          ),
          SectionTitle(s.t('pmg_money')),
          KpiGrid(
            items: [
              Kpi(id: 'pmg-ic', label: s.t('pmg_incomeCorabeille'), value: _xof(sum('income_corabeille')), icon: Icons.storefront_outlined),
              Kpi(id: 'pmg-io', label: s.t('pmg_incomeOther'), value: _xof(sum('income_other')), icon: Icons.point_of_sale_outlined),
              Kpi(id: 'pmg-ex', label: s.t('pmg_expenses'), value: _xof(sum('expenses')), icon: Icons.receipt_long_outlined),
              Kpi(id: 'pmg-pr', label: s.t('pmg_profit'), value: _xof(sum('profit')), icon: Icons.savings_outlined, urgent: sum('profit') < 0),
            ],
          ),
          if (money.length > 1)
            ListGroup(
              children: [
                for (final m in money)
                  CompactTile(
                    icon: Icons.calendar_month_outlined,
                    title: _monthLabel(context, '${m['month'] ?? ''}'),
                    subtitle: '${s.t('pmg_profit')} ${_xof(num.tryParse('${m['profit'] ?? 0}'))} · ${s.t('pmg_expenses')} ${_xof(num.tryParse('${m['expenses'] ?? 0}'))}',
                  ),
              ],
            ),
          Text(s.t('pmg_moneyNote'), style: Theme.of(context).textTheme.bodySmall),
          SectionTitle(s.t('pmg_stock')),
          if (stock.isEmpty) Text(s.t('pmg_stockEmpty')),
          for (final it in stock)
            Card(
              key: Key('pmg-stock-${it['item']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('${it['label'] ?? ''}', style: Theme.of(context).textTheme.titleSmall)),
                        Text(
                          s.t('pmg_onHand', {'q': _qty(it['on_hand']), 'u': s.t('pmg_u_${it['unit'] ?? 'autre'}')}),
                          style: TextStyle(fontWeight: FontWeight.w600, color: (num.tryParse('${it['on_hand']}') ?? 0) <= 0 ? Theme.of(context).colorScheme.error : null),
                        ),
                      ],
                    ),
                    Text(
                      s.t('pmg_stockLine', {'p': _qty(it['produced']), 'c': _qty(it['sold_corabeille']), 'o': _qty(it['sold_other']), 'l': _qty(it['lost'])}),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (_alerts?['${it['item']}']?['low'] == true) Text(s.t('pmg_alertLow'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    if (!ro)
                      Wrap(
                        spacing: 4,
                        children: [
                          for (final k in const ['vente_autre', 'perte', 'ajustement'])
                            TextButton(key: Key('pmg-move-$k-${it['item']}'), onPressed: _busy ? null : () => _move(it, k), child: Text(s.t('pmg_mv_$k'))),
                          if (_alerts != null)
                            TextButton.icon(
                              key: Key('pmg-alert-${it['item']}'),
                              onPressed: _busy ? null : () => _alert(it),
                              icon: const Icon(Icons.notifications_active_outlined, size: 18),
                              label: Text(
                                _alerts!['${it['item']}'] == null
                                    ? s.t('pmg_alertSet')
                                    : s.t('pmg_alertCurrent', {'q': _qty(_alerts!['${it['item']}']!['threshold']), 'u': s.t('pmg_u_${it['unit'] ?? 'autre'}')}),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          Text(s.t('pmg_stockNote'), style: Theme.of(context).textTheme.bodySmall),
          SectionTitle(s.t('pmg_production')),
          if (!ro)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const Key('pmg-batch'),
                onPressed: _busy
                    ? null
                    : () async {
                        final v = await showModalBottomSheet<Map<String, dynamic>>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => _BatchSheet(products: widget.products.where((p) => p['status'] == 'approved').toList(), sites: sites.where((x) => x['active'] != false).toList()),
                        );
                        if (v != null && mounted) await _save('producerBatchAdd', v);
                      },
                icon: const Icon(Icons.add),
                label: Text(s.t('pmg_addBatch')),
              ),
            ),
          for (final b in batches)
            CompactTile(
              icon: b['kind'] == 'fabrication' ? Icons.blender_outlined : Icons.agriculture_outlined,
              title: '${b['label'] ?? ''} · ${_qty(b['quantity'])} ${s.t('pmg_u_${b['unit'] ?? 'autre'}')}',
              subtitle: '${dateTime(context, DateTime.tryParse('${b['produced_on'] ?? ''}'), time: false)} · ${s.t('pmg_lot', {'c': '${b['lot_code'] ?? ''}'})}',
            ),
          SectionTitle(s.t('pmg_expensesTitle')),
          if (!ro)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const Key('pmg-expense'),
                onPressed: _busy
                    ? null
                    : () async {
                        final v = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => const _ExpenseSheet());
                        if (v != null && mounted) await _save('producerExpenseAdd', v);
                      },
                icon: const Icon(Icons.add),
                label: Text(s.t('pmg_addExpense')),
              ),
            ),
          for (final x in expenses)
            CompactTile(
              icon: Icons.receipt_outlined,
              title: '${x['label'] ?? ''} · ${_xof(num.tryParse('${x['amount_xof'] ?? 0}'))}',
              subtitle:
                  '${dateTime(context, DateTime.tryParse('${x['spent_on'] ?? ''}'), time: false)} · ${s.t('pmg_ex_${x['category'] ?? 'autre'}')}${x['cancelled_at'] != null ? ' · ${s.t('pmg_cancelled')}' : ''}',
              trailing: x['cancelled_at'] == null && !ro ? TextButton(onPressed: _busy ? null : () => _save('producerExpenseCancel', {'id': x['id']}), child: Text(s.t('cancel'))) : null,
            ),
          SectionTitle(s.t('pmg_sites')),
          for (final x in sites)
            CompactTile(
              icon: Icons.place_outlined,
              title: '${s.t('pmg_site_${x['kind'] ?? 'autre'}')} · ${x['name'] ?? ''}${x['area_m2'] != null ? ' · ${_qty(x['area_m2'])} m²' : ''}',
              subtitle: x['active'] == false ? s.t('pmg_archived') : null,
              trailing: ro
                  ? null
                  : TextButton(
                      onPressed: _busy ? null : () => _save('producerSiteSave', {'id': x['id'], 'active': x['active'] == false}),
                      child: Text(s.t(x['active'] == false ? 'pmg_restore' : 'pmg_archive')),
                    ),
            ),
          if (!ro)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('pmg-site'),
                onPressed: _busy
                    ? null
                    : () async {
                        final v = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => const _SiteSheet());
                        if (v != null && mounted) await _save('producerSiteSave', v);
                      },
                icon: const Icon(Icons.add_location_alt_outlined),
                label: Text(s.t('pmg_addSite')),
              ),
            ),
        ],
      ),
    );
  }
}

/// Relevé de gestion de la période en PDF (entrées, dépenses, bénéfice par mois).
Future<Uint8List> buildMoneyPdf(S s, {required String from, required String to, required List<(String, Map<String, dynamic>)> months, (pw.Font, pw.Font)? fonts}) async {
  final f = fonts ?? (pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf')), pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')));
  num v(Map<String, dynamic> m, String k) => num.tryParse('${m[k] ?? 0}') ?? 0;
  num total(String k) => months.fold<num>(0, (a, m) => a + v(m.$2, k));
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: f.$1, bold: f.$2),
    title: s.t('pmg_pdfTitle'),
    author: 'CORABEILLE',
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (_) => [
        pw.Container(height: 5, color: PdfColor.fromInt(0xFFD4AF37)),
        pw.SizedBox(height: 10),
        pw.Text('CORABEILLE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)),
        pw.Text(s.t('pmg_pdfTitle'), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
        pw.Text(s.t('pmg_pdfPeriod', {'f': from, 't': to}), style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 14),
        pw.TableHelper.fromTextArray(
          headers: [s.t('pmg_month'), s.t('pmg_incomeCorabeille'), s.t('pmg_incomeOther'), s.t('pmg_expenses'), s.t('pmg_profit')],
          data: [
            for (final m in months) [m.$1, _xof(v(m.$2, 'income_corabeille')), _xof(v(m.$2, 'income_other')), _xof(v(m.$2, 'expenses')), _xof(v(m.$2, 'profit'))],
            [s.t('pmg_total'), _xof(total('income_corabeille')), _xof(total('income_other')), _xof(total('expenses')), _xof(total('profit'))],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignments: {for (var i = 1; i < 5; i++) i: pw.Alignment.centerRight},
        ),
        pw.SizedBox(height: 10),
        pw.Text(s.t('pmg_moneyNote'), style: const pw.TextStyle(fontSize: 8)),
      ],
    ),
  );
  return doc.save();
}

class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.label, required this.kind});
  final String label;
  final String kind;
  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  final _q = TextEditingController();
  final _a = TextEditingController();
  @override
  void dispose() {
    _q.dispose();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final q = num.tryParse(_q.text.trim().replaceAll(',', '.'));
    final a = int.tryParse(_a.text.trim());
    final ok = q != null && q != 0 && (widget.kind == 'ajustement' || q > 0) && (widget.kind != 'vente_autre' || (a != null && a >= 0));
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${s.t('pmg_mv_${widget.kind}')} · ${widget.label}', style: Theme.of(context).textTheme.titleMedium),
          TextField(
            key: const Key('pmg-mv-qty'),
            controller: _q,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t(widget.kind == 'ajustement' ? 'pmg_adjustQty' : 'pmg_quantity')),
          ),
          if (widget.kind == 'vente_autre')
            TextField(
              key: const Key('pmg-mv-amount'),
              controller: _a,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('pmg_amount')),
            ),
          const SizedBox(height: 12),
          FilledButton(key: const Key('pmg-mv-ok'), onPressed: ok ? () => Navigator.pop(context, {'quantity': q, if (widget.kind == 'vente_autre') 'amount_xof': a}) : null, child: Text(s.t('save'))),
        ],
      ),
    );
  }
}

class _BatchSheet extends StatefulWidget {
  const _BatchSheet({required this.products, required this.sites});
  final List<Map<String, dynamic>> products;
  final List<Map<String, dynamic>> sites;
  @override
  State<_BatchSheet> createState() => _BatchSheetState();
}

class _BatchSheetState extends State<_BatchSheet> {
  String _kind = 'recolte';
  String? _product;
  String? _site;
  String _unit = 'kg';
  DateTime _date = DateTime.now();
  final _label = TextEditingController();
  final _qty = TextEditingController();
  @override
  void dispose() {
    _label.dispose();
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final q = num.tryParse(_qty.text.trim().replaceAll(',', '.'));
    final prod = widget.products.where((p) => '${p['product_id']}' == _product).firstOrNull;
    final label = prod != null ? '${jsonMap(prod['product'])['name'] ?? ''}' : _label.text.trim();
    final ok = q != null && q > 0 && label.length >= 2;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('pmg_addBatch'), style: Theme.of(context).textTheme.titleMedium),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'recolte', label: Text(s.t('pmg_recolte'))),
                ButtonSegment(value: 'fabrication', label: Text(s.t('pmg_fabrication'))),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _product,
              decoration: InputDecoration(labelText: s.t('pmg_productField')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(s.t('pmg_otherProduct'))),
                for (final p in widget.products) DropdownMenuItem<String?>(value: '${p['product_id']}', child: Text('${jsonMap(p['product'])['name'] ?? ''}')),
              ],
              onChanged: (v) => setState(() => _product = v),
            ),
            if (_product == null)
              TextField(
                key: const Key('pmg-batch-label'),
                controller: _label,
                maxLength: 120,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: s.t('pmg_label')),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('pmg-batch-qty'),
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: s.t('pmg_quantity')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _unit,
                    decoration: InputDecoration(labelText: s.t('pmg_unit')),
                    items: [for (final u in kUnits) DropdownMenuItem(value: u, child: Text(s.t('pmg_u_$u')))],
                    onChanged: (v) => setState(() => _unit = v ?? _unit),
                  ),
                ),
              ],
            ),
            if (widget.sites.isNotEmpty)
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _site,
                decoration: InputDecoration(labelText: s.t('pmg_site')),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('—')),
                  for (final x in widget.sites) DropdownMenuItem<String?>(value: '${x['id']}', child: Text('${x['name'] ?? ''}')),
                ],
                onChanged: (v) => setState(() => _site = v),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(dateTime(context, _date, time: false)),
              onTap: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDate: _date);
                if (d != null) setState(() => _date = d);
              },
            ),
            FilledButton(
              key: const Key('pmg-batch-ok'),
              onPressed: ok
                  ? () => Navigator.pop(context, {'kind': _kind, 'label': label, 'quantity': q, 'unit': _unit, 'produced_on': _iso(_date), 'product_id': ?_product, 'site_id': ?_site})
                  : null,
              child: Text(s.t('pmg_addBatch')),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet();
  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  String _cat = 'semences';
  DateTime _date = DateTime.now();
  final _label = TextEditingController();
  final _amount = TextEditingController();
  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final a = int.tryParse(_amount.text.trim());
    final ok = a != null && a >= 1 && _label.text.trim().length >= 2;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('pmg_addExpense'), style: Theme.of(context).textTheme.titleMedium),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _cat,
            decoration: InputDecoration(labelText: s.t('pmg_category')),
            items: [for (final k in kExpenseKinds) DropdownMenuItem(value: k, child: Text(s.t('pmg_ex_$k')))],
            onChanged: (v) => setState(() => _cat = v ?? _cat),
          ),
          TextField(
            key: const Key('pmg-ex-label'),
            controller: _label,
            maxLength: 120,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('pmg_label')),
          ),
          TextField(
            key: const Key('pmg-ex-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('pmg_amount')),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(dateTime(context, _date, time: false)),
            onTap: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDate: _date);
              if (d != null) setState(() => _date = d);
            },
          ),
          FilledButton(
            key: const Key('pmg-ex-ok'),
            onPressed: ok ? () => Navigator.pop(context, {'category': _cat, 'label': _label.text.trim(), 'amount_xof': a, 'spent_on': _iso(_date)}) : null,
            child: Text(s.t('pmg_addExpense')),
          ),
        ],
      ),
    );
  }
}

class _SiteSheet extends StatefulWidget {
  const _SiteSheet();
  @override
  State<_SiteSheet> createState() => _SiteSheetState();
}

class _SiteSheetState extends State<_SiteSheet> {
  String _kind = 'parcelle';
  final _name = TextEditingController();
  final _area = TextEditingController();
  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final area = num.tryParse(_area.text.trim().replaceAll(',', '.'));
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('pmg_addSite'), style: Theme.of(context).textTheme.titleMedium),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.t('pmg_siteKind')),
            items: [for (final k in kSiteKinds) DropdownMenuItem(value: k, child: Text(s.t('pmg_site_$k')))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          TextField(
            key: const Key('pmg-site-name'),
            controller: _name,
            maxLength: 80,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('pmg_siteName')),
          ),
          TextField(
            controller: _area,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('pmg_area')),
          ),
          FilledButton(
            key: const Key('pmg-site-ok'),
            onPressed: _name.text.trim().length >= 2 ? () => Navigator.pop(context, {'kind': _kind, 'name': _name.text.trim(), if (area != null && area > 0) 'area_m2': area}) : null,
            child: Text(s.t('pmg_addSite')),
          ),
        ],
      ),
    );
  }
}

// ── Statistiques ──────────────────────────────────────────────────────────────────────────

class ProducerStatsPart extends StatefulWidget {
  const ProducerStatsPart({super.key, this.producerId});
  final String? producerId;
  @override
  State<ProducerStatsPart> createState() => _ProducerStatsPartState();
}

class _ProducerStatsPartState extends State<ProducerStatsPart> {
  int _months = 6;
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month - (_months - 1), 1);
    try {
      final api = AppScope.of(context).api;
      final pid = widget.producerId;
      final d = jsonMap(
        await (pid == null
            ? api.fn('producerStats', {'from': _iso(from), 'to': _iso(now)})
            : api.fn('producerGestionStaff', {'producer_id': pid, 'part': 'stats', 'from': _iso(from), 'to': _iso(now)})),
      );
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (d == null) return const Center(child: CircularProgressIndicator());
    final months = jsonList(d['months']);
    final totals = jsonMap(d['totals']);
    final rating = jsonMap(d['rating']);
    final pickups = jsonMap(d['pickups']);
    final top = jsonList(d['top']);
    final max = months.fold<num>(1, (a, m) {
      final v = (num.tryParse('${m['corabeille_xof'] ?? 0}') ?? 0) + (num.tryParse('${m['other_xof'] ?? 0}') ?? 0);
      return v > a ? v : a;
    });
    final gold = Theme.of(context).colorScheme.primary;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 40),
      children: [
        SegmentedButton<int>(
          segments: [
            for (final n in const [3, 6, 12]) ButtonSegment(value: n, label: Text(s.t('pmg_nMonths', {'n': '$n'}))),
          ],
          selected: {_months},
          onSelectionChanged: (v) {
            setState(() => (_months = v.first, _d = null));
            unawaited(_load());
          },
        ),
        const SizedBox(height: 8),
        KpiGrid(
          items: [
            Kpi(id: 'pst-c', label: s.t('pmg_statCorabeille'), value: _xof(num.tryParse('${totals['corabeille_xof'] ?? 0}')), icon: Icons.storefront_outlined),
            Kpi(id: 'pst-o', label: s.t('pmg_incomeOther'), value: _xof(num.tryParse('${totals['other_xof'] ?? 0}')), icon: Icons.point_of_sale_outlined),
            Kpi(id: 'pst-r', label: s.t('pmg_rating'), value: rating['average'] != null ? '${rating['average']} / 5' : '—', icon: Icons.star_outline),
            Kpi(id: 'pst-p', label: s.t('pmg_pickups'), value: '${pickups['collected'] ?? 0}', icon: Icons.local_shipping_outlined),
          ],
        ),
        Text(
          [
            s.t('pmg_units', {'n': '${totals['qty'] ?? 0}'}),
            s.t('pmg_reviews', {'n': '${rating['count'] ?? 0}'}),
            if (pickups['prep_minutes'] != null) s.t('pmg_prep', {'m': '${pickups['prep_minutes']}'}),
          ].join(' · '),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        SectionTitle(s.t('pmg_byMonth')),
        SizedBox(
          height: 160,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final m in months)
                Expanded(
                  child: Tooltip(
                    message: '${_monthLabel(context, '${m['month']}')} : ${_xof(num.tryParse('${m['corabeille_xof'] ?? 0}'))} + ${_xof(num.tryParse('${m['other_xof'] ?? 0}'))}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(height: 120 * ((num.tryParse('${m['other_xof'] ?? 0}') ?? 0) / max), color: gold.withValues(alpha: 0.35)),
                          Container(height: 120 * ((num.tryParse('${m['corabeille_xof'] ?? 0}') ?? 0) / max), color: gold),
                          const SizedBox(height: 4),
                          Text(_monthLabel(context, '${m['month']}'), style: const TextStyle(fontSize: 10), overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ListGroup(
          children: [
            for (final m in months)
              CompactTile(
                icon: Icons.calendar_month_outlined,
                title: _monthLabel(context, '${m['month']}'),
                subtitle:
                    '${_xof(num.tryParse('${m['corabeille_xof'] ?? 0}'))} + ${_xof(num.tryParse('${m['other_xof'] ?? 0}'))} · ${s.t('pmg_units', {'n': '${m['qty'] ?? 0}'})}${m['rating'] != null ? ' · ${m['rating']}/5' : ''}',
              ),
          ],
        ),
        SectionTitle(s.t('pmg_top')),
        if (top.isEmpty) Text(s.t('pmg_noSales')),
        for (final (i, p) in top.indexed)
          CompactTile(
            icon: Icons.emoji_events_outlined,
            title: '${i + 1}. ${p['name'] ?? s.t('pmg_product')}',
            subtitle: '${s.t('pmg_units', {'n': '${p['qty'] ?? 0}'})} · ${_xof(num.tryParse('${p['net_xof'] ?? 0}'))}',
          ),
      ],
    );
  }
}

// ── Historique ────────────────────────────────────────────────────────────────────────────

class ProducerHistoryPart extends StatefulWidget {
  const ProducerHistoryPart({super.key, this.producerId});
  final String? producerId;
  @override
  State<ProducerHistoryPart> createState() => _ProducerHistoryPartState();
}

class _ProducerHistoryPartState extends State<ProducerHistoryPart> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month - 3, DateTime.now().day);
  DateTime _to = DateTime.now();
  String _group = 'all';
  final _q = TextEditingController();
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = AppScope.of(context).api;
      final pid = widget.producerId;
      final d = jsonMap(
        await (pid == null
            ? api.fn('producerHistory', {'from': _iso(_from), 'to': _iso(_to)})
            : api.fn('producerGestionStaff', {'producer_id': pid, 'part': 'history', 'from': _iso(_from), 'to': _iso(_to)})),
      );
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pick(bool from) async {
    final d = await showDatePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now(), initialDate: from ? _from : _to);
    if (d == null) return;
    setState(() {
      if (from) {
        _from = d.isAfter(_to) ? _to : d;
      } else {
        _to = d.isBefore(_from) ? _from : d;
      }
      _d = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final q = _q.text.trim().toLowerCase();
    final rows = jsonList(d?['rows']).where((r) {
      final g = '${r['group'] ?? ''}';
      if (_group != 'all' && g != _group) return false;
      return q.isEmpty || historyText(s, r).toLowerCase().contains(q);
    }).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 40),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(onPressed: () => _pick(true), icon: const Icon(Icons.event), label: Text('${s.t('pmg_from')} ${dateTime(context, _from, time: false)}')),
            OutlinedButton.icon(onPressed: () => _pick(false), icon: const Icon(Icons.event), label: Text('${s.t('pmg_to')} ${dateTime(context, _to, time: false)}')),
          ],
        ),
        TextField(
          key: const Key('pmg-h-search'),
          controller: _q,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: s.t('pmg_search'), prefixIcon: const Icon(Icons.search)),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final g in ['all', ...kHistoryGroups.keys])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(key: Key('pmg-h-$g'), selected: _group == g, label: Text(s.t('pmg_g_$g')), onSelected: (_) => setState(() => _group = g)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (_error != null)
          ErrorState(_error!, onRetry: _load)
        else if (d == null)
          const Center(
            child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
          )
        else ...[
          if (d['truncated'] == true) Text(s.t('pmg_truncated'), style: Theme.of(context).textTheme.bodySmall),
          if (rows.isEmpty) EmptyState(s.t('pmg_hEmpty'), icon: Icons.history),
          for (final r in rows) CompactTile(icon: Icons.history, title: historyText(s, r), subtitle: dateTime(context, DateTime.tryParse('${r['at'] ?? ''}'))),
        ],
      ],
    );
  }
}
