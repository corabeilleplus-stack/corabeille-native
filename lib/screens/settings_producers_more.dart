// Réglages › Producteurs, suite (14/12/2026, plan unifié lot 3) : mêmes fonctions que le centre
// de réglages du site, réservées à l'administration (le serveur refuse les autres) —
// produits réservés à CORABEILLE (producerReservedGet/Save), zones de production (portée par
// défaut et paliers selon la réputation : producerZoneSettingsSave ; types de production, portée,
// activation : producerTypeSave ; plafonds par commune, département ou pays : producerQuotaSave ;
// tableau producerZoneBoard), pièces obligatoires (producerComplianceGet/Save), paliers de
// parrainage (producerReferralSettingsGet/Save). Dans un dossier : conflits de zone et exception
// motivée (producerZoneConflicts, producerZoneException).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

const _cats = ['ruche', 'agricole', 'transforme', 'intrants'];

num? _num(String v) => v.trim().isEmpty ? null : num.tryParse(v.trim().replaceAll(',', '.'));
String _txt(Object? v) => v == null ? '' : '$v';

Future<bool> _call(BuildContext context, String fn, Map<String, dynamic> body) async {
  final s = S.of(context);
  final m = ScaffoldMessenger.of(context);
  try {
    await AppScope.of(context).api.fn(fn, body);
    m.showSnackBar(SnackBar(content: Text(s.t('bm_saved'))));
    return true;
  } catch (e) {
    if (context.mounted) m.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    return false;
  }
}

/// Charge une fois puis garde l'état ; [load] renvoie null si la fonction n'est pas prête.
mixin _Loader<T extends StatefulWidget> on State<T> {
  Map<String, dynamic>? data;
  bool _started = false;
  String get fn;
  void apply(Map<String, dynamic> d) {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(reload());
    }
  }

  Future<void> reload() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn(fn, {}));
      if (!mounted) return;
      setState(() {
        data = d;
        apply(d);
      });
    } catch (_) {
      if (mounted) setState(() => data = const {'ready': false});
    }
  }
}

// ── Produits réservés ─────────────────────────────────────────────────────────────────────

class ReservedProductsSettings extends StatefulWidget {
  const ReservedProductsSettings({super.key});
  @override
  State<ReservedProductsSettings> createState() => _ReservedProductsSettingsState();
}

class _ReservedProductsSettingsState extends State<ReservedProductsSettings> with _Loader {
  final _sel = <String>{};
  final _words = TextEditingController();
  @override
  String get fn => 'producerReservedGet';
  @override
  void apply(Map<String, dynamic> d) {
    _sel
      ..clear()
      ..addAll([for (final c in (d['categories'] as List? ?? const [])) '$c']);
    _words.text = [for (final w in (d['words'] as List? ?? const [])) '$w'].join(', ');
  }

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = data;
    if (d == null || d['ready'] == false || d.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('spm_reserved')),
      Text(s.t('spm_reservedHelp'), style: Theme.of(context).textTheme.bodySmall),
      Wrap(spacing: 8, children: [
        for (final k in _cats)
          FilterChip(
            key: Key('spm-res-$k'),
            selected: _sel.contains(k),
            label: Text(s.t('sp_cat_$k')),
            onSelected: (v) => setState(() => v ? _sel.add(k) : _sel.remove(k)),
          ),
      ]),
      TextField(key: const Key('spm-words'), controller: _words, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: s.t('spm_words'))),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          key: const Key('spm-res-save'),
          onPressed: () async {
            final words = _words.text.split(RegExp(r'[,\n]')).map((w) => w.trim()).where((w) => w.length >= 2).toList();
            if (await _call(context, 'producerReservedSave', {'categories': _sel.toList(), 'words': words})) await reload();
          },
          child: Text(s.t('save')),
        ),
      ),
    ]);
  }
}

// ── Zones de production ───────────────────────────────────────────────────────────────────

class ZoneAdminSettings extends StatefulWidget {
  const ZoneAdminSettings({super.key});
  @override
  State<ZoneAdminSettings> createState() => _ZoneAdminSettingsState();
}

class _ZoneAdminSettingsState extends State<ZoneAdminSettings> with _Loader {
  final _km = TextEditingController();
  final _tiers = <Map<String, TextEditingController>>[];
  static const _tierKeys = ['factor', 'min_rating', 'max_rating', 'min_reviews', 'min_admin'];

  @override
  String get fn => 'producerZoneBoard';

  @override
  void apply(Map<String, dynamic> d) {
    final st = jsonMap(d['settings']);
    _km.text = _txt(st['default_km']);
    for (final t in _tiers) {
      for (final c in t.values) {
        c.dispose();
      }
    }
    _tiers
      ..clear()
      ..addAll([
        for (final t in jsonList(st['tiers'])) {for (final k in _tierKeys) k: TextEditingController(text: _txt(t[k]))},
      ]);
  }

