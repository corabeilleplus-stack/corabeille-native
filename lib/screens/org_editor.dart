// Lot N1 (25/12/2026) : l'espace organisation complet dans l'application, mêmes fonctions serveur que le
// site. Créer ou modifier un événement : seulement sur tablette ou ordinateur (règle du propriétaire,
// 24/12/2026) ; sur téléphone, l'éditeur s'ouvre en lecture et la liste des inscrits reste consultable.
// - création (orgProgramSave, « source own ») ;
// - déroulement (orgThemes, orgProgramDetailsSave), séances (orgSessionSave/Delete), formules
//   (orgOfferSave/Delete), prestations de CORABEILLE (orgCatalog, orgProgramServicesSet) ;
// - vitrine (orgMediaUpload + envoi signé, orgProgramMediaSet), outils (orgProgramToolsSet, orgProgramUsePack) ;
// - publication (orgProgramReadiness, orgProgramSubmit, orgCreditPayStart + paiement Mobile Money,
//   orgTransferSubmit, orgLinkClose, orgProgramCancel) ;
// - inscrits (orgParticipants, orgParticipantCancel) ; argent de l'événement (lot N5, org_money.dart).
// Montants, frais et prix : toujours lus sur le serveur, jamais calculés ni inventés ici.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/capabilities.dart';
import '../core/device.dart';
import '../core/event_link.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/mobile_money.dart';
import 'org_attestations.dart' show OrgAttestationsTab;
import 'org_money.dart' show OrgProgramMoneyTab;
import 'org_space.dart' show OrgLiveScreen;

const _kImageTypes = {'image/jpeg', 'image/png', 'image/webp'};
const _kDocTypes = {'application/pdf', 'image/jpeg', 'image/png', 'image/webp'};
const _kExt = {'application/pdf': 'pdf', 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp'};
const _kTools = ['page', 'tickets', 'door_qr', 'attestations', 'live', 'video_hosting'];

/// Créer ou modifier un événement : tablette ou ordinateur seulement.
bool orgCanEdit(BuildContext context) {
  final f = DeviceCaps.of(context).form;
  return f == DeviceForm.tablet || f == DeviceForm.desktop;
}

// ── Dates : saisies et montrées à l'heure du Bénin (UTC+1, sans heure d'été) ─────────────────────────
DateTime? _wall(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d?.toUtc().add(const Duration(hours: 1));
}

String? _iso(DateTime? wall) {
  if (wall == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${wall.year}-${two(wall.month)}-${two(wall.day)}T${two(wall.hour)}:${two(wall.minute)}:00+01:00';
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<bool> _confirm(BuildContext context, String text, String yes) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(S.of(c).t('ox_back'))),
          FilledButton(key: const Key('ox-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ==
    true;

class _Field extends StatelessWidget {
  const _Field(this.k, this.c, this.label, {this.type, this.lines = 1, this.enabled = true, this.hint, this.onChanged, this.digits = false});
  final String k;
  final TextEditingController c;
  final String label;
  final TextInputType? type;
  final int lines;
  final bool enabled;
  final String? hint;
  final bool digits;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          key: Key(k),
          controller: c,
          enabled: enabled,
          maxLines: lines,
          keyboardType: digits ? TextInputType.number : type,
          onChanged: (v) {
            if (digits) {
              final d = v.replaceAll(RegExp(r'\D'), '');
              if (d != v) c.value = TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
            }
            onChanged?.call(c.text);
          },
          decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 3),
        ),
      );
}

class _Pick extends StatelessWidget {
  const _Pick(this.k, this.label, this.value, this.options, this.onChanged, {this.enabled = true});
  final String k;
  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DropdownButtonFormField<String>(
          key: Key(k),
          isExpanded: true,
          initialValue: options.containsKey(value) ? value : null,
          decoration: InputDecoration(labelText: label),
          items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
          onChanged: enabled ? (v) => onChanged(v ?? '') : null,
        ),
      );
}

/// Date et heure (heure du Bénin) : un appui ouvre le calendrier puis l'horloge.
class _When extends StatelessWidget {
  const _When(this.k, this.label, this.value, this.onChanged, {this.enabled = true, this.after});
  final String k;

  /// Date proposée quand le champ est vide (la fin propose le début + 2 h).
  final DateTime? after;
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    String two(int n) => n.toString().padLeft(2, '0');
    final v = value;
    final text = v == null ? s.t('ox_choose') : '${two(v.day)}/${two(v.month)}/${v.year} ${two(v.hour)}:${two(v.minute)}';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        key: Key(k),
        onTap: !enabled
            ? null
            : () async {
                final base = v ?? after?.add(const Duration(hours: 2)) ?? DateTime.now().toUtc().add(const Duration(hours: 1));
                final day = await showDatePicker(context: context, initialDate: base, firstDate: DateTime(2024), lastDate: DateTime(2100));
                if (day == null || !context.mounted) return;
                final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: base.hour, minute: base.minute));
                if (time == null) return;
                onChanged(DateTime(day.year, day.month, day.day, time.hour, time.minute));
              },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.event_outlined), enabled: enabled),
          child: Text(text),
        ),
      ),
    );
  }
}

/// Liste de textes venue du serveur (jsonList ne garde que les objets).
List<String> _strs(Object? v) => [for (final x in (v is List ? v : const [])) '$x'];

Map<String, String> _opts(S s, String base, List<String> values) => {for (final v in values) v: s.t('${base}_$v')};

// ── Création ─────────────────────────────────────────────────────────────────────────────────────────
class OrgEventCreateScreen extends StatefulWidget {
  const OrgEventCreateScreen({super.key, required this.partner});
  final Map<String, dynamic> partner;
  @override
  State<OrgEventCreateScreen> createState() => _OrgEventCreateScreenState();
}

class _OrgEventCreateScreenState extends State<OrgEventCreateScreen> {
  final _title = TextEditingController();
  final _seats = TextEditingController();
  final _price = TextEditingController();
  final _location = TextEditingController();
  final _url = TextEditingController();
  final _desc = TextEditingController();
  String _kind = 'event', _visibility = 'public', _nature = 'sponsorship', _priceMode = 'free', _mode = 'onsite';
  DateTime? _starts, _ends;
  bool? _stay;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_title, _seats, _price, _location, _url, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _askAmbassador => widget.partner['org_tier'] != 'ambassador';

  bool get _ready {
    final place = _mode != 'online', online = _mode != 'onsite';
    return _title.text.trim().length >= 3 &&
        (int.tryParse(_seats.text) ?? 0) >= 1 &&
        _starts != null &&
        _ends != null &&
        _ends!.isAfter(_starts!) &&
        (!place || _location.text.trim().isNotEmpty) &&
        (!online || _url.text.trim().startsWith('https://')) &&
        (_priceMode != 'org_set' || _price.text.isNotEmpty) &&
        (!_askAmbassador || _stay != null);
  }

