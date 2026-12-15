// Dépôts, contrôle qualité et colis des producteurs côté équipe (14/12/2026, plan unifié lot 3) :
// mêmes fonctions et mêmes règles que /admin/producteurs (onglets Dépôts et Colis) —
// enregistrer un dépôt ou un retour au dépôt CORABEILLE (producerRecordMove, quantité déclarée
// et reçue), invendus anciens, derniers mouvements ; contrôle de chaque ligne reçue (aspect,
// étiquetage, emballage, humidité, quantité refusée avec motif et photo, DLUO : qualityPending,
// qualityPhotoUpload, qualityCheck ; administration et boutique) ; historique qualité d'un
// producteur (qualityHistory) ; colis à collecter chez les producteurs avec leur code.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'staff_field.dart' show openMap;

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Invendus au dépôt depuis plus de N jours (même calcul que le site).
List<Map<String, dynamic>> unsoldItems(Map<String, dynamic> board, {DateTime? now}) {
  final days = asIntOrNull(jsonMap(board['settings'])['producer_unsold_days']);
  if (days == null || days <= 0) return const [];
  final last = <String, DateTime>{};
  for (final m in jsonList(board['moves'])) {
    if (m['kind'] != 'deposit') continue;
    final at = DateTime.tryParse('${m['created_at'] ?? ''}');
    if (at == null) continue;
    for (final l in jsonList(m['producer_move_lines'])) {
      final id = '${l['product_id']}';
      if (last[id] == null || last[id]!.isBefore(at)) last[id] = at;
    }
  }
  final products = {for (final p in jsonList(board['products'])) '${p['id']}': p};
  final limit = (now ?? DateTime.now()).subtract(Duration(days: days));
  return [
    for (final l in jsonList(board['links']))
      if (l['stock_location'] == 'depot' &&
          products['${l['product_id']}'] != null &&
          asInt(products['${l['product_id']}']!['stock']) > 0 &&
          last['${l['product_id']}'] != null &&
          last['${l['product_id']}']!.isBefore(limit))
        {'link': l, 'product': products['${l['product_id']}'], 'at': last['${l['product_id']}']},
  ];
}

class ProducerDepositsTab extends StatefulWidget {
  const ProducerDepositsTab({super.key, required this.board, required this.onChanged});
  final Map<String, dynamic> board;
  final Future<void> Function() onChanged;
  @override
  State<ProducerDepositsTab> createState() => _ProducerDepositsTabState();
}