  @override
  void dispose() {
    _km.dispose();
    for (final t in _tiers) {
      for (final c in t.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _saveReach() async {
    final tiers = [
      for (final t in _tiers)
        {
          for (final k in _tierKeys)
            if (_num(t[k]!.text) != null) k: (k == 'min_reviews' || k == 'min_admin') ? _num(t[k]!.text)!.round() : _num(t[k]!.text),
        },
    ].where((t) => t['factor'] != null).toList();
    if (await _call(context, 'producerZoneSettingsSave', {'default_km': _num(_km.text), 'tiers': tiers})) await reload();
  }

  Future<void> _addType() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => const _TypeSheet());
    if (v == null || !mounted) return;
    if (await _call(context, 'producerTypeSave', v)) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = data;
    if (d == null || d['ready'] == false || d.isEmpty) return const SizedBox.shrink();
    final types = jsonList(d['types']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('spm_zones')),
      Text(s.t('spm_zonesHelp'), style: Theme.of(context).textTheme.bodySmall),
      TextField(
        key: const Key('spm-km'),
        controller: _km,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: s.t('spm_defaultKm'), hintText: s.t('spm_noLimit')),
      ),
      for (var i = 0; i < _tiers.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final k in _tierKeys)
                SizedBox(
                  width: 130,
                  child: TextField(
                    controller: _tiers[i][k],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: s.t('spm_tier_$k')),
                  ),
                ),
              TextButton(onPressed: () => setState(() => _tiers.removeAt(i)), child: Text(s.t('sp_remove'))),
            ]),
          ),
        ),
      Wrap(spacing: 8, children: [
        OutlinedButton(
          onPressed: () => setState(() => _tiers.add({for (final k in _tierKeys) k: TextEditingController(text: k == 'factor' ? '1.5' : '')})),
          child: Text(s.t('spm_addTier')),
        ),
        FilledButton.tonal(key: const Key('spm-reach-save'), onPressed: _saveReach, child: Text(s.t('spm_saveReach'))),
      ]),
      const SizedBox(height: 8),
      for (final ty in types)
        _TypeCard(
          key: Key('spm-type-${ty['id']}'),
          ty: ty,
          communes: [for (final c in jsonList(d['communes'])) '${c['name']}'],
          departements: [for (final x in (d['departements'] as List? ?? const [])) '$x'],
          onChanged: reload,
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(key: const Key('spm-type-add'), onPressed: _addType, icon: const Icon(Icons.add), label: Text(s.t('spm_addType'))),
      ),
    ]);
  }
}

class _TypeCard extends StatefulWidget {
  const _TypeCard({super.key, required this.ty, required this.communes, required this.departements, required this.onChanged});
  final Map<String, dynamic> ty;
  final List<String> communes;
  final List<String> departements;
  final Future<void> Function() onChanged;
  @override
  State<_TypeCard> createState() => _TypeCardState();
}

class _TypeCardState extends State<_TypeCard> {
  late final _reach = TextEditingController(text: _txt(widget.ty['reach_km']));
  final _max = TextEditingController();
  String _level = 'commune';
  String? _zone;

  @override
  void dispose() {
    _reach.dispose();
    _max.dispose();
    super.dispose();
  }

