// Carnet de ruchers dans l'application (parité du 28/12/2026) : mêmes fonctions et mêmes règles que le
// site (src/views/modules/Apiaries.jsx, src/functions/apiaries.functions.ts).
//  • Membre apiculteur validé : ses ruchers (/mes-ruchers). Équipe : ruchers du réseau (/equipe/ruchers),
//    administration : ajout des ruchers de CORABEILLE.
//  • Fiche : identité, lieu (position privée : propriétaire, terrain, administration), ruches, flore, eau,
//    photos privées, accord pour la carte publique (commune seulement).
//  • Carnet de visites : une visite enregistrée ne se modifie plus ; mesures relevées à la main.
// Le serveur répond par des codes (apiaries.errors.*) : traduits ici (ap_err_*).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../core/tracking.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../api.dart';
import '../theme.dart';

const kHiveTypes = ['kenyane', 'langstroth', 'dadant', 'traditionnelle', 'autre'];
const _photoTypes = {'image/jpeg', 'image/png', 'image/webp'};

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Code du serveur traduit (ap_err_<code>), sinon le message habituel.
String apiaryErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('ap_err_${e.message}')) return s.t('ap_err_${e.message}');
  if (e is ApiError && e.message != null && RegExp(r'^[a-z_]+$').hasMatch(e.message!)) return s.t('ap_err_failed');
  return errorText(context, e);
}

String _day(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '${v ?? ''}';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

String _kg(num v) => v == v.roundToDouble() ? '${v.round()} kg' : '${v.toStringAsFixed(1)} kg';

// ── Liste ──────────────────────────────────────────────────────────────────────────────────────────────
class ApiariesScreen extends StatefulWidget {
  const ApiariesScreen({super.key, this.manage = false});

  /// true : équipe (ruchers du réseau) ; false : mes ruchers.
  final bool manage;
  @override
  State<ApiariesScreen> createState() => _ApiariesScreenState();
}

class _ApiariesScreenState extends State<ApiariesScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('apiariesList', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Widget w) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => w));
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(apiaryErrorText(context, _error!))));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final rows = jsonList(d['apiaries']).where((a) {
        if (!widget.manage) return a['mine'] == true;
        if (_filter == 'all') return true;
        return _filter == 'corabeille' ? a['owner_kind'] == 'corabeille' : a['owner_kind'] == 'member';
      }).toList();
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t(widget.manage ? 'ap_manageIntro' : 'ap_mineIntro')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (!widget.manage && d['can_create'] == true)
              FilledButton.icon(
                key: const Key('ap-add'),
                icon: const Icon(Icons.add),
                onPressed: () => _open(const ApiaryFormScreen()),
                label: Text(s.t('ap_add')),
              ),
            if (widget.manage && d['admin'] == true)
              FilledButton.icon(
                key: const Key('ap-add-corabeille'),
                icon: const Icon(Icons.add),
                onPressed: () => _open(const ApiaryFormScreen(corabeille: true)),
                label: Text(s.t('ap_addCorabeille')),
              ),
            if (widget.manage)
              SegmentedButton<String>(
                key: const Key('ap-filter'),
                segments: [
                  for (final f in ['all', 'corabeille', 'member']) ButtonSegment(value: f, label: Text(s.t('ap_filter_$f'))),
                ],
                selected: {_filter},
                onSelectionChanged: (v) => setState(() => _filter = v.first),
              ),
          ]),
          if (!widget.manage && d['can_create'] != true)
            Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('ap_beekeeperOnly')))),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            EmptyState(s.t('ap_empty'))
          else
            for (final a in rows) _ApiaryCard(a: a, onChanged: _load, open: _open),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t(widget.manage ? 'ap_manageTitle' : 'ap_mineTitle'))), body: body);
  }
}

