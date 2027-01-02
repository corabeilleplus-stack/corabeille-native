// Produits et stock dans l'application (propriétaire, 09/12/2026 : espace équipe natif rôle par
// rôle, après Commandes et Préparation). Mêmes fonctions et mêmes règles que /admin/boutique et
// /admin/tracabilite du site : staffStockOverview, productStockHistory, listLots, getLot,
// adjustStock (produit sans code : quantité + motif, journalisé), recallLot (rappel d'un lot,
// clients et équipe prévenus par le serveur). Boutique et administration ; le serveur et la base
// refont le contrôle à chaque appel.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/media_field.dart';
import '../core/json.dart';
import '../core/identity.dart';
import '../ui/dashboard.dart';
import '../ui/sectioned_list.dart';
import 'label_sheet.dart';

const kStockRoles = {'admin', 'shop_manager'};

bool isLow(Map<String, dynamic> p) => asInt(p['stock']) <= asInt(p['threshold']);

class StockListScreen extends StatefulWidget {
  const StockListScreen({super.key});
  @override
  State<StockListScreen> createState() => _StockListScreenState();
}

class _StockListScreenState extends State<StockListScreen> {
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _started = false;
  bool _lowOnly = false;
  String _q = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await AppScope.of(context).api.fn('staffStockOverview');
      if (mounted) setState(() => _items = jsonList(d));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final all = _items;
    final q = _q.trim().toLowerCase();
    final shown = all
        ?.where((p) => !_lowOnly || isLow(p))
        .where((p) =>
            q.isEmpty ||
            '${p['name']}'.toLowerCase().contains(q) ||
            '${p['sku'] ?? ''}'.toLowerCase().contains(q))
        .toList();
    final lowCount = all?.where(isLow).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('stk_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : shown == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  TextField(
                    key: const Key('stk-search'),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: s.t('stk_search'),
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        key: const Key('stk-low'),
                        label: Text(s.t('stk_lowOnly', {'n': '$lowCount'})),
                        selected: _lowOnly,
                        onSelected: (v) => setState(() => _lowOnly = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (shown.isEmpty) EmptyState(s.t('stk_empty'), icon: Icons.inventory_2_outlined),
                  AdaptiveListGroup(children: [for (final p in shown)
                    ListTile(
                        key: Key('stk-${p['id']}'),
                        leading: SizedBox(
                          width: 48,
                          height: 48,
                          child: '${p['image'] ?? ''}'.startsWith('https://')
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(Radii.s),
                                  child: NetImage('${p['image']}'),
                                )
                              : const Icon(Icons.inventory_2_outlined),
                        ),
                        title: Text('${p['name']}'),
                        subtitle: Text([
                          if ('${p['sku'] ?? ''}'.isNotEmpty) '${p['sku']}',
                          if (p['tracked'] == true) s.t('stk_tracked'),
                          if (p['published'] != true) s.t('stk_unpublished'),
                        ].join(' · ')),
                        trailing: _StockBadge(p),
                        onTap: () async {
                          await context.push('/equipe/stock/${p['id']}', extra: p);
                          if (mounted) unawaited(_load());
                        },
                      )]),
                ],
              ),
            ),
    );
  }
}

class _StockBadge extends StatelessWidget {
  const _StockBadge(this.p);
  final Map<String, dynamic> p;
  @override
  Widget build(BuildContext context) {
    final low = isLow(p);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: toneColor(context, low ? Tone.bad : Tone.ok),
        borderRadius: BorderRadius.circular(Radii.s),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          '${asInt(p['stock'])}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: low ? Status.danger(context) : Status.success(context),
          ),
        ),
      ),
    );
  }
}

class StockDetailScreen extends StatefulWidget {
  const StockDetailScreen({super.key, required this.productId, this.product});
  final String productId;
  final Map<String, dynamic>? product;
  @override
  State<StockDetailScreen> createState() => _StockDetailScreenState();
}