  Future<void> _save() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await api.fn('orgProgramSave', {
        'partner_id': widget.partner['id'],
        'source': 'own',
        'target_kind': _kind,
        'title': _title.text.trim(),
        if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
        'own_details': {
          'starts_at': _iso(_starts),
          'ends_at': _iso(_ends),
          'mode': _mode,
          if (_mode != 'online' && _location.text.trim().isNotEmpty) 'location': _location.text.trim(),
          if (_mode != 'onsite' && _url.text.trim().isNotEmpty) 'meeting_url': _url.text.trim(),
        },
        'price_mode': _priceMode,
        if (_priceMode == 'org_set') 'org_price_xof': int.parse(_price.text),
        'nature': _nature,
        'visibility': _visibility,
        'follow_up': false,
        'payment_mode': 'prepaid',
        'collect_fields': <String>[],
        'filters': <Object>[],
        'attestation': {'signers': 'org'},
        'entry_mode': 'account_qr',
        'seats': int.parse(_seats.text),
      }));
      if (_askAmbassador && _stay == true) {
        final a = jsonMap(await api.fn('orgProfileSave', {'partner_id': widget.partner['id'], 'wish_ambassador': true}));
        if (mounted) _snack(context, a['org_tier'] == 'ambassador' ? s.t('ox_ambassadorNow') : s.t('ox_ambassadorLater'));
      }
      if (!mounted) return;
      _snack(context, s.t('ox_created'));
      final id = '${r['id'] ?? ''}';
      if (id.isEmpty) {
        Navigator.of(context).pop(true);
      } else {
        unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => OrgProgramEditorScreen(partnerId: '${widget.partner['id']}', programId: id))));
      }
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void r([_]) => setState(() {});
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ox_createTitle'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(s.t('ox_createIntro'), style: Theme.of(context).textTheme.bodySmall),
        _Field('ox-c-title', _title, s.t('ox_name'), onChanged: r),
        _Pick('ox-c-kind', s.t('ox_kind'), _kind, _opts(s, 'ox_kind', ['event', 'formation']), (v) => setState(() => _kind = v)),
        _Pick('ox-c-visibility', s.t('ox_visibility'), _visibility, _opts(s, 'ox_visibility', ['public', 'private']), (v) => setState(() => _visibility = v)),
        _Pick('ox-c-nature', s.t('ox_nature'), _nature, _opts(s, 'ox_nature', ['sponsorship', 'scholarship', 'subsidy', 'other']), (v) => setState(() => _nature = v)),
        _Field('ox-c-seats', _seats, s.t('ox_seats'), digits: true, onChanged: r),
        _Pick('ox-c-price', s.t('ox_priceMode'), _priceMode, _opts(s, 'ox_priceMode', ['free', 'org_set', 'services', 'corabeille_set']), (v) => setState(() => _priceMode = v)),
        if (_priceMode == 'org_set') _Field('ox-c-value', _price, s.t('ox_seatValue'), digits: true, onChanged: r),
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('ox_priceHint_$_priceMode'), style: Theme.of(context).textTheme.bodySmall)),
        _Pick('ox-c-mode', s.t('ox_mode'), _mode, _opts(s, 'ox_att', ['onsite', 'online', 'hybrid']), (v) => setState(() => _mode = v)),
        _When('ox-c-starts', s.t('ox_starts'), _starts, (v) => setState(() => _starts = v)),
        _When('ox-c-ends', s.t('ox_ends'), _ends, (v) => setState(() => _ends = v), after: _starts),
        if (_mode != 'online') _Field('ox-c-location', _location, s.t('ox_location'), onChanged: r),
        if (_mode != 'onsite') _Field('ox-c-url', _url, s.t('ox_meetingUrl'), type: TextInputType.url, onChanged: r),
        _Field('ox-c-desc', _desc, s.t('ox_description'), lines: 4),
        if (_askAmbassador)
          Card(
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.t('ox_stayTitle'), style: Theme.of(context).textTheme.titleSmall),
                Text(s.t('ox_stayText'), style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  ChoiceChip(key: const Key('ox-c-stay-yes'), label: Text(s.t('ox_stayYes')), selected: _stay == true, onSelected: (_) => setState(() => _stay = true)),
                  ChoiceChip(key: const Key('ox-c-stay-no'), label: Text(s.t('ox_stayNo')), selected: _stay == false, onSelected: (_) => setState(() => _stay = false)),
                ]),
              ]),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(key: const Key('ox-c-save'), onPressed: _ready && !_busy ? _save : null, child: Text(s.t('ox_createSubmit'))),
      ]),
    );
  }
}

// ── Éditeur ──────────────────────────────────────────────────────────────────────────────────────────
class OrgProgramEditorScreen extends StatefulWidget {
  const OrgProgramEditorScreen({super.key, required this.partnerId, required this.programId});
  final String partnerId;
  final String programId;
  @override
  State<OrgProgramEditorScreen> createState() => _OrgProgramEditorScreenState();
}

class _OrgProgramEditorScreenState extends State<OrgProgramEditorScreen> {
  Map<String, dynamic>? _partner;
  Map<String, dynamic>? _program;
  Object? _error;
  bool _started = false;
  int _version = 0;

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
      final d = jsonMap(await AppScope.of(context).api.fn('orgSpace', {}));
      final partner = jsonList(d['partners']).where((p) => '${p['id']}' == widget.partnerId).firstOrNull;
      final program = jsonList(partner?['programs']).where((p) => '${p['id']}' == widget.programId).firstOrNull;
      if (!mounted) return;
      setState(() {
        _partner = partner;
        _program = program;
        _error = program == null ? Exception(S.of(context).t('ox_notFound')) : null;
        _version++;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = _program, partner = _partner;
    if (_error != null || p == null || partner == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('ox_editorTitle'))),
        body: _error != null ? Center(child: ErrorState(_error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()),
      );
    }
    final own = p['source'] != 'corabeille';
    final canEdit = orgCanEdit(context);
    final status = '${p['status'] ?? 'draft'}';
    final locked = !own || !canEdit || !['draft', 'submitted'].contains(status);
    final tabs = <(String, Widget)>[
      if (own) ...[
        ('details', _DetailsTab(program: p, locked: locked, reload: _load)),
        ('sessions', _SessionsTab(program: p, locked: locked, reload: _load)),
        ('offers', _OffersTab(program: p, locked: locked, reload: _load)),
        if (p['price_mode'] == 'services') ('services', _ServicesTab(program: p, locked: locked, reload: _load)),
        ('media', _MediaTab(program: p, locked: locked, reload: _load)),
        ('tools', _ToolsTab(program: p, partner: partner, locked: locked, reload: _load)),
      ],
      ('publish', _PublishTab(program: p, canEdit: canEdit, reload: _load)),
      if (own) ('money', OrgProgramMoneyTab(program: p, partner: partner)),
      if (['published', 'closed', 'cancelled'].contains(status)) ('participants', _ParticipantsTab(program: p, canEdit: canEdit)),
      if (own && ['published', 'closed'].contains(status) && _strs(p['tools']).contains('attestations'))
        ('attestations', OrgAttestationsTab(program: p)),
    ];
    return DefaultTabController(
      key: ValueKey(_version),
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${p['title'] ?? ''}', overflow: TextOverflow.ellipsis),
          actions: [
            if (own && status == 'published')
              IconButton(
                key: const Key('ox-live'),
                tooltip: s.t('ox_live'),
                icon: const Icon(Icons.sensors_outlined),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrgLiveScreen(program: p))),
              ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final t in tabs) Tab(key: Key('ox-tab-${t.$1}'), text: s.t('ox_step_${t.$1}'))],
          ),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Chip(key: const Key('ox-status'), label: Text(s.t('ox_status_$status'))),
              if (own && !canEdit) Text(s.t('ox_phoneReadOnly'), style: Theme.of(context).textTheme.bodySmall),
              if (own && canEdit && locked) Text(s.t('ox_locked'), style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          Expanded(child: TabBarView(children: [for (final t in tabs) t.$2])),
        ]),
      ),
    );
  }
}

/// Envoie une action au serveur, affiche le résultat, puis relit l'espace.
Future<bool> _send(BuildContext context, String fn, Map<String, dynamic> data, {String? done, Future<void> Function()? reload}) async {
  final s = S.of(context);
  try {
    await AppScope.of(context).api.fn(fn, data);
    if (!context.mounted) return true;
    _snack(context, done ?? s.t('ox_saved'));
    if (reload != null) await reload();
    return true;
  } catch (e) {
    if (context.mounted) _snack(context, errorText(context, e));
    return false;
  }
}

class _Pad extends StatelessWidget {
  const _Pad({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ],
      );
}

String? _t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
num? _n(TextEditingController c) => c.text.trim().isEmpty ? null : num.tryParse(c.text.trim());
TextEditingController _tc(Object? v) => TextEditingController(text: v == null ? '' : '$v');

// ── Déroulement ──────────────────────────────────────────────────────────────────────────────────────
class _DetailsTab extends StatefulWidget {
  const _DetailsTab({required this.program, required this.locked, required this.reload});
  final Map<String, dynamic> program;
  final bool locked;
  final Future<void> Function() reload;
  @override
  State<_DetailsTab> createState() => _DetailsTabState();
}