class _ProducerDepositsTabState extends State<ProducerDepositsTab> {
  String? _producer;
  String _kind = 'deposit';
  final _qty = <String, TextEditingController>{};
  final _declared = <String, TextEditingController>{};
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [..._qty.values, ..._declared.values, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(Map<String, TextEditingController> m, String id) => m.putIfAbsent(id, TextEditingController.new);

  Future<void> _save(List<Map<String, dynamic>> items) async {
    final s = S.of(context);
    final lines = <Map<String, dynamic>>[];
    for (final l in items) {
      final id = '${l['product_id']}';
      final q = int.tryParse(_c(_qty, id).text.trim()) ?? 0;
      if (q <= 0) continue;
      final dec = int.tryParse(_c(_declared, id).text.trim());
      lines.add({'product_id': id, 'qty': q, if (_kind == 'deposit' && dec != null) 'qty_declared': dec});
    }
    if (lines.isEmpty) {
      _snack(context, s.t('pst_qtyRequired'));
      return;
    }
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('producerRecordMove', {
        'producer_id': _producer,
        'kind': _kind,
        'lines': lines,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      }));
      if (!mounted) return;
      for (final c in [..._qty.values, ..._declared.values, _note]) {
        c.clear();
      }
      _snack(context, s.t('pst_saved', {'code': '${r['code'] ?? ''}', 'n': '${r['units'] ?? ''}'}));
      await widget.onChanged();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = widget.board;
    final verified = jsonList(b['profiles']).where((p) => p['status'] == 'verified').toList();
    final names = {for (final p in jsonList(b['profiles'])) '${p['user_id']}': '${p['display_name'] ?? '—'}'};
    final products = {for (final p in jsonList(b['products'])) '${p['id']}': p};
    _producer ??= verified.isEmpty ? null : '${verified.first['user_id']}';
    final items = jsonList(b['links'])
        .where((l) => l['producer_id'] == _producer && l['stock_location'] == 'depot' && l['status'] == 'approved')
        .toList();
    final unsold = unsoldItems(b);
    final moves = jsonList(b['moves']).take(30).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
      children: [
        if (unsold.isNotEmpty)
          Card(
            key: const Key('pst-unsold'),
            color: toneColor(context, Tone.warn),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  s.t('pst_unsold', {'n': '${jsonMap(b['settings'])['producer_unsold_days']}'}),
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87),
                ),
                for (final u in unsold)
                  Text(
                    '${names['${jsonMap(u['link'])['producer_id']}'] ?? ''} · ${jsonMap(u['product'])['name'] ?? ''} : '
                    '${s.t('pst_unsoldLine', {'n': '${jsonMap(u['product'])['stock']}', 'd': dateTime(context, u['at'] as DateTime, time: false)})}',
                    style: const TextStyle(color: Colors.black87),
                  ),
              ]),
            ),
          ),
        SectionTitle(s.t('pst_title')),
        if (verified.isEmpty)
          EmptyState(s.t('pst_noVerified'))
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DropdownButtonFormField<String>(
                  key: const Key('pst-producer'),
                  isExpanded: true,
                  initialValue: _producer,
                  decoration: InputDecoration(labelText: s.t('pst_producer')),
                  items: [for (final p in verified) DropdownMenuItem(value: '${p['user_id']}', child: Text('${p['display_name'] ?? '—'}'))],
                  onChanged: (v) => setState(() => _producer = v),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'deposit', label: Text(s.t('pst_deposit'))),
                    ButtonSegment(value: 'return', label: Text(s.t('pst_return'))),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (v) => setState(() => _kind = v.first),
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  Text(s.t('pst_noItems'))
                else
                  for (final l in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${products['${l['product_id']}']?['name'] ?? l['product_id']}\n${s.t('pst_stock', {'n': '${products['${l['product_id']}']?['stock'] ?? 0}'})}',
                          ),
                        ),
                        if (_kind == 'deposit') ...[
                          Expanded(
                            flex: 2,
                            child: TextField(
                              key: Key('pst-declared-${l['product_id']}'),
                              controller: _c(_declared, '${l['product_id']}'),
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(labelText: s.t('pst_declared')),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: Key('pst-qty-${l['product_id']}'),
                            controller: _c(_qty, '${l['product_id']}'),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: s.t(_kind == 'deposit' ? 'pst_received' : 'pst_returned')),
                          ),
                        ),
                      ]),
                    ),
                TextField(controller: _note, maxLength: 1000, decoration: InputDecoration(labelText: s.t('pst_note'))),
                FilledButton(
                  key: const Key('pst-save'),
                  onPressed: _busy || items.isEmpty ? null : () => _save(items),
                  child: Text(s.t('pst_submit')),
                ),
              ]),
            ),
          ),
        if (b['scope'] != 'field') QualityQueue(board: b, onChanged: widget.onChanged),
        SectionTitle(s.t('pst_last')),
        if (moves.isEmpty)
          Text(s.t('pst_none'))
        else
          ListGroup(children: [
            for (final m in moves)
              CompactTile(
                icon: m['kind'] == 'return' ? Icons.undo : Icons.move_to_inbox_outlined,
                title: '${m['code'] ?? ''} · ${names['${m['producer_id']}'] ?? ''}',
                subtitle: '${dateTime(context, DateTime.tryParse('${m['created_at'] ?? ''}'))} — '
                    '${[for (final l in jsonList(m['producer_move_lines'])) '${products['${l['product_id']}']?['name'] ?? '?'} × ${l['qty']}'].join(', ')}',
              ),
          ]),
      ],
    );
  }
}

/// Lignes de dépôt à contrôler (administration, boutique ; le serveur refuse les autres).
class QualityQueue extends StatefulWidget {
  const QualityQueue({super.key, required this.board, required this.onChanged});
  final Map<String, dynamic> board;
  final Future<void> Function() onChanged;
  @override
  State<QualityQueue> createState() => _QualityQueueState();
}

