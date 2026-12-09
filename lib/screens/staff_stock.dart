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
import 'staff_space.dart' show AdminOnly, openOnSite;

const kStockRoles = {'admin', 'shop_manager'};

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];
int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
bool isLow(Map<String, dynamic> p) => _int(p['stock']) <= _int(p['threshold']);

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
      if (mounted) setState(() => _items = _list(d));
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
                  for (final p in shown)
                    Card(
                      child: ListTile(
                        key: Key('stk-${p['id']}'),
                        leading: SizedBox(
                          width: 48,
                          height: 48,
                          child: '${p['image'] ?? ''}'.startsWith('https://')
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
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
                      ),
                    ),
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
        color: low ? const Color(0xFFFDECEA) : const Color(0xFFEAF6EC),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          '${_int(p['stock'])}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: low ? const Color(0xFFC62828) : const Color(0xFF2E7D32),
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
        _p = _list(results[0]).where((x) => x['id'] == widget.productId).firstOrNull ?? _p;
        _history = _map(results[1]);
        _lots = _list(results[2]);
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
    final moves = _list(_history?['movements']);
    final sales = _list(_history?['sales']);
    final lots = _lots ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('stk_inStock'), style: t.bodySmall),
                  Text(
                    '${_int(p['stock'])}',
                    key: const Key('stk-count'),
                    style: t.displaySmall?.copyWith(
                      color: isLow(p) ? const Color(0xFFC62828) : null,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(s.t('stk_threshold', {'n': '${_int(p['threshold'])}'}), style: t.bodySmall),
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
        Row(
          children: [
            Expanded(child: Text(s.t('stk_lots'), style: t.titleMedium)),
            AdminOnly(
              child: TextButton.icon(
                onPressed: () => openOnSite('/admin/tracabilite'),
                icon: const Icon(Icons.add),
                label: Text(s.t('stk_newLot')),
              ),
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
              color: l['status'] == 'recalled' ? const Color(0xFFC62828) : Brand.gold,
            ),
            title: Text('${l['code']}'),
            subtitle: Text([
              if (l['status'] == 'recalled') s.t('stk_recalled'),
              if ('${l['best_before'] ?? ''}'.isNotEmpty)
                '${s.t('verifyBestBefore')} ${dateTime(context, DateTime.tryParse('${l['best_before']}'), time: false)}',
              if (_int(l['quantity']) > 0) '${_int(l['quantity'])} ${l['unit_label'] ?? ''}'.trim(),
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
              _int(m['delta']) > 0 ? '+${_int(m['delta'])}' : '${_int(m['delta'])}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: _int(m['delta']) < 0 ? const Color(0xFFC62828) : const Color(0xFF2E7D32),
              ),
            ),
            title: Text('${m['note'] ?? m['reason'] ?? ''}'),
            subtitle: Text(dateTime(context, DateTime.tryParse('${m['created_at'] ?? ''}'))),
            trailing: m['stock_after'] == null ? null : Text('→ ${_int(m['stock_after'])}'),
          ),
        for (final x in sales)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Text('−${_int(x['quantity'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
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
      final d = _map(await AppScope.of(context).api.fn('getLot', {'id': widget.lotId}));
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _recall() async {
    final s = S.of(context);
    final text = await showDialog<String>(context: context, builder: (_) => const _RecallDialog());
    final ok = text != null && text.length >= 5;
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.fn('recallLot', {'id': widget.lotId, 'reason': text});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('stk_recallDone'))));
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
    final d = _d;
    final lot = _map(d?['lot']);
    return Scaffold(
      appBar: AppBar(title: Text(lot['code'] == null ? s.t('stk_lots') : '${lot['code']}')),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : _body(context, lot, _list(d['units'])),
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
    String? date(String k) {
      final v = DateTime.tryParse('${lot[k] ?? ''}');
      return v == null ? null : dateTime(context, v, time: false);
    }

    final rows = <(String, String?)>[
      (s.t('verifyProduct'), '${_map(lot['products'])['name'] ?? ''}'),
      (s.t('verifyOrigin'), [lot['apiary'], lot['region']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
      (s.t('verifyHarvest'), date('harvest_date')),
      (s.t('verifyPackaged'), date('packaged_date')),
      (s.t('verifyBestBefore'), date('best_before')),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (recalled)
          Card(
            color: const Color(0xFFFDECEA),
            child: ListTile(
              leading: const Icon(Icons.report, color: Color(0xFFC62828)),
              title: Text(s.t('stk_recalled'), style: const TextStyle(color: Colors.black87)),
              subtitle: Text('${lot['recall_reason'] ?? ''}', style: const TextStyle(color: Colors.black87)),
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
        const SizedBox(height: 24),
        if (!recalled)
          OutlinedButton.icon(
            key: const Key('lot-recall'),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
            onPressed: _recall,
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
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828)),
          onPressed: () => Navigator.pop(context, _reason.text.trim()),
          child: Text(s.t('stk_recall')),
        ),
      ],
    );
  }
}