class _ApiaryCard extends StatelessWidget {
  const _ApiaryCard({required this.a, required this.onChanged, required this.open});
  final Map<String, dynamic> a;
  final Future<void> Function() onChanged;
  final Future<void> Function(Widget) open;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final types = [for (final t in (a['hive_types'] is List ? a['hive_types'] as List : const [])) s.t('ap_hive_$t')];
    final place = [if (a['village'] != null && '${a['village']}'.isNotEmpty) '${a['village']}', '${a['commune'] ?? ''}'].join(', ');
    return Card(
      key: Key('ap-card-${a['id']}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.m),
        onTap: () => open(ApiaryDetailScreen(apiary: a)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${a['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
              if (a['owner_kind'] == 'corabeille') Chip(label: Text(s.t('ap_corabeille'))),
              if (a['public_map'] == true) Padding(padding: const EdgeInsets.only(left: 4), child: Chip(label: Text(s.t('ap_onMap')))),
            ]),
            Text(place),
            const SizedBox(height: 4),
            Text([
              s.t('ap_hives', {'n': '${a['hive_count'] ?? 0}'}),
              if (a['active_colonies'] != null) s.t('ap_colonies', {'n': '${a['active_colonies']}'}),
              if (types.isNotEmpty) types.join(', '),
            ].join(' · ')),
          ]),
        ),
      ),
    );
  }
}

// ── Fiche d'un rucher ──────────────────────────────────────────────────────────────────────────────────
class ApiaryDetailScreen extends StatefulWidget {
  const ApiaryDetailScreen({super.key, required this.apiary});
  final Map<String, dynamic> apiary;
  @override
  State<ApiaryDetailScreen> createState() => _ApiaryDetailScreenState();
}