  Future<void> _save(String fn, Map<String, dynamic> v) async {
    if (await _call(context, fn, v)) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ty = widget.ty;
    final id = ty['id'];
    final zones = _level == 'commune' ? widget.communes : widget.departements;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${ty['label'] ?? ''} · ${s.t('sp_cat_${ty['category'] ?? 'agricole'}')}${ty['active'] == false ? ' · ${s.t('spm_inactive')}' : ''}', style: Theme.of(context).textTheme.titleSmall),
          if (asInt(ty['waiting']) > 0) Text(s.t('spm_waiting', {'n': '${ty['waiting']}'})),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _reach,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: s.t('spm_typeKm'), hintText: s.t('spm_byDefault')),
              ),
            ),
            TextButton(onPressed: () => _save('producerTypeSave', {'id': id, 'reach_km': _num(_reach.text)}), child: Text(s.t('save'))),
            TextButton(
              key: Key('spm-type-active-$id'),
              onPressed: () => _save('producerTypeSave', {'id': id, 'active': ty['active'] == false}),
              child: Text(s.t(ty['active'] == false ? 'spm_activate' : 'spm_deactivate')),
            ),
          ]),
          for (final z in jsonList(ty['zones']))
            Text(s.t('spm_zoneLine', {'c': '${z['commune'] ?? '—'}${z['departement'] != null ? ' (${z['departement']})' : ''}', 'p': '${z['producers'] ?? 0}', 'v': '${z['sales_90d'] ?? 0}'})),
          for (final q in jsonList(ty['quotas']))
            Row(children: [
              Expanded(child: Text('${s.t('spm_level_${q['level']}')} ${q['zone'] ?? ''} : ${s.t('spm_maxN', {'n': '${q['max']}'})}')),
              TextButton(
                onPressed: () => _save('producerQuotaSave', {'type_id': id, 'level': q['level'], 'zone': q['level'] == 'pays' ? null : q['zone'], 'max': null}),
                child: Text(s.t('sp_remove')),
              ),
            ]),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            DropdownButton<String>(
              value: _level,
              items: [for (final l in const ['commune', 'departement', 'pays']) DropdownMenuItem(value: l, child: Text(s.t('spm_level_$l')))],
              onChanged: (v) => setState(() => (_level = v ?? _level, _zone = null)),
            ),
            if (_level != 'pays')
              DropdownButton<String>(
                value: _zone,
                hint: const Text('—'),
                items: [for (final z in zones) DropdownMenuItem(value: z, child: Text(z))],
                onChanged: (v) => setState(() => _zone = v),
              ),
            SizedBox(
              width: 90,
              child: TextField(controller: _max, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('spm_max'))),
            ),
            TextButton(
              key: Key('spm-quota-$id'),
              onPressed: int.tryParse(_max.text.trim()) == null || (_level != 'pays' && _zone == null)
                  ? null
                  : () => _save('producerQuotaSave', {'type_id': id, 'level': _level, 'zone': _level == 'pays' ? null : _zone, 'max': int.parse(_max.text.trim())}),
              child: Text(s.t('spm_setQuota')),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _TypeSheet extends StatefulWidget {
  const _TypeSheet();
  @override
  State<_TypeSheet> createState() => _TypeSheetState();
}

class _TypeSheetState extends State<_TypeSheet> {
  String _cat = 'agricole';
  final _label = TextEditingController();
  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('spm_addType'), style: Theme.of(context).textTheme.titleMedium),
        DropdownButtonFormField<String>(
          initialValue: _cat,
          decoration: InputDecoration(labelText: s.t('spm_category')),
          items: [for (final c in _cats) DropdownMenuItem(value: c, child: Text(s.t('sp_cat_$c')))],
          onChanged: (v) => setState(() => _cat = v ?? _cat),
        ),
        TextField(key: const Key('spm-type-label'), controller: _label, maxLength: 80, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('spm_typeName'))),
        FilledButton(
          key: const Key('spm-type-ok'),
          onPressed: _label.text.trim().length < 2 ? null : () => Navigator.pop(context, {'category': _cat, 'label': _label.text.trim()}),
          child: Text(s.t('save')),
        ),
      ]),
    );
  }
}

// ── Pièces obligatoires ───────────────────────────────────────────────────────────────────

class ComplianceSettingsSection extends StatefulWidget {
  const ComplianceSettingsSection({super.key});
  @override
  State<ComplianceSettingsSection> createState() => _ComplianceSettingsSectionState();
}

class _ComplianceSettingsSectionState extends State<ComplianceSettingsSection> with _Loader {
  final _req = <String>{};
  final _days = TextEditingController();
  @override
  String get fn => 'producerComplianceGet';
  @override
  void apply(Map<String, dynamic> d) {
    _req
      ..clear()
      ..addAll([for (final k in (d['required'] as List? ?? const [])) '$k']);
    _days.text = _txt(d['alert_days']);
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = data;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('spm_compliance')),
      for (final k in const ['ifu', 'identite', 'attestation'])
        CheckboxListTile(
          key: Key('spm-req-$k'),
          contentPadding: EdgeInsets.zero,
          value: _req.contains(k),
          title: Text(s.t('spm_doc_$k')),
          onChanged: (v) => setState(() => v == true ? _req.add(k) : _req.remove(k)),
        ),
      TextField(controller: _days, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('spm_alertDays'))),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          key: const Key('spm-comp-save'),
          onPressed: () async {
            final days = int.tryParse(_days.text.trim());
            if (await _call(context, 'producerComplianceSave', {'producer_required_docs': _req.toList(), 'producer_doc_alert_days': days})) await reload();
          },
          child: Text(s.t('save')),
        ),
      ),
    ]);
  }
}

// ── Parrainage ────────────────────────────────────────────────────────────────────────────

class ReferralTierSettings extends StatefulWidget {
  const ReferralTierSettings({super.key});
  @override
  State<ReferralTierSettings> createState() => _ReferralTierSettingsState();
}