class _DetailsTabState extends State<_DetailsTab> {
  late final p = widget.program;
  late String _runner = '${p['runner'] ?? ''}', _format = '${p['format'] ?? ''}', _attendance = '${p['attendance'] ?? ''}';
  late String _hybrid = '${p['hybrid_choice'] ?? ''}', _regMode = '${p['registration_mode'] ?? 'open'}', _linkMode = '${p['link_mode'] ?? 'path'}';
  late final List<String> _themes = _strs(p['themes']);
  late final _other = _tc(p['theme_other']), _slug = _tc(p['slug']);
  late DateTime? _closes = _wall(p['registration_closes_at']);
  late bool _full = p['close_when_full'] != false, _credit = p['close_when_no_credit'] == true;
  List<Map<String, dynamic>> _list = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(() async {
      if (!mounted) return;
      final api = AppScope.of(context).api;
      try {
        final r = jsonMap(await api.fn('orgThemes', {}));
        if (mounted) setState(() => _list = jsonList(r['themes']));
      } catch (_) {}
    }));
  }

  @override
  void dispose() {
    _other.dispose();
    _slug.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    await _send(context, 'orgProgramDetailsSave', {
      'id': p['id'],
      'runner': _runner.isEmpty ? null : _runner,
      'format': _format.isEmpty ? null : _format,
      'attendance': _attendance.isEmpty ? null : _attendance,
      'hybrid_choice': _attendance == 'hybrid' && _hybrid.isNotEmpty ? _hybrid : null,
      'registration_mode': _regMode,
      'themes': _themes,
      'theme_other': _t(_other),
      'slug': _t(_slug)?.toLowerCase(),
      'link_mode': _linkMode,
      'registration_closes_at': _iso(_closes),
      'close_when_full': _full,
      'close_when_no_credit': _credit,
    }, reload: widget.reload);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = widget.locked;
    final lang = s.lang;
    Map<String, String> choose(String base, List<String> v) => {'': s.t('ox_choose'), ..._opts(s, base, v)};
    return _Pad(children: [
      _Pick('ox-d-runner', s.t('ox_runner'), _runner, choose('ox_runner', ['self', 'corabeille']), (v) => setState(() => _runner = v), enabled: !l),
      _Pick('ox-d-format', s.t('ox_format'), _format, choose('ox_format', ['single', 'multi_day', 'series', 'circuit']), (v) => setState(() => _format = v), enabled: !l),
      _Pick('ox-d-attendance', s.t('ox_attendance'), _attendance, choose('ox_att', ['onsite', 'online', 'hybrid']), (v) => setState(() => _attendance = v), enabled: !l),
      if (_attendance == 'hybrid')
        _Pick('ox-d-hybrid', s.t('ox_hybrid'), _hybrid, choose('ox_hybrid', ['participant', 'per_session']), (v) => setState(() => _hybrid = v), enabled: !l),
      _Pick('ox-d-reg', s.t('ox_regMode'), _regMode, _opts(s, 'ox_regMode', ['open', 'listed', 'both']), (v) => setState(() => _regMode = v), enabled: !l),
      _When('ox-d-closes', s.t('ox_closesAt'), _closes, (v) => setState(() => _closes = v), enabled: !l),
      _Field('ox-d-slug', _slug, s.t('ox_slug'), hint: s.t('ox_slugHint'), enabled: !l, onChanged: (v) {
        final clean = v.toLowerCase().replaceAll(RegExp('[^a-z0-9-]'), '');
        if (clean != v) _slug.value = TextEditingValue(text: clean, selection: TextSelection.collapsed(offset: clean.length));
      }),
      _Pick('ox-d-link', s.t('ox_linkMode'), _linkMode, _opts(s, 'ox_linkMode', ['path', 'subdomain']), (v) => setState(() => _linkMode = v), enabled: !l),
      const SizedBox(height: 12),
      Text(s.t('ox_themes'), style: Theme.of(context).textTheme.titleSmall),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final th in _list)
          FilterChip(
            key: Key('ox-theme-${th['code']}'),
            label: Text('${lang == 'fr' ? th['label_fr'] : th['label_en'] ?? th['label_fr']}'),
            selected: _themes.contains('${th['code']}'),
            onSelected: l
                ? null
                : (on) => setState(() {
                      final c = '${th['code']}';
                      if (on && _themes.length < 5) {
                        _themes.add(c);
                      } else {
                        _themes.remove(c);
                      }
                    }),
          ),
      ]),
      _Field('ox-d-other', _other, s.t('ox_themeOther'), hint: s.t('ox_themeOtherHint'), enabled: !l),
      if (p['theme_status'] != null && p['theme_status'] != 'ok')
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('ox_themeStatus_${p['theme_status']}'))),
      SwitchListTile(key: const Key('ox-d-full'), contentPadding: EdgeInsets.zero, value: _full, onChanged: l ? null : (v) => setState(() => _full = v), title: Text(s.t('ox_closeWhenFull'))),
      SwitchListTile(key: const Key('ox-d-credit'), contentPadding: EdgeInsets.zero, value: _credit, onChanged: l ? null : (v) => setState(() => _credit = v), title: Text(s.t('ox_closeWhenNoCredit'))),
      if (!l) FilledButton(key: const Key('ox-d-save'), onPressed: _busy ? null : _save, child: Text(s.t('ox_save'))),
    ]);
  }
}

// ── Séances ──────────────────────────────────────────────────────────────────────────────────────────
class _SessionsTab extends StatefulWidget {
  const _SessionsTab({required this.program, required this.locked, required this.reload});
  final Map<String, dynamic> program;
  final bool locked;
  final Future<void> Function() reload;
  @override
  State<_SessionsTab> createState() => _SessionsTabState();
}

class _SessionsTabState extends State<_SessionsTab> {
  Map<String, dynamic>? _editing;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final sessions = jsonList(widget.program['sessions']);
    return _Pad(children: [
      Text(s.t('ox_sessionsIntro'), style: Theme.of(context).textTheme.bodySmall),
      if (sessions.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_noSessions'))),
      for (final x in sessions)
        Card(
          key: Key('ox-s-${x['id']}'),
          child: ListTile(
            title: Text('${x['title'] ?? ''}${x['cancelled_at'] != null ? ' · ${s.t('ox_cancelled')}' : ''}'),
            subtitle: Text([
              dateTime(context, DateTime.tryParse('${x['starts_at'] ?? ''}')),
              s.t('ox_att_${x['mode']}'),
              if (x['place_label'] != null) '${x['place_label']}',
            ].join(' · ')),
            trailing: widget.locked
                ? null
                : Wrap(children: [
                    IconButton(key: Key('ox-s-edit-${x['id']}'), tooltip: s.t('ox_edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => setState(() => _editing = x)),
                    IconButton(
                      key: Key('ox-s-del-${x['id']}'),
                      tooltip: s.t('ox_delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (!await _confirm(context, s.t('ox_deleteConfirm'), s.t('ox_delete')) || !context.mounted) return;
                        await _send(context, 'orgSessionDelete', {'id': x['id']}, done: s.t('ox_deleted'), reload: widget.reload);
                      },
                    ),
                  ]),
          ),
        ),
      if (_editing != null)
        _SessionForm(
          key: ValueKey(_editing!['id'] ?? 'new'),
          program: widget.program,
          initial: _editing!,
          onDone: (saved) async {
            setState(() => _editing = null);
            if (saved) await widget.reload();
          },
        )
      else if (!widget.locked)
        OutlinedButton.icon(key: const Key('ox-s-add'), icon: const Icon(Icons.add), onPressed: () => setState(() => _editing = {}), label: Text(s.t('ox_addSession'))),
    ]);
  }
}

class _SessionForm extends StatefulWidget {
  const _SessionForm({super.key, required this.program, required this.initial, required this.onDone});
  final Map<String, dynamic> program;
  final Map<String, dynamic> initial;
  final Future<void> Function(bool saved) onDone;
  @override
  State<_SessionForm> createState() => _SessionFormState();
}

class _SessionFormState extends State<_SessionForm> {
  late final i = widget.initial;
  late final _c = {
    for (final k in ['title', 'place_label', 'address', 'lat', 'lng', 'meeting_url', 'seats', 'meet_label', 'meet_lat', 'meet_lng']) k: _tc(i[k]),
  };
  late String _mode = '${i['mode'] ?? 'onsite'}';
  late DateTime? _starts = _wall(i['starts_at']), _ends = _wall(i['ends_at']), _meetAt = _wall(i['meet_at']);
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _c['title']!.text.trim().length >= 2 &&
      _starts != null &&
      _ends != null &&
      _ends!.isAfter(_starts!) &&
      (_mode == 'onsite' ? _c['place_label']!.text.trim().isNotEmpty : _c['meeting_url']!.text.trim().startsWith('https://'));

  Future<void> _save() async {
    setState(() => _busy = true);
    final onsite = _mode == 'onsite';
    final ok = await _send(context, 'orgSessionSave', {
      'program_id': widget.program['id'],
      'id': i['id'],
      'position': asIntOrNull(i['position']) ?? jsonList(widget.program['sessions']).length,
      'title': _c['title']!.text.trim(),
      'mode': _mode,
      'starts_at': _iso(_starts),
      'ends_at': _iso(_ends),
      'place_label': onsite ? _t(_c['place_label']!) : null,
      'address': onsite ? _t(_c['address']!) : null,
      'lat': onsite ? _n(_c['lat']!) : null,
      'lng': onsite ? _n(_c['lng']!) : null,
      'meeting_url': onsite ? null : _t(_c['meeting_url']!),
      'seats': _n(_c['seats']!),
      'meet_label': onsite ? _t(_c['meet_label']!) : null,
      'meet_lat': onsite ? _n(_c['meet_lat']!) : null,
      'meet_lng': onsite ? _n(_c['meet_lng']!) : null,
      'meet_at': onsite ? _iso(_meetAt) : null,
    });
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.onDone(true);
  }

  Widget _f(String k, String label, {bool number = false, bool digits = false, String? hint}) => _Field(
        'ox-sf-$k',
        _c[k]!,
        label,
        hint: hint,
        digits: digits,
        type: number ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final onsite = _mode == 'onsite';
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _f('title', s.t('ox_sessionName')),
          _Pick('ox-sf-mode', s.t('ox_mode'), _mode, _opts(s, 'ox_att', ['onsite', 'online']), (v) => setState(() => _mode = v)),
          _When('ox-sf-starts', s.t('ox_starts'), _starts, (v) => setState(() => _starts = v)),
          _When('ox-sf-ends', s.t('ox_ends'), _ends, (v) => setState(() => _ends = v), after: _starts),
          if (onsite) ...[
            _f('place_label', s.t('ox_place')),
            _f('address', s.t('ox_address')),
            _f('lat', s.t('ox_lat'), number: true),
            _f('lng', s.t('ox_lng'), number: true),
            _f('meet_label', s.t('ox_meetLabel'), hint: s.t('ox_meetHint')),
            _When('ox-sf-meetAt', s.t('ox_meetAt'), _meetAt, (v) => setState(() => _meetAt = v)),
            _f('meet_lat', s.t('ox_meetLat'), number: true),
            _f('meet_lng', s.t('ox_meetLng'), number: true),
          ] else
            _f('meeting_url', s.t('ox_meetingUrl')),
          _f('seats', s.t('ox_sessionSeats'), digits: true, hint: s.t('ox_sessionSeatsHint')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            FilledButton(key: const Key('ox-sf-save'), onPressed: _ready && !_busy ? _save : null, child: Text(s.t('ox_save'))),
            OutlinedButton(onPressed: () => widget.onDone(false), child: Text(s.t('ox_cancel'))),
          ]),
        ]),
      ),
    );
  }
}

