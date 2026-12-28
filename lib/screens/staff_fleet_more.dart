// Flotte : compléments de parité (28/12/2026), mêmes fonctions que le site (/admin/flotte) :
// statistiques des livreurs (période, score, détail, quartiers, réglages de l'administration),
// notes des clients, rayon des alertes SOS, délai de grâce des pièces, pièces d'inscription.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';

String _stars(dynamic n) => '★' * (asIntOrNull(n) ?? 0).clamp(0, 5);

/// Statistiques des livreurs : tous les livreurs (gains compris), évolution, commentaires, quartiers.
class CourierStatsView extends StatefulWidget {
  const CourierStatsView({super.key});
  @override
  State<CourierStatsView> createState() => _CourierStatsViewState();
}

class _CourierStatsViewState extends State<CourierStatsView> {
  String _period = 'week';
  Map<String, dynamic>? _d;
  Object? _error;
  String? _open;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    setState(() => (_d = null, _error = null));
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('staffCourierStats', {'period': _period}));
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final rows = d == null ? <Map<String, dynamic>>[] : [...jsonList(d['rows'])];
    rows.sort((a, b) {
      final sa = jsonMap(a['stats']), sb = jsonMap(b['stats']);
      final c = (asIntOrNull(sb['score']) ?? -1).compareTo(asIntOrNull(sa['score']) ?? -1);
      return c != 0 ? c : (asIntOrNull(sb['courses']) ?? 0).compareTo(asIntOrNull(sa['courses']) ?? 0);
    });
    final forbidden = _error is ApiError && (_error as ApiError).status == 403;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 32), children: [
      Wrap(spacing: 6, children: [
        for (final p in ['day', 'week', 'month', 'year'])
          ChoiceChip(
            key: Key('cs-p-$p'),
            label: Text(s.t('cs_p_$p')),
            selected: _period == p,
            onSelected: (_) {
              setState(() => _period = p);
              unawaited(_load());
            },
          ),
      ]),
      const SizedBox(height: 8),
      if (forbidden) Text(s.t('cs_adminOnly')) else if (_error != null) ErrorState(_error!, onRetry: _load),
      if (_error == null && d == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (d != null && d['ready'] != true) Text(s.t('cs_notReady')),
      if (d != null && d['ready'] == true) ...[
        if (rows.isEmpty) EmptyState(s.t('cs_none')),
        for (final r in rows) _row(r),
        if (jsonList(d['zones']).isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(s.t('cs_zones'), style: Theme.of(context).textTheme.titleSmall),
          for (final (i, z) in jsonList(d['zones']).indexed) Text('${i + 1}. ${z['zone']} · ${s.t('cs_zoneCount', {'n': '${z['n']}'})}'),
        ],
        if (d['settings'] is Map) _CourierStatsSettings(key: ValueKey(d['settings'].toString()), settings: jsonMap(d['settings']), onSaved: _load),
      ],
    ]);
  }

  Widget _row(Map<String, dynamic> r) {
    final s = S.of(context);
    final st = jsonMap(r['stats']);
    final prev = r['previous'] is Map ? jsonMap(r['previous']) : null;
    final id = '${r['user_id']}';
    final delivered = asIntOrNull(st['delivered']) ?? 0;
    final before = prev == null ? null : asIntOrNull(prev['delivered']);
    String pct(dynamic v) => v == null ? '—' : '$v %';
    return Card(
      key: Key('cs-r-$id'),
      child: ExpansionTile(
        initiallyExpanded: _open == id,
        onExpansionChanged: (v) => setState(() => _open = v ? id : null),
        title: Text('${r['name'] ?? '—'}'),
        subtitle: Text([
          '${s.t('cs_score')} ${st['score'] ?? '—'}',
          '${s.t('cs_delivered')} $delivered${before != null && before != delivered ? ' (${delivered > before ? '+' : ''}${delivered - before})' : ''}',
          '${s.t('cs_ontime')} ${pct(st['ontime_pct'])}',
          '${s.t('cs_fail')} ${pct(st['fail_pct'])}',
          '${s.t('cs_rating')} ${st['rating_avg'] == null ? '—' : '${st['rating_avg']} ★ (${st['rating_count'] ?? 0})'}',
          '${s.t('cs_wellbeing')} ${pct(st['wellbeing_pct'])}',
          '${s.t('cs_online')} ${((asIntOrNull(st['online_min']) ?? 0) / 60).round()} h',
          '${s.t('cs_earnings')} ${fcfa(context, asIntOrNull(st['earnings']) ?? 0)}',
        ].join(' · ')),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('cs_detail', {
            'km': '${st['km'] ?? 0}',
            'releases': '${st['releases'] ?? 0}',
            'codes': '${st['wrong_codes'] ?? 0}',
            'stops': '${st['rest_stops'] ?? 0}',
          })),
          if (jsonList(st['zones']).isNotEmpty) Text('${s.t('cs_zonesShort')} : ${jsonList(st['zones']).map((z) => '${z['zone']} (${z['n']})').join(', ')}'),
          for (final c in jsonList(r['comments'])) Text('${_stars(c['stars'])} « ${c['comment']} »'),
        ],
      ),
    );
  }
}

/// Réglages du score (administration) : valeurs en vigueur, rien d'inventé ; seules les valeurs
/// modifiées sont envoyées.
class _CourierStatsSettings extends StatefulWidget {
  const _CourierStatsSettings({super.key, required this.settings, required this.onSaved});
  final Map<String, dynamic> settings;
  final Future<void> Function() onSaved;
  @override
  State<_CourierStatsSettings> createState() => _CourierStatsSettingsState();
}