class _QualityQueueState extends State<QualityQueue> {
  Map<String, dynamic>? _d;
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
      final r = jsonMap(await AppScope.of(context).api.fn('qualityPending', {}));
      if (mounted) setState(() => _d = r);
    } catch (_) {
      if (mounted) setState(() => _d = const {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final names = {for (final p in jsonList(widget.board['profiles'])) '${p['user_id']}': '${p['display_name'] ?? '—'}'};
    final products = {for (final p in jsonList(widget.board['products'])) '${p['id']}': '${p['name'] ?? ''}'};
    final lines = jsonList(d['lines']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('pq_title')),
      Text(s.t('pq_help'), style: Theme.of(context).textTheme.bodySmall),
      if (lines.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(s.t('pq_none'))),
      for (final l in lines)
        _CheckCard(
          key: Key('pq-${l['move_id']}-${l['product_id']}'),
          line: l,
          name: names['${l['producer_id']}'] ?? '—',
          product: products['${l['product_id']}'] ?? '${l['product_id']}',
          onDone: () async {
            await _load();
            await widget.onChanged();
          },
        ),
    ]);
  }
}

class _CheckCard extends StatefulWidget {
  const _CheckCard({super.key, required this.line, required this.name, required this.product, required this.onDone});
  final Map<String, dynamic> line;
  final String name;
  final String product;
  final Future<void> Function() onDone;
  @override
  State<_CheckCard> createState() => _CheckCardState();
}

class _CheckCardState extends State<_CheckCard> {
  final _grid = {'aspect': 'ok', 'etiquetage': 'ok', 'emballage': 'ok'};
  final _humidity = TextEditingController();
  final _refused = TextEditingController(text: '0');
  final _reason = TextEditingController();
  DateTime? _bestBefore;
  String? _photo;
  bool _busy = false;

  @override
  void dispose() {
    _humidity.dispose();
    _refused.dispose();
    _reason.dispose();
    super.dispose();
  }

  int get _qty => asInt(widget.line['qty']);
  int get _ref => (int.tryParse(_refused.text.trim()) ?? 0).clamp(0, _qty);

  Future<void> _takePhoto() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/png', 'image/webp'});
    if (m == null || !mounted) return;
    try {
      final slot = jsonMap(await api.fn('qualityPhotoUpload', {'producer_id': widget.line['producer_id'], 'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _photo = path);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    final h = double.tryParse(_humidity.text.trim().replaceAll(',', '.'));
    final bb = _bestBefore;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('qualityCheck', {
        'move_id': widget.line['move_id'],
        'product_id': widget.line['product_id'],
        'grid': {..._grid, 'humidite': ?h},
        'refused': _ref,
        if (_ref > 0 && _reason.text.trim().isNotEmpty) 'reason': _reason.text.trim(),
        'photo': ?_photo,
        if (bb != null) 'best_before': '${bb.year.toString().padLeft(4, '0')}-${bb.month.toString().padLeft(2, '0')}-${bb.day.toString().padLeft(2, '0')}',
        if (h != null) 'analyses': {'humidite': h},
      }));
      if (!mounted) return;
      _snack(context, s.t('pq_done', {'a': '${r['accepted'] ?? 0}', 'r': '${r['refused'] ?? 0}', 'lot': '${r['lot_code'] ?? '—'}'}));
      await widget.onDone();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = widget.line;
    final reasonOk = _ref == 0 || _reason.text.trim().length >= 3;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${l['code'] ?? ''} · ${widget.product} · ${s.t('pq_received', {'n': '$_qty'})}', style: Theme.of(context).textTheme.titleSmall),
          Text('${widget.name} · ${dateTime(context, DateTime.tryParse('${l['created_at'] ?? ''}'))}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final k in const ['aspect', 'etiquetage', 'emballage'])
            Row(children: [
              Expanded(child: Text(s.t('pq_g_$k'))),
              SegmentedButton<String>(
                key: Key('pq-g-$k'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'ok', label: Text(s.t('pq_ok'))),
                  ButtonSegment(value: 'ko', label: Text(s.t('pq_ko'))),
                ],
                selected: {_grid[k]!},
                onSelectionChanged: (v) => setState(() => _grid[k] = v.first),
              ),
            ]),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _humidity,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: s.t('pq_humidity'), suffixText: '%'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: Key('pq-refused-${l['product_id']}'),
                controller: _refused,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: s.t('pq_refused')),
              ),
            ),
          ]),
          if (_ref > 0)
            TextField(
              key: Key('pq-reason-${l['product_id']}'),
              controller: _reason,
              maxLength: 500,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('pq_reason')),
            ),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365 * 5)), initialDate: now.add(const Duration(days: 365)));
                if (d != null) setState(() => _bestBefore = d);
              },
              icon: const Icon(Icons.event_outlined),
              label: Text(_bestBefore == null ? s.t('pq_bestBefore') : s.t('pq_bestBeforeOn', {'d': dateTime(context, _bestBefore, time: false)})),
            ),
            OutlinedButton.icon(
              key: Key('pq-photo-${l['product_id']}'),
              onPressed: _takePhoto,
              icon: Icon(_photo == null ? Icons.photo_camera_outlined : Icons.check_circle_outline),
              label: Text(_photo == null ? s.t('pq_photo') : s.t('pq_photoOk')),
            ),
            FilledButton(
              key: Key('pq-save-${l['product_id']}'),
              onPressed: _busy || !reasonOk ? null : _save,
              child: Text(s.t('pq_save', {'n': '${_qty - _ref}'})),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Historique qualité d'un producteur (taux de refus, lots, rappels).
class QualityHistorySection extends StatefulWidget {
  const QualityHistorySection({super.key, required this.producerId});
  final String producerId;
  @override
  State<QualityHistorySection> createState() => _QualityHistorySectionState();
}

class _QualityHistorySectionState extends State<QualityHistorySection> {
  Map<String, dynamic>? _d;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final r = jsonMap(await AppScope.of(context).api.fn('qualityHistory', {'producer_id': widget.producerId}));
          if (mounted) setState(() => _d = r);
        } catch (_) {}
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final checks = jsonList(d['checks']).take(20).toList();
    return ListGroup(
      title: s.t('pq_history'),
      footer: [
        s.t('pq_rate', {'r': '${d['refusal_rate'] ?? 0}'}),
        if (asInt(d['recalled']) > 0) s.t('pq_recalled', {'n': '${d['recalled']}'}),
      ].join(' · '),
      children: [
        if (checks.isEmpty) CompactTile(icon: Icons.inventory_2_outlined, title: s.t('pq_noHistory')),
        for (final c in checks)
          CompactTile(
            icon: jsonMap(c['lot'])['status'] == 'recalled' ? Icons.report_outlined : Icons.verified_outlined,
            title: '${jsonMap(c['lot'])['code'] ?? '—'}${jsonMap(c['lot'])['status'] == 'recalled' ? ' · ${s.t('pq_recalledBadge')}' : ''}',
            subtitle: [
              s.t('pq_line', {'r': '${c['received_qty'] ?? 0}', 'x': '${c['refused_qty'] ?? 0}'}),
              if (jsonMap(c['lot'])['best_before'] != null) 'DLUO ${dateTime(context, DateTime.tryParse('${jsonMap(c['lot'])['best_before']}'), time: false)}',
              dateTime(context, DateTime.tryParse('${c['checked_at'] ?? ''}'), time: false),
            ].join(' · '),
          ),
      ],
    );
  }
}