// ── Formules ─────────────────────────────────────────────────────────────────────────────────────────
class _OffersTab extends StatefulWidget {
  const _OffersTab({required this.program, required this.locked, required this.reload});
  final Map<String, dynamic> program;
  final bool locked;
  final Future<void> Function() reload;
  @override
  State<_OffersTab> createState() => _OffersTabState();
}

class _OffersTabState extends State<_OffersTab> {
  Map<String, dynamic>? _editing;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final offers = jsonList(widget.program['offers']);
    return _Pad(children: [
      Text(s.t('ox_offersIntro'), style: Theme.of(context).textTheme.bodySmall),
      if (offers.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_noOffers'))),
      for (final o in offers)
        Card(
          key: Key('ox-o-${o['id']}'),
          child: ListTile(
            title: Text('${o['label'] ?? ''}'),
            subtitle: Text([
              o['nature'] == 'paid' ? fcfa(context, asIntOrNull(o['price_xof'])) : s.t('ox_offerNature_${o['nature']}'),
              s.t('ox_scope_${o['scope']}'),
              s.t('ox_offerAtt_${o['attendance']}'),
              if (o['seats'] != null) s.t('ox_seatsShown', {'n': '${o['seats']}'}),
              if (o['active'] == false) s.t('ox_inactive'),
            ].join(' · ')),
            trailing: widget.locked
                ? null
                : Wrap(children: [
                    IconButton(key: Key('ox-o-edit-${o['id']}'), tooltip: s.t('ox_edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => setState(() => _editing = o)),
                    IconButton(
                      key: Key('ox-o-del-${o['id']}'),
                      tooltip: s.t('ox_delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (!await _confirm(context, s.t('ox_deleteConfirm'), s.t('ox_delete')) || !context.mounted) return;
                        await _send(context, 'orgOfferDelete', {'id': o['id']}, done: s.t('ox_deleted'), reload: widget.reload);
                      },
                    ),
                  ]),
          ),
        ),
      if (_editing != null)
        _OfferForm(
          key: ValueKey(_editing!['id'] ?? 'new'),
          program: widget.program,
          initial: _editing!,
          onDone: (saved) async {
            setState(() => _editing = null);
            if (saved) await widget.reload();
          },
        )
      else if (!widget.locked)
        OutlinedButton.icon(key: const Key('ox-o-add'), icon: const Icon(Icons.add), onPressed: () => setState(() => _editing = {}), label: Text(s.t('ox_addOffer'))),
    ]);
  }
}

class _OfferForm extends StatefulWidget {
  const _OfferForm({super.key, required this.program, required this.initial, required this.onDone});
  final Map<String, dynamic> program;
  final Map<String, dynamic> initial;
  final Future<void> Function(bool saved) onDone;
  @override
  State<_OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<_OfferForm> {
  late final i = widget.initial;
  late final _label = _tc(i['label']), _price = _tc(i['price_xof']), _seats = _tc(i['seats']);
  late String _nature = '${i['nature'] ?? 'paid'}', _scope = '${i['scope'] ?? 'all'}', _att = '${i['attendance'] ?? 'any'}';
  late final List<String> _sessions = _strs(i['session_ids']);
  late bool _active = i['active'] != false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_label, _price, _seats]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _label.text.trim().length >= 2 && (_nature != 'paid' || (int.tryParse(_price.text) ?? 0) >= 1) && (_scope == 'all' || _sessions.isNotEmpty);

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await _send(context, 'orgOfferSave', {
      'program_id': widget.program['id'],
      'id': i['id'],
      'position': asIntOrNull(i['position']) ?? jsonList(widget.program['offers']).length,
      'label': _label.text.trim(),
      'scope': _scope,
      'session_ids': _scope == 'sessions' ? _sessions : <String>[],
      'attendance': _att,
      'nature': _nature,
      'price_xof': _nature == 'paid' ? int.tryParse(_price.text) : null,
      'seats': int.tryParse(_seats.text),
      'active': _active,
    });
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.onDone(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void r([_]) => setState(() {});
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Field('ox-of-label', _label, s.t('ox_offerName'), onChanged: r),
          _Pick('ox-of-nature', s.t('ox_offerNature'), _nature, _opts(s, 'ox_offerNature', ['paid', 'free', 'sponsored']), (v) => setState(() => _nature = v)),
          if (_nature == 'paid') _Field('ox-of-price', _price, s.t('ox_offerPrice'), digits: true, onChanged: r),
          _Field('ox-of-seats', _seats, s.t('ox_offerSeats'), digits: true, hint: s.t('ox_offerSeatsHint')),
          _Pick('ox-of-scope', s.t('ox_scope'), _scope, _opts(s, 'ox_scope', ['all', 'sessions']), (v) => setState(() => _scope = v)),
          _Pick('ox-of-att', s.t('ox_offerAtt'), _att, _opts(s, 'ox_offerAtt', ['any', 'onsite', 'online']), (v) => setState(() => _att = v)),
          if (_scope == 'sessions')
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final x in jsonList(widget.program['sessions']))
                FilterChip(
                  key: Key('ox-of-s-${x['id']}'),
                  label: Text('${x['title'] ?? ''}'),
                  selected: _sessions.contains('${x['id']}'),
                  onSelected: (on) => setState(() => on ? _sessions.add('${x['id']}') : _sessions.remove('${x['id']}')),
                ),
            ]),
          SwitchListTile(key: const Key('ox-of-active'), contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('ox_offerActive'))),
          Wrap(spacing: 8, children: [
            FilledButton(key: const Key('ox-of-save'), onPressed: _ready && !_busy ? _save : null, child: Text(s.t('ox_save'))),
            OutlinedButton(onPressed: () => widget.onDone(false), child: Text(s.t('ox_cancel'))),
          ]),
        ]),
      ),
    );
  }
}