class _ApiaryDetailScreenState extends State<ApiaryDetailScreen> {
  late Map<String, dynamic> a = widget.apiary;
  List<Map<String, dynamic>>? _visits;
  List<Map<String, dynamic>> _photos = const [];
  List<Map<String, dynamic>> _notes = const [];
  Object? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    final id = a['id'];
    try {
      final results = await Future.wait([
        api.fn('apiaryVisits', {'apiary_id': id}),
        api.fn('apiaryPhotoUrls', {'apiary_id': id}).catchError((_) => <dynamic>[]),
        api.fn('apiarySensorNotes', {'apiary_id': id}).catchError((_) => <dynamic>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _visits = jsonList(results[0]);
        _photos = jsonList(results[1]);
        _notes = jsonList(results[2]);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _archive() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(s.t('ap_archiveConfirm', {'name': '${a['name'] ?? ''}'})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('ap_cancel'))),
          FilledButton(key: const Key('ap-archive-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('ap_archive'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.fn('apiaryArchive', {'apiary_id': a['id']});
      if (!mounted) return;
      _snack(context, s.t('ap_archived'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, apiaryErrorText(context, e));
    }
  }

  /// Fiche modifiée : retour à la liste, relue.
  Future<void> _edit() async {
    final nav = Navigator.of(context);
    final changed = await nav.push<bool>(MaterialPageRoute(builder: (_) => ApiaryFormScreen(initial: a)));
    if (changed == true && mounted) nav.pop(true);
  }

  Future<void> _push(Widget w) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => w));
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final lat = a['lat'], lng = a['lng'];
    final visits = _visits;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${a['name'] ?? ''}')),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
            Text([if (a['village'] != null && '${a['village']}'.isNotEmpty) '${a['village']}', '${a['commune'] ?? ''}'].join(', '),
                style: Theme.of(context).textTheme.titleMedium),
            if (a['installed_on'] != null) Text(s.t('ap_installedOn', {'d': _day(a['installed_on'])})),
            if (a['flora'] != null && '${a['flora']}'.isNotEmpty) Text('${s.t('ap_flora')} : ${a['flora']}'),
            if (a['water'] != null && '${a['water']}'.isNotEmpty) Text('${s.t('ap_water')} : ${a['water']}'),
            if (a['notes'] != null && '${a['notes']}'.isNotEmpty) Text('${a['notes']}'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (lat != null && lng != null)
                OutlinedButton.icon(
                  key: const Key('ap-map'),
                  icon: const Icon(Icons.map_outlined),
                  onPressed: () => launchUrl(Uri.parse('https://www.openstreetmap.org/?mlat=$lat&mlon=$lng#map=17/$lat/$lng'),
                      mode: LaunchMode.externalApplication),
                  label: Text(s.t('ap_openMap')),
                ),
              if (a['can_visit'] == true)
                FilledButton.icon(
                  key: const Key('ap-add-visit'),
                  icon: const Icon(Icons.add_task),
                  onPressed: () => _push(VisitFormScreen(apiaryId: '${a['id']}')),
                  label: Text(s.t('ap_addVisit')),
                ),
              if (a['can_edit'] == true) ...[
                OutlinedButton.icon(
                  key: const Key('ap-edit'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _edit,
                  label: Text(s.t('ap_edit')),
                ),
                TextButton.icon(
                  key: const Key('ap-archive'),
                  icon: const Icon(Icons.archive_outlined),
                  onPressed: _archive,
                  label: Text(s.t('ap_archive')),
                ),
              ],
            ]),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(apiaryErrorText(context, _error!))),
            SectionTitle(s.t('ap_photos', {'n': '${_photos.length}'})),
            if (_photos.isEmpty)
              Text(s.t('ap_noPhotos'))
            else
              SizedBox(
                height: 120,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final (i, p) in _photos.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        label: s.t('ap_photoAlt', {'n': '${i + 1}'}),
                        child: NetImage('${p['url']}', height: 120, width: 160),
                      ),
                    ),
                ]),
              ),
            SectionTitle(s.t('ap_visits')),
            if (visits == null && _error == null)
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
            else if ((visits ?? const []).isEmpty)
              Text(s.t('ap_noVisits'))
            else
              for (final v in visits!) _VisitTile(v: v),
            if (_notes.isNotEmpty) ...[
              SectionTitle(s.t('ap_sensorNotes')),
              for (final n in _notes) CompactTile(icon: Icons.sensors, title: '${n['text'] ?? ''}', subtitle: dateTime(context, DateTime.tryParse('${n['created_at'] ?? ''}'))),
            ],
          ]),
        ),
      ),
    );
  }
}

class _VisitTile extends StatelessWidget {
  const _VisitTile({required this.v});
  final Map<String, dynamic> v;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    num? n(String k) => v[k] is num ? v[k] as num : num.tryParse('${v[k] ?? ''}');
    final parts = [
      if (v['colony_strength'] != null) s.t('ap_strength_${v['colony_strength']}'),
      if (v['queen_seen'] == true) s.t('ap_queenSeen'),
      if (v['queen_seen'] == false) s.t('ap_queenNotSeen'),
      if (v['temperament'] != null) s.t('ap_temper_${v['temperament']}'),
      if (n('harvest_honey_kg') != null) s.t('ap_honeyKg', {'kg': _kg(n('harvest_honey_kg')!)}),
      if (n('harvest_wax_kg') != null) s.t('ap_waxKg', {'kg': _kg(n('harvest_wax_kg')!)}),
      if (n('weight_kg') != null) s.t('ap_weightKg', {'kg': _kg(n('weight_kg')!)}),
      if (n('temperature_c') != null) s.t('ap_temperatureC', {'c': '${n('temperature_c')}'}),
    ];
    final text = [
      if (v['health_signs'] != null) '${v['health_signs']}',
      if (v['treatment'] != null) '${v['treatment']}',
      if (v['notes'] != null) '${v['notes']}',
    ];
    return Card(
      child: ListTile(
        title: Text('${_day(v['visited_on'])}${v['author_name'] != null ? ' · ${v['author_name']}' : ''}'),
        subtitle: Text([if (parts.isNotEmpty) parts.join(' · '), ...text].join('\n')),
      ),
    );
  }
}