class _StockDetailScreenState extends State<StockDetailScreen> {
  Map<String, dynamic>? _p;
  Map<String, dynamic>? _history;
  List<Map<String, dynamic>>? _lots;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _p = widget.product;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final results = await Future.wait([
        api.fn('staffStockOverview'),
        api.fn('productStockHistory', {'product_id': widget.productId}),
        api.fn('listLots', {'product_id': widget.productId}),
      ]);
      if (!mounted) return;
      setState(() {
        _p = jsonList(results[0]).where((x) => x['id'] == widget.productId).firstOrNull ?? _p;
        _history = jsonMap(results[1]);
        _lots = jsonList(results[2]);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _adjust() async {
    final s = S.of(context);
    final r = await showDialog<(int, String)>(context: context, builder: (_) => const _AdjustDialog());
    if (r == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('adjustStock', {
        'product_id': widget.productId,
        'delta': r.$1,
        'note': r.$2,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('stk_adjusted'))));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = _p;
    return Scaffold(
      appBar: AppBar(title: Text('${p?['name'] ?? s.t('stk_title')}')),
      body: _error != null && _history == null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : _history == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final p = _p ?? const <String, dynamic>{};
    final tracked = p['tracked'] == true;
    final moves = jsonList(_history?['movements']);
    final sales = jsonList(_history?['sales']);
    final lots = _lots ?? const [];
    return SectionedList(
      splitOnTitles: true,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('stk_inStock'), style: t.bodySmall),
                  Text(
                    '${asInt(p['stock'])}',
                    key: const Key('stk-count'),
                    style: t.displaySmall?.copyWith(
                      color: isLow(p) ? Status.danger(context) : null,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(s.t('stk_threshold', {'n': '${asInt(p['threshold'])}'}), style: t.bodySmall),
                ],
              ),
            ),
            if (!tracked)
              FilledButton.icon(
                key: const Key('stk-adjust'),
                onPressed: _adjust,
                icon: const Icon(Icons.tune),
                label: Text(s.t('stk_adjust')),
              ),
          ],
        ),
        if (tracked)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(s.t('stk_trackedNote'), style: t.bodySmall),
          ),
        const SizedBox(height: 20),
        ProductPhotosEditor(
          productId: widget.productId,
          images: [for (final x in (p['images'] as List?) ?? const []) '$x'],
          onSaved: _load,
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: Text(s.t('stk_lots'), style: t.titleMedium)),
            TextButton.icon(
              key: const Key('stk-new-lot'),
              onPressed: () async {
                final v = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const _LotSheet(),
                );
                if (v == null || !context.mounted) return;
                final messenger = ScaffoldMessenger.of(context);
                if (!await confirmIdentity(context) || !context.mounted) return;
                try {
                  final r = jsonMap(
                    await AppScope.of(context).api.fn('registerLot', {'product_id': widget.productId, ...v}),
                  );
                  messenger.showSnackBar(
                    SnackBar(content: Text(s.t('stk_lotDone', {'code': '${r['code'] ?? ''}'}))),
                  );
                  await _load();
                } catch (e) {
                  if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
                }
              },
              icon: const Icon(Icons.add),
              label: Text(s.t('stk_newLot')),
            ),
          ],
        ),
        if (lots.isEmpty) Text(s.t('stk_noLots')),
        for (final l in lots)
          ListTile(
            key: Key('lot-${l['code']}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              l['status'] == 'recalled' ? Icons.report : Icons.layers_outlined,
              color: l['status'] == 'recalled' ? Status.danger(context) : Brand.gold,
            ),
            title: Text('${l['code']}'),
            subtitle: Text([
              if (l['status'] == 'recalled') s.t('stk_recalled'),
              if ('${l['best_before'] ?? ''}'.isNotEmpty)
                '${s.t('verifyBestBefore')} ${dateTime(context, DateTime.tryParse('${l['best_before']}'), time: false)}',
              if (asInt(l['quantity']) > 0) '${asInt(l['quantity'])} ${l['unit_label'] ?? ''}'.trim(),
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await context.push('/equipe/lot/${l['id']}');
              if (mounted) unawaited(_load());
            },
          ),
        const SizedBox(height: 20),
        Text(s.t('stk_history'), style: t.titleMedium),
        if (moves.isEmpty && sales.isEmpty) Text(s.t('stk_noHistory')),
        for (final m in moves)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Text(
              asInt(m['delta']) > 0 ? '+${asInt(m['delta'])}' : '${asInt(m['delta'])}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: asInt(m['delta']) < 0 ? Status.danger(context) : Status.success(context),
              ),
            ),
            title: Text('${m['note'] ?? m['reason'] ?? ''}'),
            subtitle: Text(dateTime(context, DateTime.tryParse('${m['created_at'] ?? ''}'))),
            trailing: m['stock_after'] == null ? null : Text('→ ${asInt(m['stock_after'])}'),
          ),
        for (final x in sales)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Text('−${asInt(x['quantity'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
            title: Text(s.t('stk_sale', {'order': '${x['order_number'] ?? ''}'})),
            subtitle: Text(dateTime(context, DateTime.tryParse('${x['created_at'] ?? ''}'))),
          ),
      ],
    );
  }
}