// ── Prestations de CORABEILLE (cas B) ────────────────────────────────────────────────────────────────
class _ServicesTab extends StatefulWidget {
  const _ServicesTab({required this.program, required this.locked, required this.reload});
  final Map<String, dynamic> program;
  final bool locked;
  final Future<void> Function() reload;
  @override
  State<_ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends State<_ServicesTab> {
  List<Map<String, dynamic>>? _services;
  Object? _error;
  late final Map<String, TextEditingController> _qty = {
    for (final x in jsonList(widget.program['services'])) '${x['service_id']}': _tc(x['qty']),
  };
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgCatalog', {}));
      if (mounted) setState(() => (_services = jsonList(r['services']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(String id) => _qty.putIfAbsent(id, TextEditingController.new);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final list = _services;
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) return _Pad(children: [Text(s.t('ox_servicesEmpty'))]);
    final seats = asIntOrNull(widget.program['seats']) ?? 0;
    var total = 0;
    for (final x in list) {
      final n = int.tryParse(_c('${x['id']}').text) ?? 0;
      total += n * (asIntOrNull(x['price_xof']) ?? 0) * (x['unit'] == 'per_seat' ? seats : 1);
    }
    return _Pad(children: [
      Text(s.t('ox_servicesIntro'), style: Theme.of(context).textTheme.bodySmall),
      for (final x in list)
        Card(
          key: Key('ox-sv-${x['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${x['label'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
                  if (x['description'] != null) Text('${x['description']}', style: Theme.of(context).textTheme.bodySmall),
                  Text('${fcfa(context, asIntOrNull(x['price_xof']))} · ${s.t('ox_unit_${x['unit']}')}'),
                ]),
              ),
              SizedBox(
                width: 96,
                child: _Field('ox-sv-q-${x['id']}', _c('${x['id']}'), s.t('ox_qty'), digits: true, enabled: !widget.locked, onChanged: (_) => setState(() {})),
              ),
            ]),
          ),
        ),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_servicesTotal', {'amount': fcfa(context, total)}), key: const Key('ox-sv-total'))),
      if (!widget.locked)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton(
            key: const Key('ox-sv-save'),
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await _send(context, 'orgProgramServicesSet', {
                      'id': widget.program['id'],
                      'items': [
                        for (final e in _qty.entries)
                          if ((int.tryParse(e.value.text) ?? 0) >= 1) {'service_id': e.key, 'qty': (int.parse(e.value.text)).clamp(1, 1000)},
                      ],
                    }, done: s.t('ox_servicesSaved'), reload: widget.reload);
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(s.t('ox_save')),
          ),
        ),
    ]);
  }
}

// ── Vitrine ──────────────────────────────────────────────────────────────────────────────────────────
class _MediaTab extends StatefulWidget {
  const _MediaTab({required this.program, required this.locked, required this.reload});
  final Map<String, dynamic> program;
  final bool locked;
  final Future<void> Function() reload;
  @override
  State<_MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends State<_MediaTab> {
  late final p = widget.program;
  late String? _poster = p['poster_path'] as String?, _logo = p['logo_path'] as String?;
  late String _videoKind = '${p['video_kind'] ?? ''}';
  late final _youtube = _tc(p['video_kind'] == 'youtube' ? 'https://youtu.be/${p['video_ref']}' : null);
  late final _stream = _tc(p['video_kind'] == 'stream' ? p['video_ref'] : null);
  bool _busy = false;

  @override
  void dispose() {
    _youtube.dispose();
    _stream.dispose();
    super.dispose();
  }

  Future<void> _pick(bool poster) async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _kImageTypes, maxBytes: 5 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('orgMediaUpload', {'program_id': p['id'], 'ext': _kExt[m.type] ?? 'jpg', 'size': m.bytes.length}));
      await uploadToSlot(api, slot, m);
      if (mounted) setState(() => poster ? _poster = '${slot['ref']}' : _logo = '${slot['ref']}');
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgProgramMediaSet', {
        'id': p['id'],
        'poster_path': _poster,
        'logo_path': _logo,
        'video': _videoKind == 'youtube'
            ? {'kind': 'youtube', 'url': _youtube.text.trim()}
            : _videoKind == 'stream'
            ? {'kind': 'stream', 'uid': _stream.text.trim()}
            : null,
      }));
      if (!mounted) return;
      final st = '${r['media_status'] ?? ''}';
      _snack(context, st == 'ok' ? s.t('ox_mediaOk') : st == 'flagged' ? s.t('ox_mediaFlagged') : s.t('ox_mediaSent'));
      await widget.reload();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = widget.locked;
    return _Pad(children: [
      Text(s.t('ox_mediaIntro'), style: Theme.of(context).textTheme.bodySmall),
      if (p['media_status'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_mediaStatus_${p['media_status']}'), key: const Key('ox-m-status'))),
      if (p['media_note'] != null) Text('${p['media_note']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.image_outlined),
        title: Text(s.t('ox_poster')),
        subtitle: Text(_poster != null ? s.t('ox_mediaReady') : s.t('ox_mediaRequired')),
        trailing: l ? null : OutlinedButton(key: const Key('ox-m-poster'), onPressed: _busy ? null : () => _pick(true), child: Text(s.t('ox_choose'))),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.badge_outlined),
        title: Text(s.t('ox_logo')),
        subtitle: Text(_logo != null ? s.t('ox_mediaReady') : s.t('ox_mediaOptional')),
        trailing: l ? null : OutlinedButton(key: const Key('ox-m-logo'), onPressed: _busy ? null : () => _pick(false), child: Text(s.t('ox_choose'))),
      ),
      _Pick('ox-m-video', s.t('ox_video'), _videoKind, {'': s.t('ox_noVideo'), 'youtube': s.t('ox_youtube'), 'stream': s.t('ox_stream')}, (v) => setState(() => _videoKind = v), enabled: !l),
      if (_videoKind == 'youtube') _Field('ox-m-youtube', _youtube, s.t('ox_youtubeUrl'), type: TextInputType.url, enabled: !l),
      if (_videoKind == 'stream') _Field('ox-m-stream', _stream, s.t('ox_streamUid'), hint: s.t('ox_streamHint'), enabled: !l),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_mediaReview'), style: Theme.of(context).textTheme.bodySmall)),
      if (!l) Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton(key: const Key('ox-m-save'), onPressed: _busy ? null : _save, child: Text(s.t('ox_mediaSave')))),
    ]);
  }
}

// ── Outils ───────────────────────────────────────────────────────────────────────────────────────────
class _ToolsTab extends StatefulWidget {
  const _ToolsTab({required this.program, required this.partner, required this.locked, required this.reload});
  final Map<String, dynamic> program;
  final Map<String, dynamic> partner;
  final bool locked;
  final Future<void> Function() reload;
  @override
  State<_ToolsTab> createState() => _ToolsTabState();
}

class _ToolsTabState extends State<_ToolsTab> {
  late final p = widget.program;
  late final List<String> _tools = _strs(p['tools']);
  late String _mode = '${p['message_mode'] ?? ''}';
  late final _wa = _tc(jsonMap(p['message_pack'])['whatsapp']), _sms = _tc(jsonMap(p['message_pack'])['sms']);
  bool _busy = false;

