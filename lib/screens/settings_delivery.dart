// Réglages › Livraison et livreurs dans l'application (propriétaire, 09/12/2026, deuxième vague).
// Mêmes fonctions que la rubrique du site (AdminFleet.FleetSettingsSection et CourierPolicyPanel) :
// fleetBoard (répartition, point de départ, tarifs), fleetSaveSettings, fleetSaveRate,
// courierPolicyGet / courierPolicySave (photo obligatoire, plafonds de bien-être),
// courierRhythmPolicySave (jour / nuit, repos). Lecture : administration, boutique, opérations ;
// modification : administration (le serveur décide). Identité confirmée avant chaque changement.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../ui/common.dart';
import 'staff_settings.dart';
import '../core/json.dart';
import '../ui/sectioned_list.dart';
import '../theme.dart';

const kVehicles = [
  'pied',
  'velo',
  'moto',
  'tricycle',
  'voiture',
  'camionnette',
];

String vehicleLabel(S s, String v) => s.has('veh_$v') ? s.t('veh_$v') : v;

class DeliverySettings extends StatefulWidget {
  const DeliverySettings({super.key, required this.poll});
  final bool poll;
  @override
  State<DeliverySettings> createState() => _DeliverySettingsState();
}

class _DeliverySettingsState extends State<DeliverySettings>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? _board;
  Map<String, dynamic>? _policy;
  bool _policyEdit = false;
  Object? _error;
  bool _dirty = false;
  bool _saving = false;

  final _c = {
    for (final k in [
      'origin_label',
      'origin_lat',
      'origin_lng',
      'road_factor',
      'offer_radius_km',
      'max_active_jobs',
      'position_fresh_minutes',
      'round_to_xof',
      'code_max_attempts',
      'max_hours_day',
      'break_after_hours',
      'break_minutes',
      'max_jobs_day',
      'max_hours_week',
      'min_rest_hours',
    ])
      k: TextEditingController(),
  };
  bool _requirePhoto = false;
  bool _shifts = false;
  String _dayStart = '06:00';
  String _dayEnd = '22:00';

  @override
  bool get dirty => _dirty || _saving;
  @override
  bool get pollEnabled => widget.poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => startLive());
  }

  @override
  void dispose() {
    stopLive();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _txt(dynamic v) => v == null ? '' : '$v';

  @override
  Future<void> reload() async {
    final api = AppScope.of(context).api;
    try {
      final b = jsonMap(await api.fn('fleetBoard', {}));
      Map<String, dynamic>? pol;
      try {
        pol = jsonMap(await api.fn('courierPolicyGet', {}));
      } catch (_) {}
      if (!mounted || _dirty) return;
      final st = jsonMap(b['settings']);
      final p = jsonMap(pol?['policy']);
      setState(() {
        _board = b;
        _policy = pol?['ready'] == true ? p : null;
        _policyEdit = pol?['can_edit'] == true;
        _c['origin_label']!.text = _txt(st['origin_label']);
        _c['origin_lat']!.text = _txt(st['origin_lat']);
        _c['origin_lng']!.text = _txt(st['origin_lng']);
        _c['road_factor']!.text = _txt(st['road_factor'] ?? 1.3);
        _c['offer_radius_km']!.text = _txt(st['offer_radius_km'] ?? 8);
        _c['max_active_jobs']!.text = _txt(st['max_active_jobs'] ?? 2);
        _c['position_fresh_minutes']!.text = _txt(
          st['position_fresh_minutes'] ?? 10,
        );
        _c['round_to_xof']!.text = _txt(st['round_to_xof'] ?? 50);
        _c['code_max_attempts']!.text = _txt(st['code_max_attempts'] ?? 5);
        for (final k in [
          'max_hours_day',
          'break_after_hours',
          'break_minutes',
          'max_jobs_day',
          'max_hours_week',
          'min_rest_hours',
        ]) {
          _c[k]!.text = _txt(p[k]);
        }
        _requirePhoto = p['require_photo'] == true;
        _shifts = p['shifts_enabled'] == true;
        _dayStart = p['day_start'] == null
            ? '06:00'
            : '${p['day_start']}'.substring(0, 5);
        _dayEnd = p['day_end'] == null
            ? '22:00'
            : '${p['day_end']}'.substring(0, 5);
        _error = null;
      });
    } catch (e) {
      if (mounted && _board == null) setState(() => _error = e);
    }
  }

  void _touch() => setState(() => _dirty = true);

  num? _num(String k) => num.tryParse(_c[k]!.text.trim().replaceAll(',', '.'));

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _locate() async {
    final s = S.of(context);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _say(s.t('positionDenied'));
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      setState(() {
        _c['origin_lat']!.text = p.latitude.toStringAsFixed(6);
        _c['origin_lng']!.text = p.longitude.toStringAsFixed(6);
        _dirty = true;
      });
      _say(s.t('set_d_located', {'m': '${p.accuracy.round()}'}));
    } catch (_) {
      _say(s.t('positionDenied'));
    }
  }

  /// Valeurs vérifiées comme sur le serveur (bornes du site) ; null = saisie à corriger.
  Map<String, dynamic>? _settingsBody() {
    final lat = _num('origin_lat');
    final lng = _num('origin_lng');
    final checks = <String, (num, num, bool)>{
      'road_factor': (1, 3, false),
      'offer_radius_km': (0.5, 100, false),
      'max_active_jobs': (1, 10, true),
      'position_fresh_minutes': (1, 120, true),
      'round_to_xof': (1, 1000, true),
      'code_max_attempts': (3, 10, true),
    };
    final out = <String, dynamic>{
      'origin_label': _c['origin_label']!.text.trim().isEmpty
          ? null
          : _c['origin_label']!.text.trim(),
      'origin_lat': lat,
      'origin_lng': lng,
    };
    if ((lat != null && (lat < -90 || lat > 90)) ||
        (lng != null && (lng < -180 || lng > 180))) {
      return null;
    }
    for (final e in checks.entries) {
      final v = _num(e.key);
      if (v == null ||
          v < e.value.$1 ||
          v > e.value.$2 ||
          (e.value.$3 && v != v.roundToDouble())) {
        return null;
      }
      out[e.key] = e.value.$3 ? v.toInt() : v;
    }
    return out;
  }

  Map<String, dynamic>? _policyBody() {
    num? opt(String k, num min, num max, {bool integer = false}) {
      final t = _c[k]!.text.trim();
      if (t.isEmpty) return null;
      final v = _num(k);
      if (v == null ||
          v < min ||
          v > max ||
          (integer && v != v.roundToDouble())) {
        throw RangeError(k);
      }
      return integer ? v.toInt() : v;
    }

    try {
      return {
        'require_photo': _requirePhoto,
        'max_hours_day': opt('max_hours_day', 0.5, 24),
        'break_after_hours': opt('break_after_hours', 0.5, 24),
        'break_minutes': opt('break_minutes', 5, 240, integer: true),
        'max_jobs_day': opt('max_jobs_day', 1, 200, integer: true),
        'max_hours_week': opt('max_hours_week', 1, 168),
      };
    } on RangeError {
      return null;
    }
  }

  Map<String, dynamic>? _rhythmBody() {
    final t = _c['min_rest_hours']!.text.trim();
    final rest = t.isEmpty ? null : _num('min_rest_hours');
    if (t.isNotEmpty && (rest == null || rest < 6 || rest > 16)) return null;
    if (_dayStart.compareTo(_dayEnd) >= 0) return null;
    return {
      'shifts_enabled': _shifts,
      'day_start': _dayStart,
      'day_end': _dayEnd,
      'min_rest_hours': rest,
    };
  }

  Future<void> _save() async {
    final s = S.of(context);
    final settings = _settingsBody();
    final policy = _policy != null && _policyEdit
        ? _policyBody()
        : const <String, dynamic>{};
    final rhythm = _policy != null && _policyEdit
        ? _rhythmBody()
        : const <String, dynamic>{};
    if (settings == null || policy == null || rhythm == null) {
      _say(s.t('set_d_rule'));
      return;
    }
    final api = AppScope.of(context).api;
    setState(() => _saving = true);
    var ok = await saveWithIdentity(context, 'fleetSaveSettings', settings);
    if (ok && _policy != null && _policyEdit) {
      try {
        await api.fn('courierPolicySave', policy);
        await api.fn('courierRhythmPolicySave', rhythm);
      } catch (e) {
        ok = false;
        if (mounted) _say(errorText(context, e));
      }
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) unawaited(reload());
  }

  Future<void> _toggleDispatch(bool on) async {
    setState(() => _saving = true);
    final ok = await saveWithIdentity(context, 'fleetSaveSettings', {
      'enabled': on,
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) unawaited(reload());
  }

  Future<void> _editRate(Map<String, dynamic>? rate) async {
    final used = {
      for (final r in jsonList(_board?['rates'])) '${r['vehicle']}',
    };
    final v = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RateDialog(rate: rate, used: used),
    );
    if (v == null || !mounted) return;
    setState(() => _saving = true);
    final ok = await saveWithIdentity(context, 'fleetSaveRate', v);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) unawaited(reload());
  }

  Future<void> _pickTime(bool start) async {
    final cur = start ? _dayStart : _dayEnd;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(cur.substring(0, 2)),
        minute: int.parse(cur.substring(3, 5)),
      ),
    );
    if (t == null) return;
    final v =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() {
      start ? _dayStart = v : _dayEnd = v;
      _dirty = true;
    });
  }

  Widget _field(
    String k,
    String label,
    bool enabled, {
    String? unit,
    String? hint,
  }) => TextField(
    key: Key('set-d-$k'),
    controller: _c[k],
    enabled: enabled,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      helperText: hint,
    ),
    onChanged: (_) => _touch(),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final b = _board;
    if (b == null) return const Center(child: CircularProgressIndicator());
    final e = b['can_edit_rules'] == true;
    final st = jsonMap(b['settings']);
    final rates = jsonList(b['rates']);
    final hasOrigin = st['origin_lat'] != null && st['origin_lng'] != null;
    final hasRate = rates.any((r) => r['active'] == true);
    final on = st['enabled'] == true;
    return SectionedList(
      children: [
        if (!e) readOnlyNote(context),
        SwitchListTile(
          key: const Key('set-d-enabled'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_d_dispatch')),
          subtitle: Text(
            on ? s.t('set_d_dispatchOn') : s.t('set_d_dispatchOff'),
          ),
          value: on,
          onChanged: e && !_saving && (on || (hasOrigin && hasRate))
              ? _toggleDispatch
              : null,
        ),
        if (!on && (!hasOrigin || !hasRate))
          Text(s.t('set_d_needs'), style: t.bodySmall),
        const Divider(height: 28),
        Text(s.t('set_d_rates'), style: t.titleMedium),
        Text(s.t('set_d_ratesHint'), style: t.bodySmall),
        for (final r in rates)
          ListTile(
            key: Key('set-d-rate-${r['vehicle']}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              r['active'] == true ? Icons.check_circle : Icons.pause_circle,
              color: r['active'] == true
                  ? Status.success(context)
                  : Colors.grey,
            ),
            title: Text(vehicleLabel(s, '${r['vehicle']}')),
            subtitle: Text(
              s.t('set_d_rateLine', {
                'base': fcfa(context, (r['base_xof'] as num?)?.toInt()),
                'km': fcfa(context, (r['per_km_xof'] as num?)?.toInt()),
                'share': '${r['courier_share_percent'] ?? 0}',
              }),
            ),
            trailing: e ? const Icon(Icons.edit) : null,
            onTap: e ? () => _editRate(r) : null,
          ),
        if (e && rates.length < kVehicles.length)
          OutlinedButton.icon(
            key: const Key('set-d-newRate'),
            onPressed: () => _editRate(null),
            icon: const Icon(Icons.add),
            label: Text(s.t('set_d_newRate')),
          ),
        const Divider(height: 28),
        Text(s.t('set_d_origin'), style: t.titleMedium),
        TextField(
          key: const Key('set-d-origin_label'),
          controller: _c['origin_label'],
          enabled: e,
          maxLength: 200,
          decoration: InputDecoration(labelText: s.t('set_d_originLabel')),
          onChanged: (_) => _touch(),
        ),
        Row(
          children: [
            Expanded(child: _field('origin_lat', s.t('set_d_lat'), e)),
            const SizedBox(width: 8),
            Expanded(child: _field('origin_lng', s.t('set_d_lng'), e)),
          ],
        ),
        if (e)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _locate,
              icon: const Icon(Icons.my_location),
              label: Text(s.t('set_d_here')),
            ),
          ),
        const SizedBox(height: 8),
        Text(s.t('set_d_rules'), style: t.titleMedium),
        _field('road_factor', s.t('set_d_road'), e, hint: '1 – 3'),
        _field('offer_radius_km', s.t('set_d_radius'), e, unit: 'km'),
        _field('max_active_jobs', s.t('set_d_maxJobs'), e),
        _field('position_fresh_minutes', s.t('set_d_fresh'), e, unit: 'min'),
        _field('round_to_xof', s.t('set_d_round'), e, unit: 'FCFA'),
        _field('code_max_attempts', s.t('set_d_attempts'), e, hint: '3 – 10'),
        if (_policy != null) ...[
          const Divider(height: 28),
          Text(s.t('set_d_policy'), style: t.titleMedium),
          Text(s.t('set_d_policyHint'), style: t.bodySmall),
          SwitchListTile(
            key: const Key('set-d-photo'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('set_d_photo')),
            value: _requirePhoto,
            onChanged: _policyEdit
                ? (v) => setState(() {
                    _requirePhoto = v;
                    _dirty = true;
                  })
                : null,
          ),
          _field(
            'max_hours_day',
            s.t('set_d_hoursDay'),
            _policyEdit,
            unit: 'h',
          ),
          _field(
            'break_after_hours',
            s.t('set_d_breakAfter'),
            _policyEdit,
            unit: 'h',
          ),
          _field(
            'break_minutes',
            s.t('set_d_breakMin'),
            _policyEdit,
            unit: 'min',
          ),
          _field('max_jobs_day', s.t('set_d_jobsDay'), _policyEdit),
          _field(
            'max_hours_week',
            s.t('set_d_hoursWeek'),
            _policyEdit,
            unit: 'h',
          ),
          SwitchListTile(
            key: const Key('set-d-shifts'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('set_d_shifts')),
            value: _shifts,
            onChanged: _policyEdit
                ? (v) => setState(() {
                    _shifts = v;
                    _dirty = true;
                  })
                : null,
          ),
          Row(
            children: [
              Expanded(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('set_d_dayStart')),
                  subtitle: Text(_dayStart),
                  onTap: _policyEdit ? () => _pickTime(true) : null,
                ),
              ),
              Expanded(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('set_d_dayEnd')),
                  subtitle: Text(_dayEnd),
                  onTap: _policyEdit ? () => _pickTime(false) : null,
                ),
              ),
            ],
          ),
          _field(
            'min_rest_hours',
            s.t('set_d_rest'),
            _policyEdit,
            unit: 'h',
            hint: '6 – 16',
          ),
        ],
        const SizedBox(height: 16),
        if (e)
          FilledButton(
            key: const Key('set-save'),
            onPressed: _dirty && !_saving ? _save : null,
            child: Text(s.t('save')),
          ),
      ],
    );
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({required this.rate, required this.used});
  final Map<String, dynamic>? rate;
  final Set<String> used;
  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late String? _vehicle = widget.rate?['vehicle'] as String?;
  late bool _active = widget.rate?['active'] != false;
  late final _c = {
    for (final k in [
      'base_xof',
      'per_km_xof',
      'per_kg_xof',
      'min_xof',
      'max_kg',
      'max_km',
      'courier_share_percent',
    ])
      k: TextEditingController(
        text: widget.rate?[k] == null ? '' : '${widget.rate![k]}',
      ),
  };
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  num? _n(String k) => num.tryParse(_c[k]!.text.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = _n('base_xof');
    final km = _n('per_km_xof');
    final sample = base != null && km != null
        ? [
            (_n('min_xof') ?? 0).toInt(),
            (base + km * 5 + (_n('per_kg_xof') ?? 0) * 2).toInt(),
          ].reduce((a, b) => a > b ? a : b)
        : null;
    Widget f(String k, String label, {String? unit}) => TextField(
      key: Key('set-r-$k'),
      controller: _c[k],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, suffixText: unit),
      onChanged: (_) => setState(() {}),
    );
    return AlertDialog(
      title: Text(
        widget.rate == null
            ? s.t('set_d_newRate')
            : vehicleLabel(s, '${widget.rate!['vehicle']}'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.rate == null)
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('set-r-vehicle'),
                initialValue: _vehicle,
                decoration: InputDecoration(labelText: s.t('c_vehicle')),
                items: [
                  for (final v in kVehicles)
                    if (!widget.used.contains(v))
                      DropdownMenuItem(
                        value: v,
                        child: Text(vehicleLabel(s, v)),
                      ),
                ],
                onChanged: (v) => setState(() => _vehicle = v),
              ),
            f('base_xof', s.t('set_r_base'), unit: 'FCFA'),
            f('per_km_xof', s.t('set_r_km'), unit: 'FCFA'),
            f('per_kg_xof', s.t('set_r_kg'), unit: 'FCFA'),
            f('min_xof', s.t('set_r_min'), unit: 'FCFA'),
            f('max_kg', s.t('set_r_maxKg'), unit: 'kg'),
            f('max_km', s.t('set_r_maxKm'), unit: 'km'),
            f('courier_share_percent', s.t('set_r_share'), unit: '%'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.t('set_r_active')),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            if (sample != null)
              Text(
                s.t('set_r_sample', {'p': fcfa(context, sample)}),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('set-r-ok'),
          onPressed: () {
            bool intIn(num? v, num min, num max) =>
                v != null && v >= min && v <= max && v == v.roundToDouble();
            final maxKg = _n('max_kg');
            final maxKmTxt = _c['max_km']!.text.trim();
            final maxKm = maxKmTxt.isEmpty ? null : _n('max_km');
            final okValues =
                _vehicle != null &&
                intIn(_n('base_xof'), 0, 10000000) &&
                intIn(_n('per_km_xof'), 0, 10000000) &&
                (_c['per_kg_xof']!.text.trim().isEmpty ||
                    intIn(_n('per_kg_xof'), 0, 10000000)) &&
                (_c['min_xof']!.text.trim().isEmpty ||
                    intIn(_n('min_xof'), 0, 10000000)) &&
                maxKg != null &&
                maxKg > 0 &&
                maxKg <= 100000 &&
                (maxKmTxt.isEmpty ||
                    (maxKm != null && maxKm > 0 && maxKm <= 1000)) &&
                intIn(_n('courier_share_percent'), 0, 100);
            if (!okValues) {
              setState(() => _error = s.t('set_r_rule'));
              return;
            }
            Navigator.pop(context, {
              'vehicle': _vehicle,
              'base_xof': _n('base_xof')!.toInt(),
              'per_km_xof': _n('per_km_xof')!.toInt(),
              'per_kg_xof': (_n('per_kg_xof') ?? 0).toInt(),
              'min_xof': (_n('min_xof') ?? 0).toInt(),
              'max_kg': maxKg,
              'max_km': maxKm,
              'courier_share_percent': _n('courier_share_percent')!.toInt(),
              'active': _active,
            });
          },
          child: Text(s.t('save')),
        ),
      ],
    );
  }
}