// ── Formulaire d'un rucher ─────────────────────────────────────────────────────────────────────────────
class ApiaryFormScreen extends StatefulWidget {
  const ApiaryFormScreen({super.key, this.initial, this.corabeille = false});
  final Map<String, dynamic>? initial;
  final bool corabeille;
  @override
  State<ApiaryFormScreen> createState() => _ApiaryFormScreenState();
}

class _ApiaryFormScreenState extends State<ApiaryFormScreen> {
  late final i = widget.initial ?? const <String, dynamic>{};
  TextEditingController _c(String k) => TextEditingController(text: i[k] == null ? '' : '${i[k]}');
  late final _name = _c('name'), _commune = _c('commune'), _village = _c('village'), _lat = _c('lat'), _lng = _c('lng');
  late final _hives = TextEditingController(text: '${i['hive_count'] ?? 0}');
  late final _colonies = _c('active_colonies'), _flora = _c('flora'), _water = _c('water'), _notes = _c('notes');
  late final Set<String> _types = {for (final t in (i['hive_types'] is List ? i['hive_types'] as List : const [])) '$t'};
  late final List<String> _photos = [for (final p in (i['photos'] is List ? i['photos'] as List : const [])) '$p'];
  late String _installed = '${i['installed_on'] ?? ''}';
  late bool _public = i['public_map'] == true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _commune, _village, _lat, _lng, _hives, _colonies, _flora, _water, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
  bool get _ready => _name.text.trim().length >= 2 && _commune.text.trim().length >= 2;

  Future<void> _locate() async {
    final s = S.of(context);
    final p = await CourierTracker.currentPosition();
    if (!mounted) return;
    if (p == null) return _snack(context, s.t('ap_gpsDenied'));
    setState(() {
      _lat.text = p.latitude.toStringAsFixed(6);
      _lng.text = p.longitude.toStringAsFixed(6);
    });
  }