  @override
  void dispose() {
    _wa.dispose();
    _sms.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = widget.locked;
    return _Pad(children: [
      Text(s.t('ox_toolsIntro'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final k in _kTools)
          FilterChip(
            key: Key('ox-t-$k'),
            label: Text(s.t('ox_tool_$k')),
            selected: _tools.contains(k),
            onSelected: l ? null : (on) => setState(() => on ? _tools.add(k) : _tools.remove(k)),
          ),
      ]),
      _Pick('ox-t-mode', s.t('ox_messages'), _mode, {'': s.t('ox_noMessages'), 'pack': s.t('ox_pack'), 'metered': s.t('ox_metered')}, (v) => setState(() => _mode = v), enabled: !l),
      if (_mode == 'pack') ...[
        _Field('ox-t-wa', _wa, s.t('ox_whatsapp'), digits: true, enabled: !l),
        _Field('ox-t-sms', _sms, s.t('ox_sms'), digits: true, enabled: !l),
      ],
      if (!l)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton(
            key: const Key('ox-t-save'),
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    final wa = int.tryParse(_wa.text) ?? 0, sms = int.tryParse(_sms.text) ?? 0;
                    await _send(context, 'orgProgramToolsSet', {
                      'id': p['id'],
                      'tools': _tools,
                      'message_mode': _mode.isEmpty ? null : _mode,
                      'message_pack': _mode == 'pack' ? {if (wa > 0) 'whatsapp': wa, if (sms > 0) 'sms': sms} : <String, int>{},
                    }, reload: widget.reload);
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(s.t('ox_save')),
          ),
        ),
      SwitchListTile(
        key: const Key('ox-t-usepack'),
        contentPadding: EdgeInsets.zero,
        value: p['use_pack'] == true,
        onChanged: l ? null : (v) => _send(context, 'orgProgramUsePack', {'id': p['id'], 'on': v}, reload: widget.reload),
        title: Text(s.t('ox_usePack', {'amount': fcfa(context, asIntOrNull(widget.partner['pack_balance_xof']) ?? 0)})),
      ),
    ]);
  }
}

// ── Publication ──────────────────────────────────────────────────────────────────────────────────────
class _PublishTab extends StatefulWidget {
  const _PublishTab({required this.program, required this.canEdit, required this.reload});
  final Map<String, dynamic> program;
  final bool canEdit;
  final Future<void> Function() reload;
  @override
  State<_PublishTab> createState() => _PublishTabState();
}

class _PublishTabState extends State<_PublishTab> {
  late final p = widget.program;
  Map<String, dynamic>? _info;
  Object? _error;
  final _reason = TextEditingController();
  final _amount = TextEditingController();
  final _ref = TextEditingController();
  String? _proof;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amount.text = p['due_xof'] == null ? '' : '${p['due_xof']}';
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    for (final c in [_reason, _amount, _ref]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgProgramReadiness', {'id': p['id']}));
      if (mounted) setState(() => (_info = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _submit() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgProgramSubmit', {'id': p['id']}));
      final a = '${jsonMap(r['auto'])['action'] ?? ''}';
      if (mounted) _snack(context, a == 'published' ? s.t('ox_published') : a == 'validated' ? s.t('ox_validatedPay') : s.t('ox_submitted'));
      await widget.reload();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _payDue() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('orgCreditPayStart', {'program_id': p['id']}));
      final amount = asIntOrNull(r['amount_xof']) ?? 0;
      final ctx = '${r['context'] ?? ''}';
      if (!mounted || amount <= 0 || ctx.isEmpty) return;
      final ok = await payWithMobileMoney(
        context,
        amount: amount,
        partnerId: ctx,
        description: '${p['title'] ?? ''}',
        // Le serveur confirme lui-même le paiement : on relit l'espace jusqu'à voir le montant dû réglé.
        confirm: (_) async {
          for (var i = 0; i < 8; i++) {
            final d = jsonMap(await api.fn('orgSpace', {}));
            final now = [for (final x in jsonList(d['partners'])) ...jsonList(x['programs'])].where((x) => x['id'] == p['id']).firstOrNull;
            if ((asIntOrNull(now?['due_xof']) ?? 0) == 0) return;
            await Future<void>.delayed(const Duration(seconds: 3));
          }
          throw Exception(s.t('ox_payPending'));
        },
      );
      if (ok == true) await widget.reload();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _addProof() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _kDocTypes);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('orgDocUpload', {'ext': _kExt[m.type] ?? 'pdf', 'size': m.bytes.length}));
      await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _proof = '${slot['ref']}');
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final d = _info;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final status = '${p['status'] ?? 'draft'}';
    final draft = status == 'draft';
    final ready = jsonMap(d['ready']);
    final missing = _strs(ready['missing']);
    final quote = jsonMap(d['tool_quote']);
    final link = d['link'] == null ? null : jsonMap(d['link']);
    final due = asIntOrNull(p['due_xof']) ?? 0;
    final transfers = jsonList(p['transfers']);
    final e = widget.canEdit;
    return _Pad(children: [
      if (missing.isEmpty)
        ListTile(key: const Key('ox-p-green'), contentPadding: EdgeInsets.zero, leading: const Icon(Icons.check_circle_outline), title: Text(s.t('ox_allGreen')))
      else
        for (final m in missing)
          ListTile(
            key: Key('ox-p-miss-$m'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
            title: Text(s.has('ox_miss_$m') ? s.t('ox_miss_$m') : m),
          ),
      if (quote['applies'] == true)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.t('ox_toolPrice'), style: Theme.of(context).textTheme.titleSmall),
              if (jsonList(quote['lines']).isEmpty) Text(s.t('ox_noRules')),
              for (final l in jsonList(quote['lines']))
                Row(children: [
                  Expanded(child: Text('${l['label'] ?? ''}')),
                  Text(l['amount_xof'] != null ? fcfa(context, asIntOrNull(l['amount_xof'])) : s.t('ox_timing_${l['timing']}')),
                ]),
              Text(s.t('ox_before', {'amount': fcfa(context, asIntOrNull(quote['before_xof']) ?? 0)})),
              if (quote['subscribed'] == true) Text(s.t('ox_subscribed'), style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      if (d['account_required'] == true) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_accountRequired'))),
      if (due > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_due', {'amount': fcfa(context, due)}), key: const Key('ox-p-due'))),
      if (e && status == 'validated' && due > 0)
        Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton(key: const Key('ox-p-pay'), onPressed: _payDue, child: Text(s.t('ox_payDue')))),
      if (e && ['validated', 'published'].contains(status) && (due > 0 || transfers.isNotEmpty))
        Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.t('ox_transferTitle'), style: Theme.of(context).textTheme.titleSmall),
              Text(s.t('ox_transferHint'), style: Theme.of(context).textTheme.bodySmall),
              _Field('ox-p-tamount', _amount, s.t('ox_transferAmount'), digits: true, onChanged: (_) => setState(() {})),
              _Field('ox-p-tref', _ref, s.t('ox_transferRef'), onChanged: (_) => setState(() {})),
              const SizedBox(height: 8),
              OutlinedButton.icon(key: const Key('ox-p-tfile'), icon: const Icon(Icons.attach_file), onPressed: _busy ? null : _addProof, label: Text(_proof == null ? s.t('ox_transferFile') : s.t('ox_mediaReady'))),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('ox-p-tsend'),
                onPressed: _proof == null || _ref.text.trim().isEmpty || (int.tryParse(_amount.text) ?? 0) <= 0 || _busy
                    ? null
                    : () async {
                        final ok = await _send(context, 'orgTransferSubmit', {
                          'program_id': p['id'],
                          'amount_xof': int.parse(_amount.text),
                          'ref': _ref.text.trim(),
                          'file': _proof,
                        }, done: s.t('ox_transferSent'), reload: widget.reload);
                        if (ok && mounted) {
                          _ref.clear();
                          setState(() => _proof = null);
                        }
                      },
                child: Text(s.t('ox_transferSubmit')),
              ),
              for (final x in transfers)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${fcfa(context, asIntOrNull(x['amount_xof']))} · ${x['external_ref'] ?? ''} · ${s.t('ox_transferStatus_${x['status']}')}${x['review_note'] != null ? ' : ${x['review_note']}' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ]),
          ),
        ),
      if (status == 'published' && p['slug'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SelectableText(eventLink('${p['slug']}', p['link_mode'] as String?), key: const Key('ox-p-url')),
        ),
      if (link != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(link['open'] == true ? s.t('ox_linkOpen') : s.t('ox_linkClosed_${link['reason'] ?? 'manual'}'), key: const Key('ox-p-link')),
        ),
      if (e && draft) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton(key: const Key('ox-p-submit'), onPressed: ready['ready'] == true && !_busy ? _submit : null, child: Text(s.t('ox_submit'))),
        ),
        Text(s.t('ox_firstReview'), style: Theme.of(context).textTheme.bodySmall),
      ],
      if (e && status == 'published' && link?['open'] == true)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton(
            key: const Key('ox-p-close'),
            onPressed: () async {
              if (!await _confirm(context, s.t('ox_closeLinkConfirm'), s.t('ox_closeLink')) || !context.mounted) return;
              if (await _send(context, 'orgLinkClose', {'id': p['id']}, reload: widget.reload)) await _load();
            },
            child: Text(s.t('ox_closeLink')),
          ),
        ),
      if (e && p['cancelled_at'] == null && status != 'closed' && status != 'cancelled')
        Card(
          margin: const EdgeInsets.only(top: 16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.t('ox_cancelTitle'), style: Theme.of(context).textTheme.titleSmall),
              Text(s.t('ox_cancelHint'), style: Theme.of(context).textTheme.bodySmall),
              _Field('ox-p-reason', _reason, s.t('ox_reason'), onChanged: (_) => setState(() {})),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('ox-p-cancel'),
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error, foregroundColor: Theme.of(context).colorScheme.onError),
                onPressed: _reason.text.trim().length < 3
                    ? null
                    : () async {
                        if (!await _confirm(context, s.t('ox_cancelConfirm'), s.t('ox_cancelProgram')) || !context.mounted) return;
                        await _send(context, 'orgProgramCancel', {'id': p['id'], 'reason': _reason.text.trim()}, done: s.t('ox_programCancelled'), reload: widget.reload);
                      },
                child: Text(s.t('ox_cancelProgram')),
              ),
            ]),
          ),
        ),
    ]);
  }
}