class _AdjustDialog extends StatefulWidget {
  const _AdjustDialog();
  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  bool _remove = false;
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  void _ok() {
    final s = S.of(context);
    final n = int.tryParse(_qty.text.trim());
    if (n == null || n <= 0 || n > 5000) {
      setState(() => _error = s.t('stk_qtyRule'));
      return;
    }
    if (_note.text.trim().length < 3) {
      setState(() => _error = s.t('stk_noteRule'));
      return;
    }
    Navigator.pop(context, (_remove ? -n : n, _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('stk_adjust')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(s.t('stk_add')), icon: const Icon(Icons.add)),
              ButtonSegment(value: true, label: Text(s.t('stk_remove')), icon: const Icon(Icons.remove)),
            ],
            selected: {_remove},
            onSelectionChanged: (v) => setState(() => _remove = v.first),
          ),
          TextField(
            key: const Key('stk-qty'),
            controller: _qty,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('stk_qty')),
          ),
          TextField(
            key: const Key('stk-note'),
            controller: _note,
            maxLength: 200,
            decoration: InputDecoration(labelText: s.t('stk_note')),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('stk-adjust-ok'), onPressed: _ok, child: Text(s.t('confirm'))),
      ],
    );
  }
}

class LotScreen extends StatefulWidget {
  const LotScreen({super.key, required this.lotId});
  final String lotId;
  @override
  State<LotScreen> createState() => _LotScreenState();
}

class _LotScreenState extends State<LotScreen> {
  Map<String, dynamic>? _d;
  bool _sending = false;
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
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('getLot', {'id': widget.lotId}));
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _recall() async {
    final text = await showDialog<String>(context: context, builder: (_) => const _RecallDialog());
    if (text == null || text.length < 5 || !mounted) return;
    await _sendRecall(text);
  }

  Future<void> _sendRecall(String reason) async {
    final s = S.of(context);
    setState(() => _sending = true);
    try {
      await AppScope.of(context).api.fn('recallLot', {'id': widget.lotId, 'reason': reason});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('stk_recallDone'))));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final lot = jsonMap(d?['lot']);
    return Scaffold(
      appBar: AppBar(title: Text(lot['code'] == null ? s.t('stk_lots') : '${lot['code']}')),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : _body(context, lot, jsonList(d['units'])),
    );
  }

  Widget _body(BuildContext context, Map<String, dynamic> lot, List<Map<String, dynamic>> units) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final counts = <String, int>{};
    for (final u in units) {
      counts['${u['status']}'] = (counts['${u['status']}'] ?? 0) + 1;
    }
    final recalled = lot['status'] == 'recalled';
    // Rappel fait à la miellerie : clients pas encore prévenus.
    final untold = recalled && lot.containsKey('recall_completed_at') && lot['recall_completed_at'] == null;
    String? date(String k) {
      final v = DateTime.tryParse('${lot[k] ?? ''}');
      return v == null ? null : dateTime(context, v, time: false);
    }

    final rows = <(String, String?)>[
      (s.t('verifyProduct'), '${jsonMap(lot['products'])['name'] ?? ''}'),
      (s.t('verifyOrigin'), [lot['apiary'], lot['region']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
      (s.t('verifyHarvest'), date('harvest_date')),
      (s.t('verifyPackaged'), date('packaged_date')),
      (s.t('verifyBestBefore'), date('best_before')),
    ];
    return SectionedList(
      splitOnTitles: true,
      children: [
        if (recalled)
          Card(
            color: toneColor(context, Tone.bad),
            child: ListTile(
              leading: Icon(Icons.report, color: Status.danger(context)),
              title: Text(s.t('stk_recalled')),
              subtitle: Text('${lot['recall_reason'] ?? ''}'),
            ),
          ),
        for (final (label, value) in rows)
          if (value != null && value.isNotEmpty)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(label, style: t.bodySmall?.copyWith(color: goldText(context))),
              subtitle: Text(value, style: t.bodyLarge),
            ),
        const SizedBox(height: 12),
        if (units.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('stk-labels'),
              icon: const Icon(Icons.qr_code_2),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LabelSheetScreen(lot: lot, units: units))),
              label: Text(s.t('lbs_open')),
            ),
          ),
        if (units.isNotEmpty) ...[
          Text(s.t('stk_units', {'n': '${units.length}'}), style: t.titleMedium),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in counts.entries)
                Chip(label: Text('${s.has('stk_u_${e.key}') ? s.t('stk_u_${e.key}') : e.key} : ${e.value}')),
            ],
          ),
        ],
        const SizedBox(height: 16),
        // Prix de revient par unité (0185) : à chaque vente, ce montant va dans la caisse
        // Réapprovisionnement. Saisi par l'équipe ; rien n'est pré-rempli.
        LotCostCard(
          lotId: widget.lotId,
          current: lot['unit_cost_xof'] == null ? null : asInt(lot['unit_cost_xof']),
          onSaved: _load,
        ),
        const SizedBox(height: 24),
        if (untold) ...[
          Text(s.t('stk_untold')),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('lot-tell'),
            onPressed: _sending ? null : () => _sendRecall('${lot['recall_reason']}'),
            icon: const Icon(Icons.campaign_outlined),
            label: Text(s.t('stk_tell')),
          ),
        ],
        if (!recalled)
          OutlinedButton.icon(
            key: const Key('lot-recall'),
            style: OutlinedButton.styleFrom(foregroundColor: Status.danger(context)),
            onPressed: _sending ? null : _recall,
            icon: const Icon(Icons.report_outlined),
            label: Text(s.t('stk_recall')),
          ),
      ],
    );
  }
}