/// Colis à collecter chez les producteurs : contenu, itinéraire, code de remise.
class ProducerPickupsTab extends StatelessWidget {
  const ProducerPickupsTab({super.key, required this.board});
  final Map<String, dynamic> board;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final profiles = {for (final p in jsonList(board['profiles'])) '${p['user_id']}': p};
    final pickups = jsonList(board['pickups']);
    if (pickups.isEmpty) return ListView(children: [EmptyState(s.t('pk_none'), icon: Icons.local_shipping_outlined)]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
      children: [
        Text(s.t('pk_intro'), style: Theme.of(context).textTheme.bodySmall),
        AdaptiveCards(children: [
          for (final k in pickups)
            Builder(builder: (context) {
              final p = profiles['${k['producer_id']}'] ?? const <String, dynamic>{};
              final ready = k['status'] == 'ready';
              return Card(
                key: Key('pk-${k['id']}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${p['display_name'] ?? ''}', style: Theme.of(context).textTheme.titleSmall)),
                      Chip(label: Text(s.t(ready ? 'pk_ready' : 'pk_preparing'))),
                    ]),
                    Text('${p['farm_name'] ?? p['locality'] ?? ''}'),
                    for (final i in jsonList(k['items'])) Text('${i['name'] ?? ''} × ${i['qty'] ?? ''}'),
                    const SizedBox(height: 8),
                    Text(s.t('pk_code'), style: Theme.of(context).textTheme.bodySmall),
                    SelectableText('${k['code'] ?? ''}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 6)),
                    if (asInt(k['code_attempts']) > 0)
                      Text(s.t('pk_attempts', {'n': '${k['code_attempts']}'}), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    if (p['lat'] != null && p['lng'] != null)
                      TextButton.icon(onPressed: () => openMap(p['lat'] as num, p['lng'] as num), icon: const Icon(Icons.navigation_outlined), label: Text(s.t('pv_route'))),
                  ]),
                ),
              );
            }),
        ]),
      ],
    );
  }
}