class _CourierStatsSettingsState extends State<_CourierStatsSettings> {
  static const _keys = {'ontime_tolerance_min': 60, 'w_punctuality': 100, 'w_reliability': 100, 'w_satisfaction': 100, 'w_wellbeing': 100};
  late final _c = {for (final k in _keys.keys) k: TextEditingController(text: widget.settings[k] == null ? '' : '${widget.settings[k]}')};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, int>? _changes() {
    final out = <String, int>{};
    for (final e in _keys.entries) {
      final t = _c[e.key]!.text.trim();
      if (t.isEmpty || t == '${widget.settings[e.key] ?? ''}') continue;
      final n = int.tryParse(t);
      if (n == null || n < 0 || n > e.value) return null;
      out[e.key] = n;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ch = _changes();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('cs_settings'), style: Theme.of(context).textTheme.titleSmall),
          for (final k in _keys.keys)
            TextField(
              key: Key('cs-set-$k'),
              controller: _c[k],
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('cs_set_$k')),
              onChanged: (_) => setState(() {}),
            ),
          if (ch == null) Text(s.t('hb_err_invalid_values'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(
            key: const Key('cs-set-save'),
            onPressed: _busy || ch == null || ch.isEmpty
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await AppScope.of(context).api.fn('staffCourierStatsSettings', ch);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('cs_saved'))));
                      await widget.onSaved();
                    } catch (e) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(s.t('cs_save')),
          ),
        ]),
      ),
    );
  }
}

/// Notes des clients : moyenne par livreur (les plus basses d'abord) et dernières notes.
class CourierRatingsView extends StatefulWidget {
  const CourierRatingsView({super.key});
  @override
  State<CourierRatingsView> createState() => _CourierRatingsViewState();
}

class _CourierRatingsViewState extends State<CourierRatingsView> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    setState(() => (_d = null, _error = null));
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('courierRatingsStaff', {}));
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (_error != null) return ListView(children: [ErrorState(_error!, onRetry: _load)]);
    if (d == null) return const Center(child: CircularProgressIndicator());
    final items = jsonList(d['items']);
    if (items.isEmpty) return ListView(children: [EmptyState(s.t('cr_none'))]);
    return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 32), children: [
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in jsonList(d['couriers']))
          Chip(label: Text('${c['name'] ?? s.t('cr_courier')} · ${'${c['average']}'.replaceAll('.', ',')} ★ (${c['count']})')),
      ]),
      const SizedBox(height: 8),
      for (final r in items.take(40))
        Card(
          child: ListTile(
            title: Text('${_stars(r['stars'])}  ${r['courier'] ?? s.t('cr_courier')}'),
            subtitle: Text([
              '${r['order_number'] ?? ''} · ${dateTime(context, DateTime.tryParse('${r['created_at']}')?.toLocal(), time: false)} · ${s.t(r['author_kind'] == 'guest' ? 'cr_guest' : 'cr_member')}',
              if ('${r['comment'] ?? ''}'.isNotEmpty) '${r['comment']}',
            ].join('\n')),
          ),
        ),
    ]);
  }
}

/// Un réglage chiffré de la flotte (rayon SOS, délai de grâce) : valeur en vigueur affichée,
/// jamais inventée ; envoi seulement d'une valeur saisie et valable.
class FleetNumberSetting extends StatefulWidget {
  const FleetNumberSetting({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.fn,
    required this.field,
    required this.onSaved,
    this.decimal = false,
  });
  final String label;
  final num? value;
  final num min, max;
  final String fn, field;
  final bool decimal;
  final Future<void> Function() onSaved;
  @override
  State<FleetNumberSetting> createState() => _FleetNumberSettingState();
}

class _FleetNumberSettingState extends State<FleetNumberSetting> {
  late final _c = TextEditingController(text: widget.value == null ? '' : '${widget.value}');
  bool _busy = false;
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = _c.text.trim().replaceAll(',', '.');
    final n = widget.decimal ? num.tryParse(t) : int.tryParse(t);
    final ok = n != null && n >= widget.min && n <= widget.max && '$n' != '${widget.value}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              key: Key('fl-set-${widget.field}'),
              controller: _c,
              keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
              decoration: InputDecoration(labelText: widget.label, helperText: '${widget.min} – ${widget.max}'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: Key('fl-set-save-${widget.field}'),
            onPressed: _busy || !ok
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await AppScope.of(context).api.fn(widget.fn, {widget.field: n});
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('fl_saved'))));
                      await widget.onSaved();
                    } catch (e) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(s.t('cs_save')),
          ),
        ]),
      ),
    );
  }
}

/// Pièces déposées par un livreur à son inscription (liens temporaires de 10 minutes).
Future<void> showCourierSignupDocs(BuildContext context, String userId, String name) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final r = jsonMap(await AppScope.of(context).api.fn('fleetCourierDocuments', {'user_id': userId}));
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(s.t('fl_signupDocs', {'name': name}), style: Theme.of(sheet).textTheme.titleMedium)),
          if (r.isEmpty) ListTile(title: Text(s.t('fl_noSignupDocs'))),
          for (final e in r.entries)
            ListTile(
              key: Key('fl-sdoc-${e.key}'),
              leading: const Icon(Icons.description_outlined),
              title: Text(s.has('cd_k_${e.key}') ? s.t('cd_k_${e.key}') : e.key),
              onTap: () => openDoc(sheet, '${e.value}'),
            ),
        ]),
      ),
    );
  } catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
  }
}