  Future<void> _addPhoto() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _photoTypes, maxBytes: 8 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('apiaryPhotoUpload', {'content_type': m.type}));
      await uploadToSlot(api, {'bucket': 'apiary-photos', 'path': slot['path'], 'token': slot['token']}, m);
      if (mounted) setState(() => _photos.add('${slot['uri']}'));
    } catch (e) {
      if (mounted) _snack(context, e is ApiError ? apiaryErrorText(context, e) : s.t('ap_err_upload_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_installed) ?? now,
      firstDate: DateTime(1990),
      lastDate: now,
    );
    if (d != null) setState(() => _installed = d.toIso8601String().substring(0, 10));
  }

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('apiarySave', {
        if (i['id'] != null) 'id': i['id'] else 'owner_kind': widget.corabeille ? 'corabeille' : 'member',
        'name': _name.text.trim(),
        'commune': _commune.text.trim(),
        'village': _village.text.trim(),
        'lat': _num(_lat),
        'lng': _num(_lng),
        'installed_on': _installed,
        'hive_count': int.tryParse(_hives.text.trim()) ?? 0,
        'hive_types': [for (final t in kHiveTypes) if (_types.contains(t)) t],
        'active_colonies': int.tryParse(_colonies.text.trim()),
        'flora': _flora.text.trim(),
        'water': _water.text.trim(),
        'notes': _notes.text.trim(),
        'photos': _photos,
        'public_map': _public,
      });
      if (!mounted) return;
      _snack(context, s.t('ap_saved'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, apiaryErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget field(String key, TextEditingController c, String label, {int lines = 1, int? max, TextInputType? type}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            key: Key(key),
            controller: c,
            maxLines: lines,
            maxLength: max,
            keyboardType: type,
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
        );
    const decimal = TextInputType.numberWithOptions(decimal: true, signed: true);
    return Scaffold(
      appBar: AppBar(title: Text(s.t(i['id'] != null ? 'ap_editTitle' : (widget.corabeille ? 'ap_newCorabeille' : 'ap_newTitle')))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        field('ap-f-name', _name, s.t('ap_name'), max: 120),
        field('ap-f-commune', _commune, s.t('ap_commune'), max: 120),
        field('ap-f-village', _village, s.t('ap_village'), max: 120),
        ListTile(
          key: const Key('ap-f-installed'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(s.t('ap_installedOnLabel')),
          subtitle: Text(_installed.isEmpty ? '—' : _day(_installed)),
          onTap: _pickDate,
        ),
        Text(s.t('ap_position'), style: Theme.of(context).textTheme.titleSmall),
        Row(children: [
          Expanded(child: field('ap-f-lat', _lat, s.t('ap_lat'), type: decimal)),
          const SizedBox(width: 8),
          Expanded(child: field('ap-f-lng', _lng, s.t('ap_lng'), type: decimal)),
        ]),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(key: const Key('ap-f-gps'), icon: const Icon(Icons.my_location), onPressed: _locate, label: Text(s.t('ap_useGps'))),
        ),
        Text(s.t('ap_positionPrivate'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: field('ap-f-hives', _hives, s.t('ap_hiveCount'), type: TextInputType.number)),
          const SizedBox(width: 8),
          Expanded(child: field('ap-f-colonies', _colonies, s.t('ap_activeColonies'), type: TextInputType.number)),
        ]),
        Text(s.t('ap_hiveTypes'), style: Theme.of(context).textTheme.titleSmall),
        Wrap(spacing: 8, children: [
          for (final t in kHiveTypes)
            FilterChip(
              key: Key('ap-f-type-$t'),
              label: Text(s.t('ap_hive_$t')),
              selected: _types.contains(t),
              onSelected: (v) => setState(() => v ? _types.add(t) : _types.remove(t)),
            ),
        ]),
        const SizedBox(height: 12),
        field('ap-f-flora', _flora, s.t('ap_flora'), lines: 2, max: 2000),
        field('ap-f-water', _water, s.t('ap_water'), max: 500),
        field('ap-f-notes', _notes, s.t('ap_notes'), lines: 3, max: 4000),
        Text(s.t('ap_photos', {'n': '${_photos.length}'}), style: Theme.of(context).textTheme.titleSmall),
        Text(s.t('ap_photosPrivate'), style: Theme.of(context).textTheme.bodySmall),
        Wrap(spacing: 8, children: [
          for (final p in _photos)
            InputChip(label: Text(p.split('/').last), onDeleted: () => setState(() => _photos.remove(p))),
          if (_photos.length < 12)
            ActionChip(key: const Key('ap-f-photo'), avatar: const Icon(Icons.add_a_photo_outlined), label: Text(s.t('ap_addPhoto')), onPressed: _busy ? null : _addPhoto),
        ]),
        SwitchListTile(
          key: const Key('ap-f-public'),
          contentPadding: EdgeInsets.zero,
          value: _public,
          onChanged: (v) => setState(() => _public = v),
          title: Text(s.t('ap_publicMap')),
        ),
        const SizedBox(height: 8),
        FilledButton(key: const Key('ap-f-save'), onPressed: _busy || !_ready ? null : _save, child: Text(s.t('ap_save'))),
      ]),
    );
  }
}

// ── Nouvelle visite ────────────────────────────────────────────────────────────────────────────────────
class VisitFormScreen extends StatefulWidget {
  const VisitFormScreen({super.key, required this.apiaryId});
  final String apiaryId;
  @override
  State<VisitFormScreen> createState() => _VisitFormScreenState();
}