class _ReferralTierSettingsState extends State<ReferralTierSettings> with _Loader {
  static const _fields = ['quota', 'min_rating', 'min_reviews', 'min_sales', 'min_admin'];
  final _base = TextEditingController();
  final _rows = <Map<String, TextEditingController>>[];
  @override
  String get fn => 'producerReferralSettingsGet';
  @override
  void apply(Map<String, dynamic> d) {
    _base.text = _txt(d['base']);
    _rows
      ..clear()
      ..addAll([
        for (final t in jsonList(d['tiers'])) {for (final k in _fields) k: TextEditingController(text: _txt(t[k]))},
      ]);
  }

  @override
  void dispose() {
    _base.dispose();
    for (final r in _rows) {
      for (final c in r.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  bool get _valid =>
      int.tryParse(_base.text.trim()) != null &&
      _rows.every((r) {
        final q = int.tryParse(r['quota']!.text.trim());
        return q != null && q >= 1 && q <= 10;
      });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = data;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('spm_referral')),
      Text(s.t('spm_referralHelp'), style: Theme.of(context).textTheme.bodySmall),
      TextField(key: const Key('spm-ref-base'), controller: _base, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('spm_refBase'))),
      for (var i = 0; i < _rows.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(s.t('spm_tierN', {'n': '${i + 1}'})),
              for (final k in _fields)
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _rows[i][k],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: s.t('spm_ref_$k')),
                  ),
                ),
              TextButton(onPressed: () => setState(() => _rows.removeAt(i)), child: Text(s.t('sp_remove'))),
            ]),
          ),
        ),
      Wrap(spacing: 8, children: [
        if (_rows.length < 6)
          OutlinedButton(onPressed: () => setState(() => _rows.add({for (final k in _fields) k: TextEditingController()})), child: Text(s.t('spm_addTier'))),
        FilledButton.tonal(
          key: const Key('spm-ref-save'),
          onPressed: !_valid
              ? null
              : () async {
                  final tiers = [
                    for (final r in _rows)
                      {
                        'quota': int.parse(r['quota']!.text.trim()),
                        for (final k in _fields.skip(1))
                          if (_num(r[k]!.text) != null) k: k == 'min_rating' ? _num(r[k]!.text) : _num(r[k]!.text)!.round(),
                      },
                  ];
                  if (await _call(context, 'producerReferralSettingsSave', {'referral_base_quota': int.parse(_base.text.trim()), 'referral_tiers': tiers})) await reload();
                },
          child: Text(s.t('save')),
        ),
      ]),
    ]);
  }
}

// ── Dossier : conflits de zone ────────────────────────────────────────────────────────────

String zoneConflictText(S s, Map<String, dynamic> c) => c['kind'] == 'zone'
    ? s.t('spm_conflictZone', {'t': '${c['type'] ?? ''}', 'km': '${c['reach_km'] ?? ''}'})
    : s.t('spm_conflictQuota', {'t': '${c['type'] ?? ''}', 'l': s.t('spm_level_${c['level'] ?? 'commune'}'), 'z': '${c['zone'] ?? ''}', 'm': '${c['max'] ?? ''}'});

class DossierZoneConflicts extends StatefulWidget {
  const DossierZoneConflicts({super.key, required this.producerId});
  final String producerId;
  @override
  State<DossierZoneConflicts> createState() => _DossierZoneConflictsState();
}

class _DossierZoneConflictsState extends State<DossierZoneConflicts> {
  List<Map<String, dynamic>> _items = const [];
  final _reason = TextEditingController();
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
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await AppScope.of(context).api.fn('producerZoneConflicts', {'producer_id': widget.producerId});
      if (mounted) setState(() => _items = r is List ? [for (final x in r) if (x is Map) Map<String, dynamic>.from(x)] : const []);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_items.isEmpty) return const SizedBox.shrink();
    return Card(
      key: const Key('dossier-zone'),
      color: const Color(0xFFFFF4DC),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('spm_conflictTitle'), style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87)),
          for (final c in _items)
            Row(children: [
              Expanded(child: Text(zoneConflictText(s, c), style: const TextStyle(color: Colors.black87))),
              TextButton(
                key: Key('zone-grant-${c['type_id']}'),
                onPressed: _reason.text.trim().length < 5
                    ? null
                    : () async {
                        if (await _call(context, 'producerZoneException', {'producer_id': widget.producerId, 'type_id': c['type_id'], 'reason': _reason.text.trim()})) {
                          _reason.clear();
                          await _load();
                        }
                      },
                child: Text(s.t('spm_grant')),
              ),
            ]),
          TextField(key: const Key('zone-reason'), controller: _reason, maxLength: 500, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('spm_exceptionReason'))),
        ]),
      ),
    );
  }
}
