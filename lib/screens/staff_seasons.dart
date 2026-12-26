// Lot N7d (26/12/2026) : « Saisons et fêtes » côté équipe, mêmes fonctions serveur que le site
// (section Saisons du marketing). Le calendrier que suivent le site, l'application et les tableaux de bord
// (décor autour du logo, bannière, vœux) selon le pays, la région et le public.
// seasonBoard (administration et responsable marketing ; le serveur refuse les autres), seasonEventSave,
// seasonSettingsSave (les deux interrupteurs : administration seule, `can_settings`).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

/// Rôles qui voient l'écran (le serveur revérifie).
const kSeasonRoles = {'admin', 'marketing_manager'};
const _kKinds = ['fete', 'agri', 'floral', 'apicole', 'commercial', 'producer'];
const _kAudiences = ['visitor', 'member', 'producer', 'courier', 'staff', 'partner'];
const _kMotifs = ['none', 'stars', 'confetti', 'honeycomb', 'waves', 'flag', 'flowers', 'leaves', 'drops', 'sun'];
const _kAnimations = ['none', 'sparkle', 'bees', 'glow', 'petals', 'rain'];
const _kAccessories = ['none', 'santa_hat', 'party_hat', 'flag_ben', 'flower'];

final _mdRe = RegExp(r'^(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$');
final _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _hexRe = RegExp(r'^#[0-9A-Fa-f]{6}$');

Color? _hex(Object? v) {
  final s = '${v ?? ''}';
  if (!_hexRe.hasMatch(s)) return null;
  return Color(int.parse('FF${s.substring(1)}', radix: 16));
}

class StaffSeasonsScreen extends StatefulWidget {
  const StaffSeasonsScreen({super.key});
  @override
  State<StaffSeasonsScreen> createState() => _StaffSeasonsScreenState();
}

class _StaffSeasonsScreenState extends State<StaffSeasonsScreen> {
  Map<String, dynamic>? _b;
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
      final r = jsonMap(await AppScope.of(context).api.fn('seasonBoard', {}));
      if (mounted) setState(() => (_b = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _toggle(String k, bool v) async {
    try {
      await AppScope.of(context).api.fn('seasonSettingsSave', {k: v});
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  Future<void> _edit(Map<String, dynamic>? e) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _SeasonForm(initial: e)));
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _b;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('sn_title'))),
      floatingActionButton: b == null
          ? null
          : FloatingActionButton.extended(key: const Key('sn-add'), onPressed: () => _edit(null), icon: const Icon(Icons.add), label: Text(s.t('sn_add'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : b == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _body(context, b)),
                  ),
                ),
              ]),
            ),
    );
  }

  List<Widget> _body(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    final st = jsonMap(b['settings']);
    final canSettings = b['can_settings'] == true;
    final today = [for (final c in (b['active_today'] as List?) ?? const []) '$c'];
    final events = jsonList(b['events']);
    return [
      Text(s.t('sn_intro'), style: Theme.of(context).textTheme.bodySmall),
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Column(children: [
          for (final k in ['design_auto', 'greetings_auto'])
            SwitchListTile(
              key: Key('sn-setting-$k'),
              value: st[k] == true,
              onChanged: canSettings ? (v) => _toggle(k, v) : null,
              title: Text(s.t('sn_setting_$k')),
            ),
          if (!canSettings) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(s.t('sn_adminOnly'), style: Theme.of(context).textTheme.bodySmall)),
        ]),
      ),
      for (final e in events)
        Card(
          key: Key('sn-${e['code']}'),
          margin: const EdgeInsets.only(top: 8),
          child: ListTile(
            leading: CircleAvatar(radius: 8, backgroundColor: _hex(jsonMap(e['theme'])['accent']) ?? Colors.transparent),
            title: Text([
              '${e['label_fr'] ?? ''}',
              if (today.contains('${e['code']}')) '· ${s.t('sn_today')}',
              if (e['active'] != true) '· ${s.t('sn_inactive')}',
            ].join(' ')),
            subtitle: Text([
              [
                s.t('sn_kind_${e['kind']}'),
                e['start_md'] != null ? '${e['start_md']} → ${e['end_md']}' : '${e['start_date']} → ${e['end_date']}',
                (e['countries'] as List?)?.isNotEmpty == true ? (e['countries'] as List).join(', ') : s.t('sn_allCountries'),
                if ((e['audiences'] as List?)?.isNotEmpty == true) [for (final a in e['audiences'] as List) s.t('sn_aud_$a')].join(', '),
              ].join(' · '),
              if (e['greet'] == true)
                [s.t('sn_greetOn'), if ((asIntOrNull(e['sent_count']) ?? 0) > 0) s.t('sn_sentCount', {'n': '${e['sent_count']}'})].join(' · '),
              if (e['premium'] == true) s.t('sn_premiumOn'),
            ].join('\n')),
            trailing: TextButton(key: Key('sn-edit-${e['code']}'), onPressed: () => _edit(e), child: Text(s.t('sn_edit'))),
          ),
        ),
    ];
  }
}