class _RecallDialog extends StatefulWidget {
  const _RecallDialog();
  @override
  State<_RecallDialog> createState() => _RecallDialogState();
}

class _RecallDialogState extends State<_RecallDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('stk_recallTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(s.t('stk_recallWarn')),
          TextField(
            key: const Key('lot-reason'),
            controller: _reason,
            maxLines: 3,
            maxLength: 2000,
            decoration: InputDecoration(labelText: s.t('stk_recallReason')),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('lot-recall-ok'),
          style: FilledButton.styleFrom(backgroundColor: Status.dangerFill),
          onPressed: () => Navigator.pop(context, _reason.text.trim()),
          child: Text(s.t('stk_recall')),
        ),
      ],
    );
  }
}

/// Nouveau lot (mêmes champs que /admin/tracabilite) : quantité d'unités étiquetées, origine,
/// rucher du carnet ou texte libre, dates, notes. Les codes des unités sont créés par le serveur.
class _LotSheet extends StatefulWidget {
  const _LotSheet();
  @override
  State<_LotSheet> createState() => _LotSheetState();
}

class _LotSheetState extends State<_LotSheet> {
  final _qty = TextEditingController();
  final _apiary = TextEditingController();
  final _region = TextEditingController();
  final _unit = TextEditingController();
  final _public = TextEditingController();
  final _internal = TextEditingController();
  String _origin = 'harvest';
  String? _apiaryId;
  List<Map<String, dynamic>> _apiaries = const [];
  DateTime? _harvest;
  DateTime? _packaged;
  DateTime? _best;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AppScope.of(context).api.fn('apiariesForLots').then((r) {
      if (mounted) setState(() => _apiaries = jsonList(r));
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final c in [_qty, _apiary, _region, _unit, _public, _internal]) {
      c.dispose();
    }
    super.dispose();
  }

