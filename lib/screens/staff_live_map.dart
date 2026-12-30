// Carte en direct de l'administration (serveur : 0235, propriétaire 30/12/2026) — onglet de
// « Terrain » pour l'administrateur, comme le site (src/components/map/LiveMapPanel.jsx).
// Mêmes fonctions : liveMapBoard, liveMapSave (rôle administrateur vérifié par le serveur).
// Réglages vides au départ ; carte fermée tant qu'elle n'est pas ouverte ; la carte garde le
// cadrage choisi entre deux actualisations.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/live_sync.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/place_map.dart';
import 'route_map.dart';

/// Couches (même ordre et mêmes couleurs que le site). moving : rond ; sinon carré.
const kLiveLayers = <(String, int, bool)>[
  ('couriers', 0xFF2563EB, true),
  ('deliveries', 0xFF0891B2, true),
  ('field', 0xFF7C3AED, true),
  ('quarantine', 0xFFB45309, true),
  ('devices', 0xFF0F766E, true),
  ('alerts', 0xFFB91C1C, false),
  ('apiaries', 0xFFA16207, false),
  ('producers', 0xFF15803D, false),
  ('beekeepers', 0xFFCA8A04, false),
  ('bourse', 0xFF9A3412, false),
  ('services', 0xFFDC2626, false),
  ('places', 0xFF475569, false),
  ('formations', 0xFF4F46E5, false),
  ('events', 0xFFDB2777, false),
];

/// Un élément de la carte avec ses lignes de détail.
class LiveItem {
  const LiveItem(this.id, this.layer, this.lat, this.lng, this.title, this.details);
  final String id;
  final String layer;
  final double lat;
  final double lng;
  final String title;
  final List<String> details;
}

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// Transforme la réponse du serveur en éléments affichables (positions valides seulement).
List<LiveItem> liveItems(S s, Map<String, dynamic>? map) {
  if (map == null) return const [];
  final out = <LiveItem>[];
  void add(String layer, String id, Object? lat, Object? lng, Object? title, List<String?> details) {
    final la = _num(lat);
    final lo = _num(lng);
    if (la == null || lo == null) return;
    final t = '${title ?? ''}'.trim();
    out.add(LiveItem('$layer:$id', layer, la, lo, t.isEmpty ? '—' : t, [for (final d in details) if (d != null && d.isNotEmpty) d]));
  }

  String? hives(Object? n) => n == null ? null : s.t('lm_hives', {'n': '$n'});
  for (final c in jsonList(map['couriers'])) {
    add('couriers', '${c['id']}', c['lat'], c['lng'], c['name'], [
      c['vehicle']?.toString(),
      (c['active_jobs'] ?? 0) == 0 ? s.t('lm_free') : s.t('lm_jobs', {'n': '${c['active_jobs']}'}),
      c['paused'] == true ? s.t('lm_paused') : null,
    ]);
  }
  for (final d in jsonList(map['deliveries'])) {
    final st = s.has('lm_ds_${d['status']}') ? s.t('lm_ds_${d['status']}') : '${d['status']}';
    final p = jsonMap(d['pickup']);
    final o = jsonMap(d['dropoff']);
    add('deliveries', '${d['id']}:p', p['lat'], p['lng'], s.t('lm_pickup'), [p['label']?.toString(), st]);
    add('deliveries', '${d['id']}:d', o['lat'], o['lng'], s.t('lm_dropoff'), [
      st,
      d['eta_minutes'] == null ? null : s.t('lm_eta', {'n': '${d['eta_minutes']}'}),
    ]);
  }
  for (final f in jsonList(map['field'])) {
    add('field', '${f['id']}:${f['mode']}', f['lat'], f['lng'], f['name'], [
      s.has('lm_fm_${f['mode']}') ? s.t('lm_fm_${f['mode']}') : null,
    ]);
  }
  for (final q in jsonList(map['quarantine'])) {
    add('quarantine', '${q['id']}', q['lat'], q['lng'], q['label'] ?? q['code'], [
      q['gps'] == true ? null : s.t('lm_noGps'),
      q['battery_pct'] == null ? null : s.t('lm_battery', {'n': '${q['battery_pct']}'}),
    ]);
  }
  for (final x in jsonList(map['devices'])) {
    add('devices', '${x['id']}', x['lat'], x['lng'], x['name'], [
      s.has('lm_dk_${x['kind']}') ? s.t('lm_dk_${x['kind']}') : null,
      x['gps'] == true ? null : s.t('lm_atApiary'),
    ]);
  }
  for (final a in jsonList(map['alerts'])) {
    add('alerts', '${a['id']}', a['lat'], a['lng'], a['code'], [a['city']?.toString(), a['danger'] == true ? s.t('lm_danger') : null]);
  }
  for (final a in jsonList(map['apiaries'])) {
    add('apiaries', '${a['id']}', a['lat'], a['lng'], a['name'], [a['commune']?.toString(), hives(a['hive_count'])]);
  }
  for (final p in jsonList(map['producers'])) {
    add('producers', '${p['id']}', p['lat'], p['lng'], p['name'], [p['locality']?.toString()]);
  }
  for (final b in jsonList(map['beekeepers'])) {
    add('beekeepers', '${b['id']}', b['lat'], b['lng'], b['name'], [b['apiary_name']?.toString(), hives(b['hive_count'])]);
  }
  for (final e in jsonList(map['bourse'])) {
    add('bourse', '${e['id']}', e['lat'], e['lng'], e['title'], [e['city']?.toString()]);
  }
  for (final v in jsonList(map['services'])) {
    add('services', '${v['id']}', v['lat'], v['lng'], v['name'], [v['city']?.toString()]);
  }
  for (final l in jsonList(map['places'])) {
    add('places', '${l['id']}', l['lat'], l['lng'], l['name'], const []);
  }
  for (final f in jsonList(map['formations'])) {
    add('formations', '${f['id']}', f['lat'], f['lng'], f['title'], [f['location']?.toString()]);
  }
  for (final e in jsonList(map['events'])) {
    add('events', '${e['id']}', e['lat'], e['lng'], e['title'], [e['location']?.toString()]);
  }
  return out;
}