// ── Inscrits ─────────────────────────────────────────────────────────────────────────────────────────
class _ParticipantsTab extends StatefulWidget {
  const _ParticipantsTab({required this.program, required this.canEdit});
  final Map<String, dynamic> program;
  final bool canEdit;
  @override
  State<_ParticipantsTab> createState() => _ParticipantsTabState();
}

class _ParticipantsTabState extends State<_ParticipantsTab> {
  List<Map<String, dynamic>>? _list;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgParticipants', {'program_id': widget.program['id']}));
      if (mounted) setState(() => (_list = jsonList(r['participants']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _decide(Map<String, dynamic> b, bool approve) async {
    final s = S.of(context);
    final text = await showDialog<String>(context: context, builder: (_) => _DecisionDialog(approve: approve));
    if (text == null || !mounted) return;
    await _send(context, 'orgBeneficiaryDecide', {'id': b['id'], 'approve': approve, if (text.isNotEmpty) 'note': text},
        done: s.t(approve ? 'ox_approved' : 'ox_rejected'), reload: _load);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final list = _list;
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (list == null) return const Center(child: CircularProgressIndicator());
    final active = list.where((b) => b['cancelled_at'] == null).length;
    return RefreshIndicator(
      onRefresh: _load,
      child: _Pad(children: [
        Text(s.t('ox_participantsCount', {'n': '$active'}), key: const Key('ox-pa-count'), style: Theme.of(context).textTheme.titleSmall),
        if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('ox_noParticipants'))),
        for (final b in list)
          Card(
            key: Key('ox-pa-${b['id']}'),
            child: ListTile(
              title: Text('${b['full_name'] ?? b['email'] ?? ''}'),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text([
                  if (b['status'] != null && b['cancelled_at'] == null) s.t('ox_st_${b['status']}'),
                  if (jsonMap(b['offer'])['label'] != null) '${jsonMap(b['offer'])['label']}',
                  if (b['pay_status'] != null) s.t('ox_pay_${b['pay_status']}'),
                  if (b['cancelled_at'] != null) s.t('ox_cancelled'),
                ].join(' · ')),
                if (b['decision_note'] != null) Text('${b['decision_note']}'),
                // Candidature en attente : accepter ou refuser, avec une note facultative (orgBeneficiaryDecide).
                if (widget.canEdit && b['status'] == 'pending' && b['cancelled_at'] == null)
                  Wrap(spacing: 8, children: [
                    FilledButton(
                      key: Key('ox-pa-approve-${b['id']}'),
                      onPressed: () => _decide(b, true),
                      child: Text(s.t('ox_approve')),
                    ),
                    OutlinedButton(
                      key: Key('ox-pa-reject-${b['id']}'),
                      onPressed: () => _decide(b, false),
                      child: Text(s.t('ox_reject')),
                    ),
                  ]),
              ]),
              trailing: !widget.canEdit || b['cancelled_at'] != null
                  ? null
                  : IconButton(
                      key: Key('ox-pa-remove-${b['id']}'),
                      tooltip: s.t('ox_remove'),
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () async {
                        final paid = b['pay_status'] == 'paid';
                        if (!await _confirm(context, paid ? s.t('ox_removePaidConfirm') : s.t('ox_removeConfirm'), s.t('ox_remove')) || !context.mounted) return;
                        if (await _send(context, 'orgParticipantCancel', {'beneficiary_id': b['id']}, done: s.t('ox_removed'))) await _load();
                      },
                    ),
            ),
          ),
      ]),
    );
  }
}

// ── Jour de l'événement : changer ou annuler une séance (parité du 28/12/2026) ────────────────────────────
// Mêmes règles que le site (orgSessionChange, orgSessionCancel) : tablette ou ordinateur, tous les inscrits
// prévenus ; une séance annulée est remboursée au prorata aux inscrits payés dont la formule la comprend.
class OrgSessionChangeScreen extends StatefulWidget {
  const OrgSessionChangeScreen({super.key, required this.session});
  final Map<String, dynamic> session;
  @override
  State<OrgSessionChangeScreen> createState() => _OrgSessionChangeScreenState();
}

class _OrgSessionChangeScreenState extends State<OrgSessionChangeScreen> {
  late final x = widget.session;
  late final _place = _tc(x['place_label']);
  late final _address = _tc(x['address']);
  late final _meet = _tc(x['meet_label']);
  final _note = TextEditingController();
  late DateTime? _starts = _wall(x['starts_at']), _ends = _wall(x['ends_at']), _meetAt = _wall(x['meet_at']);
  bool _postpone = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_place, _address, _meet, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready => _starts != null && _ends != null && _ends!.isAfter(_starts!);

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    final onsite = x['mode'] == 'onsite';
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgSessionChange', {
        'session_id': x['id'],
        'starts_at': _iso(_starts),
        'ends_at': _iso(_ends),
        if (onsite) 'place_label': _t(_place),
        if (onsite) 'address': _t(_address),
        'meet_label': _t(_meet),
        'meet_at': _t(_meet) == null ? null : _iso(_meetAt),
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
        if (_postpone) 'postpone': true,
      }));
      if (!mounted) return;
      _snack(context, s.t('ol_changed', {'n': '${r['told'] ?? 0}'}));
      Navigator.pop(context, <String, dynamic>{...x, ...jsonMap(r['after'])});
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final onsite = x['mode'] == 'onsite';
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ol_change'))),
      body: _Pad(children: [
        Text('${x['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
        _When('ol-ch-starts', s.t('ox_starts'), _starts, (v) => setState(() => _starts = v)),
        _When('ol-ch-ends', s.t('ox_ends'), _ends, (v) => setState(() => _ends = v), after: _starts),
        if (onsite) ...[
          _Field('ol-ch-place', _place, s.t('ox_place')),
          _Field('ol-ch-address', _address, s.t('ox_address')),
        ],
        _Field('ol-ch-meet', _meet, s.t('ox_meetLabel'), onChanged: (_) => setState(() {})),
        if (_meet.text.trim().isNotEmpty) _When('ol-ch-meet-at', s.t('ox_meetAt'), _meetAt, (v) => setState(() => _meetAt = v)),
        _Field('ol-ch-note', _note, s.t('ol_reason')),
        CheckboxListTile(
          key: const Key('ol-ch-postpone'),
          value: _postpone,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(s.t('ol_postpone')),
          subtitle: Text(s.t('ol_postponeHint')),
          onChanged: (v) => setState(() => _postpone = v ?? false),
        ),
        Text(s.t('ol_changeHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('ol-ch-save'),
          onPressed: _busy || !_ready ? null : _save,
          child: Text(s.t('ol_sendChange')),
        ),
      ]),
    );
  }
}