  String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _date(String label, DateTime? v, void Function(DateTime) set) => OutlinedButton(
    onPressed: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: v ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 3650)),
      );
      if (d != null) setState(() => set(d));
    },
    child: Text(v == null ? label : '$label : ${dateTime(context, v, time: false)}'),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final qty = int.tryParse(_qty.text.trim());
    final ok = qty != null && qty >= 1 && qty <= 5000;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('stk_newLot'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('lot-qty'),
              controller: _qty,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('lot_qty'), helperText: s.t('lot_qtyHelp')),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                for (final o in const ['harvest', 'fabrication', 'purchase'])
                  ButtonSegment(value: o, label: Text(s.t('lot_o_$o'))),
              ],
              selected: {_origin},
              onSelectionChanged: (v) => setState(() => _origin = v.first),
            ),
            const SizedBox(height: 8),
            if (_apiaries.isNotEmpty)
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _apiaryId,
                decoration: InputDecoration(labelText: s.t('lot_apiaryBook')),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(s.t('lot_apiaryNone'))),
                  for (final a in _apiaries)
                    DropdownMenuItem<String?>(
                      value: '${a['id']}',
                      child: Text('${a['name'] ?? ''}${'${a['commune'] ?? ''}'.isEmpty ? '' : ' (${a['commune']})'}'),
                    ),
                ],
                onChanged: (v) => setState(() => _apiaryId = v),
              ),
            TextField(controller: _apiary, maxLength: 200, decoration: InputDecoration(labelText: s.t('lot_apiary'))),
            TextField(controller: _region, maxLength: 200, decoration: InputDecoration(labelText: s.t('lot_region'))),
            TextField(controller: _unit, maxLength: 60, decoration: InputDecoration(labelText: s.t('lot_unit'))),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _date(s.t('lot_harvest'), _harvest, (d) => _harvest = d),
                _date(s.t('lot_packaged'), _packaged, (d) => _packaged = d),
                _date(s.t('lot_best'), _best, (d) => _best = d),
              ],
            ),
            const SizedBox(height: 8),
            TextField(controller: _public, maxLines: 2, maxLength: 2000, decoration: InputDecoration(labelText: s.t('lot_public'))),
            TextField(controller: _internal, maxLines: 2, maxLength: 5000, decoration: InputDecoration(labelText: s.t('lot_internal'))),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('lot-save'),
              onPressed: !ok
                  ? null
                  : () => Navigator.pop(context, {
                      'quantity': qty,
                      'origin': _origin,
                      if (_apiaryId != null) 'apiary_id': _apiaryId,
                      if (_apiary.text.trim().isNotEmpty) 'apiary': _apiary.text.trim(),
                      if (_region.text.trim().isNotEmpty) 'region': _region.text.trim(),
                      if (_unit.text.trim().isNotEmpty) 'unit_label': _unit.text.trim(),
                      if (_harvest != null) 'harvest_date': _day(_harvest!),
                      if (_packaged != null) 'packaged_date': _day(_packaged!),
                      if (_best != null) 'best_before': _day(_best!),
                      if (_public.text.trim().isNotEmpty) 'public_note': _public.text.trim(),
                      if (_internal.text.trim().isNotEmpty) 'internal_note': _internal.text.trim(),
                    }),
              child: Text(s.t('lot_create')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Prix de revient par unité d'un lot (même fonction que le site : lotCostSet).
class LotCostCard extends StatefulWidget {
  const LotCostCard({super.key, required this.lotId, required this.current, this.onSaved});
  final String lotId;
  final int? current;
  final Future<void> Function()? onSaved;

  /// Valeur saisie : vide (aucun prix) ou entier entre 1 et 100 000 000.
  static int? parse(String v) => int.tryParse(v.trim().replaceAll(' ', ''));
  static bool isValid(String v) {
    if (v.trim().isEmpty) return true;
    final n = parse(v);
    return n != null && n >= 1 && n <= 100000000;
  }

  @override
  State<LotCostCard> createState() => _LotCostCardState();
}

class _LotCostCardState extends State<LotCostCard> {
  late final TextEditingController _c = TextEditingController(text: widget.current?.toString() ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }


  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(
        context,
      ).api.fn('lotCostSet', {'id': widget.lotId, 'unit_cost_xof': _c.text.trim().isEmpty ? null : LotCostCard.parse(_c.text)});
      messenger.showSnackBar(SnackBar(content: Text(s.t('lotCost_saved'))));
      await widget.onSaved?.call();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('lotCost_failed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Card(
      key: const Key('lot-cost'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('lotCost_label'), style: t.titleSmall),
            const SizedBox(height: 4),
            Text(s.t('lotCost_help'), style: t.bodySmall),
            const SizedBox(height: 8),
            TextField(
              key: const Key('lot-cost-input'),
              controller: _c,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: s.t('lotCost_label'),
                errorText: LotCostCard.isValid(_c.text) ? null : s.t('lotCost_invalid'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  key: const Key('lot-cost-save'),
                  onPressed: _busy || !LotCostCard.isValid(_c.text) ? null : _save,
                  child: Text(s.t('lotCost_save')),
                ),
                if (widget.current != null)
                  Text(s.t('lotCost_current', {'amount': fcfa(context, widget.current)}), style: t.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