/// Tracés des personnes visibles (couche non masquée), à la couleur de leur couche.
List<MapLine> liveTrails(Map<String, dynamic>? map, Set<String> hidden, Map<String, (Color, bool)> colors) => [
  for (final tr in jsonList(map?['trails']))
    if (!hidden.contains('${tr['layer']}'))
      MapLine(
        [
          for (final p in (tr['points'] is List ? tr['points'] as List : const []))
            if (p is List && p.length >= 2 && p[0] is num && p[1] is num)
              ((p[0] as num).toDouble(), (p[1] as num).toDouble()),
        ],
        color: (colors['${tr['layer']}']?.$1 ?? Colors.grey).withValues(alpha: 0.6),
      ),
];

class LiveMapView extends StatefulWidget {
  const LiveMapView({super.key});
  @override
  State<LiveMapView> createState() => _LiveMapViewState();
}

class _LiveMapViewState extends State<LiveMapView> with AutomaticKeepAliveClientMixin {
  final _ctl = PlaceMapController();
  final _refresh = TextEditingController();
  final _retention = TextEditingController();
  final _search = TextEditingController();
  final _hidden = <String>{};
  Map<String, dynamic>? _data;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  bool _enabled = false;
  Timer? _timer;
  (double, double)? _me;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load(resetForm: true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _refresh.dispose();
    _retention.dispose();
    _search.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _settings => jsonMap(_data?['settings']);

  Future<void> _load({bool resetForm = false}) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('liveMapBoard', {}));
      if (!mounted) return;
      setState(() {
        _data = r;
        _error = null;
        if (resetForm) {
          final st = jsonMap(r['settings']);
          _enabled = st['enabled'] == true;
          // Réglages jamais choisis : champs vides (aucune valeur proposée).
          _refresh.text = st['refresh_seconds'] == null ? '' : '${st['refresh_seconds']}';
          _retention.text = st['trail_retention_hours'] == null ? '' : '${st['trail_retention_hours']}';
        }
      });
      _schedule();
    } catch (e) {
      if (mounted && _data == null) setState(() => _error = e);
    }
  }

  /// Actualisation automatique seulement si l'administrateur l'a réglée.
  void _schedule() {
    _timer?.cancel();
    final secs = _settings['refresh_seconds'];
    if (_settings['enabled'] == true && secs is num && secs >= 5) {
      _timer = Timer.periodic(Duration(seconds: secs.toInt()), (_) {
        if (appInForeground()) unawaited(_load());
      });
    }
  }

  int? _intOrNull(String v) => v.trim().isEmpty ? null : int.tryParse(v.trim());
  bool _valid(String v, int min, int max) {
    if (v.trim().isEmpty) return true;
    final n = int.tryParse(v.trim());
    return n != null && n >= min && n <= max;
  }

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('liveMapSave', {
        'enabled': _enabled,
        'refresh_seconds': _intOrNull(_refresh.text),
        'trail_retention_hours': _intOrNull(_retention.text),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('lm_saved'))));
      await _load(resetForm: true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _locateMe() async {
    final s = S.of(context);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw Exception('refus');
      }
      final p = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() => _me = (p.latitude, p.longitude));
      _ctl.focus(p.latitude, p.longitude);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('lm_geolocRefused'))));
    }
  }

  void _details(LiveItem it) {
    final s = S.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(it.title, style: Theme.of(ctx).textTheme.titleMedium),
              Text(s.t('lm_l_${it.layer}'), style: Theme.of(ctx).textTheme.bodySmall),
              for (final d in it.details) Text(d),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  unawaited(openRouteMap(context, it.lat, it.lng, label: it.title));
                },
                icon: const Icon(Icons.directions),
                label: Text(s.t('lm_goThere')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingsCard(BuildContext context) {
    final s = S.of(context);
    final ok = _valid(_refresh.text, 5, 3600) && _valid(_retention.text, 1, 8760);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('lm_settings'), style: Theme.of(context).textTheme.titleMedium),
            SwitchListTile(
              key: const Key('lm-enabled'),
              contentPadding: EdgeInsets.zero,
              title: Text(s.t('lm_enabled')),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            TextField(
              key: const Key('lm-refresh'),
              controller: _refresh,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.t('lm_refresh'),
                helperText: s.t('lm_refreshHelp'),
                helperMaxLines: 3,
                errorText: _valid(_refresh.text, 5, 3600) ? null : s.t('lm_range', {'min': '5', 'max': '3600'}),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('lm-retention'),
              controller: _retention,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.t('lm_retention'),
                helperText: s.t('lm_retentionHelp'),
                helperMaxLines: 3,
                errorText: _valid(_retention.text, 1, 8760) ? null : s.t('lm_range', {'min': '1', 'max': '8760'}),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: const Key('lm-save'),
                onPressed: ok && !_busy ? _save : null,
                child: Text(s.t('lm_save')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (_data == null) return const Center(child: CircularProgressIndicator());
    if (_data!['ready'] == false) return Center(child: EmptyState(s.t('lm_notReady'), icon: Icons.map_outlined));
    final open = _settings['enabled'] == true;
    final all = liveItems(s, open ? jsonMap(_data!['map']) : null);
    final counts = <String, int>{};
    for (final it in all) {
      counts[it.layer] = (counts[it.layer] ?? 0) + 1;
    }
    final visible = all.where((it) => !_hidden.contains(it.layer)).toList();
    final q = _search.text.trim().toLowerCase();
    final matches = q.length < 2
        ? const <LiveItem>[]
        : visible.where((it) => '${it.title} ${it.details.join(' ')}'.toLowerCase().contains(q)).take(8).toList();
    final colors = {for (final l in kLiveLayers) l.$1: (Color(l.$2), l.$3)};
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _settingsCard(context),
          if (!open)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: EmptyState(s.t('lm_off'), icon: Icons.map_outlined),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: Text(s.t('lm_refreshNow'))),
                OutlinedButton.icon(onPressed: _ctl.fit, icon: const Icon(Icons.center_focus_strong_outlined), label: Text(s.t('lm_fit'))),
                OutlinedButton.icon(onPressed: _locateMe, icon: const Icon(Icons.my_location), label: Text(s.t('lm_locateMe'))),
                Text(
                  _settings['refresh_seconds'] == null
                      ? s.t('lm_autoOff')
                      : s.t('lm_autoEvery', {'n': '${_settings['refresh_seconds']}'}),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final l in kLiveLayers)
                  FilterChip(
                    key: Key('lm-layer-${l.$1}'),
                    avatar: Icon(l.$3 ? Icons.circle : Icons.square, size: 14, color: Color(l.$2)),
                    label: Text('${s.t('lm_l_${l.$1}')} (${counts[l.$1] ?? 0})'),
                    selected: !_hidden.contains(l.$1),
                    showCheckmark: false,
                    onSelected: (on) => setState(() => on ? _hidden.remove(l.$1) : _hidden.add(l.$1)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('lm-search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: s.t('lm_search')),
            ),
            for (final m in matches)
              ListTile(
                dense: true,
                title: Text(m.title),
                subtitle: Text(s.t('lm_l_${m.layer}')),
                onTap: () {
                  _ctl.focus(m.lat, m.lng);
                  _search.clear();
                  setState(() {});
                },
              ),
            const SizedBox(height: 8),
            SizedBox(
              height: 440,
              child: PlaceMap(
                controller: _ctl,
                semanticLabel: s.t('lm_mapLabel'),
                // Trajets parcourus : envoyés par le serveur seulement si leur conservation est réglée.
                lines: liveTrails(open ? jsonMap(_data!['map']) : null, _hidden, colors),
                points: [
                  for (final it in visible)
                    MapPoint(
                      id: it.id,
                      lat: it.lat,
                      lng: it.lng,
                      color: colors[it.layer]?.$1 ?? Colors.grey,
                      square: !(colors[it.layer]?.$2 ?? false),
                      label: it.title,
                      onTap: () => _details(it),
                    ),
                  if (_me != null)
                    MapPoint(id: 'me', lat: _me!.$1, lng: _me!.$2, color: const Color(0xFF2563EB), label: s.t('rm_me'), me: true),
                ],
              ),
            ),
            if (all.isEmpty)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('lm_empty'), textAlign: TextAlign.center)),
          ],
        ],
      ),
    );
  }
}