class OrgSessionCancelScreen extends StatefulWidget {
  const OrgSessionCancelScreen({super.key, required this.session});
  final Map<String, dynamic> session;
  @override
  State<OrgSessionCancelScreen> createState() => _OrgSessionCancelScreenState();
}

class _OrgSessionCancelScreenState extends State<OrgSessionCancelScreen> {
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    final s = S.of(context);
    if (!await _confirm(context, s.t('ol_cancelSessionText'), s.t('ol_cancelSessionConfirm')) || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgSessionCancel', {
        'session_id': widget.session['id'],
        'reason': _reason.text.trim(),
      }));
      if (!mounted) return;
      _snack(context, s.t('ol_sessionCancelled', {'r': '${r['refunds'] ?? 0}', 'n': '${r['told'] ?? 0}'}));
      Navigator.pop(context, <String, dynamic>{
        ...widget.session,
        'cancelled_at': DateTime.now().toUtc().toIso8601String(),
        'cancel_reason': _reason.text.trim(),
      });
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ol_cancelSession'))),
      body: _Pad(children: [
        Text('${widget.session['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(s.t('ol_cancelSessionText')),
        _Field('ol-cancel-reason', _reason, s.t('ol_cancelReason'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('ol-cancel-send'),
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: _busy || _reason.text.trim().length < 3 ? null : _cancel,
          child: Text(s.t('ol_cancelSessionConfirm')),
        ),
      ]),
    );
  }
}

// ── Offrir des places sur une formation ou un événement de CORABEILLE (parité du 28/12/2026) ─────────────
// Comme le site (OrgSponsorCreate) : orgCorabeilleTargets pour le choix, orgProgramSave (source corabeille,
// prix de la cible) puis orgProgramSubmit ; l'équipe valide, puis le crédit est payé et l'offre publiée.
class OrgSponsorCreateScreen extends StatefulWidget {
  const OrgSponsorCreateScreen({super.key, required this.partner});
  final Map<String, dynamic> partner;
  @override
  State<OrgSponsorCreateScreen> createState() => _OrgSponsorCreateScreenState();
}

const _sponsorExtra = ['city', 'gender', 'birth_year', 'education_level', 'occupation', 'organization', 'beekeeping_experience'];

class _OrgSponsorCreateScreenState extends State<OrgSponsorCreateScreen> {
  Map<String, dynamic>? _targets;
  Object? _error;
  String _kind = 'formation';
  String? _target;
  String? _ticket;
  String _nature = 'scholarship';
  String _payment = 'prepaid';
  final _seats = TextEditingController();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _extra = <String>{'city'};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    for (final c in [_seats, _title, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgCorabeilleTargets', {}));
      if (mounted) setState(() => (_targets = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Map<String, dynamic>> get _formations => jsonList(_targets?['formations']);
  List<Map<String, dynamic>> get _events => jsonList(_targets?['events']);
  Map<String, dynamic>? get _event => _events.where((e) => '${e['id']}' == _target).firstOrNull;
  int get _seatCount => int.tryParse(_seats.text) ?? 0;

  int? get _price {
    if (_kind == 'formation') return asIntOrNull(_formations.where((f) => '${f['id']}' == _target).firstOrNull?['price_xof']);
    return asIntOrNull(jsonList(_event?['ticket_types']).where((t) => '${t['id']}' == _ticket).firstOrNull?['price_xof']);
  }

  bool get _ready =>
      _target != null && (_kind == 'formation' || _ticket != null) && _seatCount >= 1 && _title.text.trim().length >= 3;

  Future<void> _submit() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await api.fn('orgProgramSave', {
        'partner_id': widget.partner['id'],
        'source': 'corabeille',
        'target_kind': _kind,
        if (_kind == 'formation') 'formation_id': _target else ...{'evenement_id': _target, 'ticket_type_id': _ticket},
        'price_mode': 'target',
        'title': _title.text.trim(),
        if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
        'nature': _nature,
        'visibility': 'public',
        'follow_up': false,
        'payment_mode': _payment,
        'collect_fields': ['full_name', ..._sponsorExtra.where(_extra.contains)],
        'filters': <Object>[],
        'attestation': {'signers': 'org'},
        'entry_mode': 'account_qr',
        'seats': _seatCount,
      }));
      await api.fn('orgProgramSubmit', {'id': r['id']});
      if (!mounted) return;
      _snack(context, s.t('osp_sent'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = _targets;
    Widget body;
    if (_error != null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (t == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final none = _formations.isEmpty && _events.isEmpty;
      final targets = _kind == 'formation'
          ? {
              for (final f in _formations)
                '${f['id']}': '${f['title'] ?? ''} · ${asIntOrNull(f['price_xof']) == null || asIntOrNull(f['price_xof']) == 0 ? s.t('osp_free') : fcfa(context, asIntOrNull(f['price_xof']))}',
            }
          : {for (final e in _events) '${e['id']}': '${e['title'] ?? ''} · ${dateTime(context, DateTime.tryParse('${e['starts_at'] ?? ''}'))}'};
      final price = _price;
      body = _Pad(children: [
        Text(s.t('osp_intro')),
        if (none) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('osp_none'))),
        _Pick('osp-kind', s.t('osp_kind'), _kind, {'formation': s.t('osp_kind_formation'), 'event': s.t('osp_kind_event')},
            (v) => setState(() => (_kind = v, _target = null, _ticket = null))),
        if (targets.isNotEmpty)
          _Pick('osp-target', s.t(_kind == 'formation' ? 'osp_formation' : 'osp_event'), _target ?? '', targets,
              (v) => setState(() => (_target = v, _ticket = null))),
        if (_kind == 'event' && _event != null && jsonList(_event!['ticket_types']).isNotEmpty)
          _Pick(
            'osp-ticket',
            s.t('osp_ticket'),
            _ticket ?? '',
            {
              for (final x in jsonList(_event!['ticket_types']))
                '${x['id']}': '${x['label'] ?? ''} · ${fcfa(context, asIntOrNull(x['price_xof']))} · ${s.t('osp_left', {'n': '${x['left'] ?? 0}'})}',
            },
            (v) => setState(() => _ticket = v),
          ),
        _Field('osp-seats', _seats, s.t('osp_seats'), digits: true, onChanged: (_) => setState(() {})),
        _Pick('osp-nature', s.t('osp_nature'), _nature,
            {for (final v in ['scholarship', 'sponsorship', 'subsidy']) v: s.t('osp_nature_$v')}, (v) => setState(() => _nature = v)),
        if (widget.partner['invoice_allowed'] == true)
          _Pick('osp-payment', s.t('osp_payment'), _payment,
              {for (final v in ['prepaid', 'invoice']) v: s.t('osp_payment_$v')}, (v) => setState(() => _payment = v)),
        _Field('osp-title', _title, s.t('osp_name'), onChanged: (_) => setState(() {})),
        _Field('osp-desc', _desc, s.t('osp_description'), lines: 3),
        Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('osp_ask'))),
        for (final k in _sponsorExtra)
          CheckboxListTile(
            key: Key('osp-extra-$k'),
            value: _extra.contains(k),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(s.t('oe_f_$k')),
            onChanged: (v) => setState(() => v == true ? _extra.add(k) : _extra.remove(k)),
          ),
        if (price != null && _seatCount >= 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(s.t('osp_estimate', {'a': fcfa(context, price * _seatCount), 'n': '$_seatCount'})),
          ),
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('osp_steps'), style: Theme.of(context).textTheme.bodySmall)),
        const SizedBox(height: 12),
        FilledButton(key: const Key('osp-submit'), onPressed: _busy || !_ready ? null : _submit, child: Text(s.t('osp_submit'))),
      ]);
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('osp_title'))), body: body);
  }
}

/// Note facultative d'une décision ; renvoie le texte (vide possible), ou rien si on revient en arrière.
class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.approve});
  final bool approve;
  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _note = TextEditingController();
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final label = s.t(widget.approve ? 'ox_approve' : 'ox_reject');
    return AlertDialog(
      title: Text(label),
      content: TextField(
        key: const Key('ox-pa-note'),
        controller: _note,
        maxLength: 300,
        decoration: InputDecoration(labelText: s.t('ox_decisionNote')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('ox_back'))),
        FilledButton(key: const Key('ox-pa-decide'), onPressed: () => Navigator.pop(context, _note.text.trim()), child: Text(label)),
      ],
    );
  }
}