class _SeasonForm extends StatefulWidget {
  const _SeasonForm({required this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<_SeasonForm> createState() => _SeasonFormState();
}

class _SeasonFormState extends State<_SeasonForm> {
  late final Map<String, dynamic> i = widget.initial ?? {};
  late final Map<String, dynamic> th = jsonMap(i['theme']);
  // Valeurs de départ d'un nouveau moment : les mêmes que sur le site (Bénin, priorité 50, accent doré).
  late final _code = TextEditingController(text: '${i['code'] ?? ''}');
  late final _fr = TextEditingController(text: '${i['label_fr'] ?? ''}');
  late final _en = TextEditingController(text: '${i['label_en'] ?? ''}');
  late final _startMd = TextEditingController(text: '${i['start_md'] ?? ''}');
  late final _endMd = TextEditingController(text: '${i['end_md'] ?? ''}');
  late final _startDate = TextEditingController(text: '${i['start_date'] ?? ''}');
  late final _endDate = TextEditingController(text: '${i['end_date'] ?? ''}');
  late final _countries = TextEditingController(text: [for (final c in (i['countries'] as List?) ?? (widget.initial == null ? const ['BEN'] : const [])) '$c'].join(', '));
  late final _regions = TextEditingController(text: [for (final c in (i['regions'] as List?) ?? const []) '$c'].join(', '));
  late final _priority = TextEditingController(text: '${i['priority'] ?? 50}');
  late final _accent = TextEditingController(text: '${th['accent'] ?? '#D4AF37'}');
  late final _bannerFr = TextEditingController(text: '${th['banner_fr'] ?? ''}');
  late final _bannerEn = TextEditingController(text: '${th['banner_en'] ?? ''}');
  late final _greetFr = TextEditingController(text: '${i['greeting_fr'] ?? ''}');
  late final _greetEn = TextEditingController(text: '${i['greeting_en'] ?? ''}');
  late final _note = TextEditingController(text: '${i['note'] ?? ''}');
  late String _kind = '${i['kind'] ?? 'fete'}';
  late String _motif = '${th['motif'] ?? 'none'}', _animation = '${th['animation'] ?? 'none'}';
  late String _accessory = '${th['accessory'] ?? ''}', _frame = '${th['frame'] ?? ''}';
  late final List<String> _aud = [for (final a in (i['audiences'] as List?) ?? const []) '$a'];
  late bool _fixed = i['start_date'] != null, _greet = i['greet'] == true, _premium = i['premium'] == true, _active = i['active'] != false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _fr, _en, _startMd, _endMd, _startDate, _endDate, _countries, _regions, _priority, _accent, _bannerFr, _bannerEn, _greetFr, _greetEn, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _countryList => _countries.text.split(RegExp(r'[,\s]+')).map((c) => c.trim().toUpperCase()).where((c) => RegExp(r'^[A-Z]{3}$').hasMatch(c)).toList();
  List<String> get _regionList => _regions.text.split(',').map((c) => c.trim()).where((c) => c.isNotEmpty).toList();

  bool get _ready {
    final p = int.tryParse(_priority.text);
    final period = _fixed
        ? _dateRe.hasMatch(_startDate.text) && _dateRe.hasMatch(_endDate.text) && _startDate.text.compareTo(_endDate.text) <= 0
        : _mdRe.hasMatch(_startMd.text) && _mdRe.hasMatch(_endMd.text);
    return RegExp(r'^[a-z0-9-]{2,60}$').hasMatch(_code.text) &&
        _fr.text.trim().length >= 2 &&
        _en.text.trim().length >= 2 &&
        period &&
        p != null &&
        p >= 0 &&
        p <= 100 &&
        (_accent.text.isEmpty || _hexRe.hasMatch(_accent.text)) &&
        (!_greet || _greetFr.text.trim().isNotEmpty);
  }

  Future<void> _save() async {
    final s = S.of(context);
    String? nz(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('seasonEventSave', {
        'code': _code.text.trim(),
        'kind': _kind,
        'label_fr': _fr.text.trim(),
        'label_en': _en.text.trim(),
        'countries': _countryList,
        'regions': _regionList,
        'audiences': _aud,
        'start_md': _fixed ? null : nz(_startMd),
        'end_md': _fixed ? null : nz(_endMd),
        'start_date': _fixed ? nz(_startDate) : null,
        'end_date': _fixed ? nz(_endDate) : null,
        'priority': int.parse(_priority.text),
        'theme': {
          if (_accent.text.isNotEmpty) 'accent': _accent.text,
          'motif': _motif,
          'animation': _animation,
          if (_accessory.isNotEmpty) 'accessory': _accessory,
          if (_frame.isNotEmpty) 'frame': _frame,
          if (_bannerFr.text.trim().isNotEmpty) 'banner_fr': _bannerFr.text.trim(),
          if (_bannerEn.text.trim().isNotEmpty) 'banner_en': _bannerEn.text.trim(),
        },
        'greet': _greet,
        'greeting_fr': nz(_greetFr),
        'greeting_en': nz(_greetEn),
        'premium': _premium,
        'active': _active,
        'note': nz(_note),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('sn_saved'))));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _f(String key, TextEditingController c, String label, {String? hint, int? max, int lines = 1, bool enabled = true, TextInputType? type, String Function(String)? clean}) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          key: Key(key),
          controller: c,
          enabled: enabled,
          maxLength: max,
          maxLines: lines,
          keyboardType: type,
          onChanged: (v) {
            if (clean != null) {
              final d = clean(v);
              if (d != v) c.value = TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
            }
            setState(() {});
          },
          decoration: InputDecoration(labelText: label, hintText: hint, counterText: ''),
        ),
      );

  Widget _pick(String key, String label, String value, Map<String, String> options, ValueChanged<String> on) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DropdownButtonFormField<String>(
          key: Key(key),
          isExpanded: true,
          initialValue: options.containsKey(value) ? value : null,
          decoration: InputDecoration(labelText: label),
          items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => on(v ?? '')),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final editing = widget.initial != null;
    final color = _hex(_accent.text);
    return Scaffold(
      appBar: AppBar(title: Text(editing ? s.t('sn_editTitle') : s.t('sn_addTitle'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _f('sn-f-code', _code, s.t('sn_code'), max: 60, enabled: !editing, clean: (v) => v.toLowerCase().replaceAll(RegExp('[^a-z0-9-]'), '')),
              _pick('sn-f-kind', s.t('sn_kind'), _kind, {for (final k in _kKinds) k: s.t('sn_kind_$k')}, (v) => _kind = v),
              _f('sn-f-fr', _fr, s.t('sn_labelFr'), max: 120),
              _f('sn-f-en', _en, s.t('sn_labelEn'), max: 120),
              SwitchListTile(key: const Key('sn-f-fixed'), contentPadding: EdgeInsets.zero, value: _fixed, onChanged: (v) => setState(() => _fixed = v), title: Text(s.t('sn_fixed'))),
              if (_fixed) ...[
                _f('sn-f-startDate', _startDate, s.t('sn_from'), hint: '2027-01-10', max: 10),
                _f('sn-f-endDate', _endDate, s.t('sn_to'), hint: '2027-01-12', max: 10),
              ] else ...[
                _f('sn-f-startMd', _startMd, s.t('sn_fromMd'), hint: '12-24', max: 5),
                _f('sn-f-endMd', _endMd, s.t('sn_toMd'), hint: '12-26', max: 5),
              ],
              _f('sn-f-countries', _countries, s.t('sn_countries'), hint: s.t('sn_allCountries')),
              _f('sn-f-regions', _regions, s.t('sn_regions'), hint: s.t('sn_allRegions')),
              Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('sn_audiences'), style: Theme.of(context).textTheme.titleSmall)),
              Text(s.t('sn_audiencesHint'), style: Theme.of(context).textTheme.bodySmall),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final a in _kAudiences)
                  FilterChip(
                    key: Key('sn-f-aud-$a'),
                    label: Text(s.t('sn_aud_$a')),
                    selected: _aud.contains(a),
                    onSelected: (on) => setState(() => on ? _aud.add(a) : _aud.remove(a)),
                  ),
              ]),
              _f('sn-f-priority', _priority, s.t('sn_priority'), type: TextInputType.number, max: 3, clean: (v) => v.replaceAll(RegExp(r'\D'), '')),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: _f('sn-f-accent', _accent, s.t('sn_accent'), hint: '#D4AF37', max: 7)),
                const SizedBox(width: 12),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: color ?? Colors.transparent, shape: BoxShape.circle, border: Border.all(color: Theme.of(context).dividerColor)),
                ),
              ]),
              _pick('sn-f-motif', s.t('sn_motif'), _motif, {for (final m in _kMotifs) m: s.t('sn_motif_$m')}, (v) => _motif = v),
              _pick('sn-f-animation', s.t('sn_animation'), _animation, {for (final m in _kAnimations) m: s.t('sn_anim_$m')}, (v) => _animation = v),
              _pick('sn-f-accessory', s.t('sn_accessory'), _accessory, {'': s.t('sn_auto'), for (final m in _kAccessories) m: s.t('sn_acc_$m')}, (v) => _accessory = v),
              _pick('sn-f-frame', s.t('sn_frame'), _frame, {'': s.t('sn_auto'), 'none': s.t('sn_frame_none'), 'wreath': s.t('sn_frame_wreath')}, (v) => _frame = v),
              _f('sn-f-bannerFr', _bannerFr, s.t('sn_bannerFr'), max: 140),
              _f('sn-f-bannerEn', _bannerEn, s.t('sn_bannerEn'), max: 140),
              SwitchListTile(key: const Key('sn-f-greet'), contentPadding: EdgeInsets.zero, value: _greet, onChanged: (v) => setState(() => _greet = v), title: Text(s.t('sn_greet'))),
              if (_greet) ...[
                _f('sn-f-greetFr', _greetFr, s.t('sn_greetingFr'), max: 500, lines: 3),
                _f('sn-f-greetEn', _greetEn, s.t('sn_greetingEn'), max: 500, lines: 3),
              ],
              SwitchListTile(key: const Key('sn-f-premium'), contentPadding: EdgeInsets.zero, value: _premium, onChanged: (v) => setState(() => _premium = v), title: Text(s.t('sn_premium'))),
              SwitchListTile(key: const Key('sn-f-active'), contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('sn_active'))),
              _f('sn-f-note', _note, s.t('sn_note'), max: 300),
              const SizedBox(height: 16),
              FilledButton(key: const Key('sn-f-save'), onPressed: _ready && !_busy ? _save : null, child: Text(s.t('sn_save'))),
            ]),
          ),
        ),
      ]),
    );
  }
}