class _VisitFormScreenState extends State<VisitFormScreen> {
  String _date = DateTime.now().toIso8601String().substring(0, 10);
  String? _strength;
  bool? _queen;
  String? _temper;
  final _brood = TextEditingController(), _feeding = TextEditingController(), _health = TextEditingController();
  final _treatment = TextEditingController(), _honey = TextEditingController(), _wax = TextEditingController();
  final _weight = TextEditingController(), _temp = TextEditingController(), _notes = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_brood, _feeding, _health, _treatment, _honey, _wax, _weight, _temp, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
  String? _t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    final payload = <String, dynamic>{
      'apiary_id': widget.apiaryId,
      'visited_on': _date,
      'colony_strength': _strength,
      'queen_seen': _queen,
      'brood': _t(_brood),
      'temperament': _temper,
      'health_signs': _t(_health),
      'treatment': _t(_treatment),
      'feeding': _t(_feeding),
      'harvest_honey_kg': _n(_honey),
      'harvest_wax_kg': _n(_wax),
      'weight_kg': _n(_weight),
      'temperature_c': _n(_temp),
      'notes': _t(_notes),
    }..removeWhere((_, v) => v == null);
    try {
      await AppScope.of(context).api.fn('apiaryVisitAdd', payload);
      if (!mounted) return;
      _snack(context, s.t('ap_visitSaved'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, apiaryErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget field(String key, TextEditingController c, String label, {bool number = false, int lines = 1}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            key: Key(key),
            controller: c,
            maxLines: lines,
            keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          ),
        );
    Widget choice(String key, String label, String? value, List<String> values, String prefix, ValueChanged<String?> on) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            key: Key(key),
            initialValue: value,
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('—')),
              for (final v in values) DropdownMenuItem(value: v, child: Text(s.t('$prefix$v'))),
            ],
            onChanged: on,
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ap_visitTitle'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        ListTile(
          key: const Key('av-date'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(s.t('ap_visitDate')),
          subtitle: Text(_day(_date)),
          onTap: () async {
            final now = DateTime.now();
            final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(_date) ?? now, firstDate: DateTime(2000), lastDate: now);
            if (d != null) setState(() => _date = d.toIso8601String().substring(0, 10));
          },
        ),
        choice('av-strength', s.t('ap_strength'), _strength, ['faible', 'moyenne', 'forte'], 'ap_strength_', (v) => setState(() => _strength = v)),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<bool>(
            isExpanded: true,
            key: const Key('av-queen'),
            initialValue: _queen,
            decoration: InputDecoration(labelText: s.t('ap_queen'), border: const OutlineInputBorder()),
            items: [
              const DropdownMenuItem<bool>(value: null, child: Text('—')),
              DropdownMenuItem(value: true, child: Text(s.t('ap_yes'))),
              DropdownMenuItem(value: false, child: Text(s.t('ap_no'))),
            ],
            onChanged: (v) => setState(() => _queen = v),
          ),
        ),
        choice('av-temper', s.t('ap_temperament'), _temper, ['calme', 'nerveuse', 'agressive'], 'ap_temper_', (v) => setState(() => _temper = v)),
        field('av-brood', _brood, s.t('ap_brood')),
        field('av-feeding', _feeding, s.t('ap_feeding')),
        field('av-health', _health, s.t('ap_health'), lines: 2),
        field('av-treatment', _treatment, s.t('ap_treatment')),
        Row(children: [
          Expanded(child: field('av-honey', _honey, s.t('ap_honey'), number: true)),
          const SizedBox(width: 8),
          Expanded(child: field('av-wax', _wax, s.t('ap_wax'), number: true)),
        ]),
        Row(children: [
          Expanded(child: field('av-weight', _weight, s.t('ap_weight'), number: true)),
          const SizedBox(width: 8),
          Expanded(child: field('av-temp', _temp, s.t('ap_temperature'), number: true)),
        ]),
        Text(s.t('ap_manualNote'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        field('av-notes', _notes, s.t('ap_notes'), lines: 3),
        FilledButton(key: const Key('av-save'), onPressed: _busy ? null : _save, child: Text(s.t('ap_visitSave'))),
      ]),
    );
  }
}
