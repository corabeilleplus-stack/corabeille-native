// Gestion complète d'un événement dans l'application (14/12/2026, plan unifié, lot 1) : même
// contenu que /admin/evenements du site, sans renvoi. Le serveur refait chaque contrôle (rôles
// de l'entité Evenement, ev_is_staff) :
// - Fiche : création et modification (evenementSave, schéma strict de l'entité), suppression
//   (evenementDelete).
// - Billetterie : catégories (prix, places, numéros, paiement en plusieurs fois), billets vendus,
//   annulation avec motif (eventTicketingAdmin, eventTicketingSave, ticketCancel).
// - Accès : public ou membres, invités par membre (eventAccessGet, eventAudienceSave).
// - Paiement en plusieurs fois : acompte et échéances, total 100 % (paymentScheduleGet/Save ;
//   aussi pour les formations).
// - Entrée : QR d'entrée à afficher à la porte, horaires, nouveau QR (entryQr, entrySettingsSave).
// - Paiement à la porte : demande Mobile Money au numéro du billet ou à un autre, suivi
//   (entryPayRequest, entryPayCheck), utilisé par le contrôle des entrées.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/qr_view.dart';
import '../ui/reason_dialog.dart';

const kEventTypes = [
  'formation', 'atelier', 'campagne', 'evenement_marketing', 'sondage', 'promotion', 'demande_emploi',
  'demande_service', 'conference', 'autre',
];
const kEventStatuts = ['planifie', 'live', 'termine', 'annule'];

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

String _money(num v) =>
    '${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F CFA';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ── Fiche ───────────────────────────────────────────────────────────────────────────────────

/// Créer ou modifier un événement (mêmes champs que le site). Renvoie les valeurs à enregistrer.
class EventFormSheet extends StatefulWidget {
  const EventFormSheet({super.key, this.event});
  final Map<String, dynamic>? event;
  @override
  State<EventFormSheet> createState() => _EventFormSheetState();
}

class _EventFormSheetState extends State<EventFormSheet> {
  Map<String, dynamic> get _e => widget.event ?? const {};
  late final _titre = TextEditingController(text: '${_e['titre'] ?? ''}');
  late final _desc = TextEditingController(text: '${_e['description'] ?? ''}');
  late final _lieu = TextEditingController(text: '${_e['lieu'] ?? ''}');
  late final _lat = TextEditingController(text: _e['latitude'] == null ? '' : '${_e['latitude']}');
  late final _lng = TextEditingController(text: _e['longitude'] == null ? '' : '${_e['longitude']}');
  late final _meeting = TextEditingController(text: '${_e['meeting_url'] ?? ''}');
  late final _max = TextEditingController(text: _e['max_participants'] == null ? '' : '${_e['max_participants']}');
  late String _type = kEventTypes.contains(_e['type']) ? '${_e['type']}' : 'formation';
  late String _statut = kEventStatuts.contains(_e['statut']) ? '${_e['statut']}' : 'planifie';
  late String _access = ['free', 'enrolled', 'paid'].contains(_e['access']) ? '${_e['access']}' : 'free';
  late DateTime? _start = DateTime.tryParse('${_e['date_debut'] ?? ''}')?.toLocal();
  late DateTime? _end = DateTime.tryParse('${_e['date_fin'] ?? ''}')?.toLocal();
  late bool _featured = _e['is_featured'] == true;
  late bool _published = _e['is_published'] == true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_titre, _desc, _lieu, _lat, _lng, _meeting, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? base) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 3),
      initialDate: base ?? now,
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base ?? DateTime(2000, 1, 1, 9)));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.event == null ? s.t('ea_new') : s.t('ea_edit'), style: Theme.of(context).textTheme.titleMedium),
            TextField(key: const Key('ea-titre'), controller: _titre, maxLength: 200, decoration: InputDecoration(labelText: s.t('ea_titre'))),
            TextField(
              controller: _desc,
              minLines: 3,
              maxLines: 8,
              decoration: InputDecoration(labelText: s.t('ea_desc'), alignLabelWithHint: true),
            ),
            DropdownButtonFormField<String>(
              key: const Key('ea-type'),
              isExpanded: true,
              initialValue: _type,
              decoration: InputDecoration(labelText: s.t('ea_type')),
              items: [for (final t in kEventTypes) DropdownMenuItem(value: t, child: Text(s.t('ea_type_$t')))],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('ea-start'),
                  onPressed: () async {
                    final d = await _pick(_start);
                    if (d != null) setState(() => _start = d);
                  },
                  icon: const Icon(Icons.event),
                  label: Text(_start == null ? s.t('ea_start') : dateTime(context, _start)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('ea-end'),
                  onPressed: () async {
                    final d = await _pick(_end ?? _start);
                    if (d != null) setState(() => _end = d);
                  },
                  icon: const Icon(Icons.event_available),
                  label: Text(_end == null ? s.t('ea_end') : dateTime(context, _end)),
                ),
              ),
            ]),
            TextField(key: const Key('ea-lieu'), controller: _lieu, decoration: InputDecoration(labelText: s.t('ea_lieu'))),
            Row(children: [
              Expanded(child: TextField(controller: _lat, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: s.t('ea_lat')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _lng, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: s.t('ea_lng')))),
            ]),
            TextField(controller: _meeting, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: s.t('ea_meeting'), helperText: s.t('ea_meetingHint'))),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _access,
              decoration: InputDecoration(labelText: s.t('ea_access')),
              items: [for (final a in ['free', 'enrolled', 'paid']) DropdownMenuItem(value: a, child: Text(s.t('ea_access_$a')))],
              onChanged: (v) => setState(() => _access = v ?? _access),
            ),
            TextField(controller: _max, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ea_max'))),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _statut,
              decoration: InputDecoration(labelText: s.t('ea_statut')),
              items: [for (final t in kEventStatuts) DropdownMenuItem(value: t, child: Text(s.t('ea_statut_$t')))],
              onChanged: (v) => setState(() => _statut = v ?? _statut),
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: _featured, onChanged: (v) => setState(() => _featured = v), title: Text(s.t('ea_featured'))),
            SwitchListTile(
              key: const Key('ea-published'),
              contentPadding: EdgeInsets.zero,
              value: _published,
              onChanged: (v) => setState(() => _published = v),
              title: Text(s.t('ea_published')),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('ea-save'),
              onPressed: () {
                if (_titre.text.trim().length < 2) return setState(() => _error = s.t('ea_titreRule'));
                if (_start == null) return setState(() => _error = s.t('ea_startRule'));
                if (_end != null && _end!.isBefore(_start!)) return setState(() => _error = s.t('ea_endRule'));
                final meet = _meeting.text.trim();
                if (meet.isNotEmpty && !meet.startsWith('https://')) return setState(() => _error = s.t('ea_httpsRule'));
                final max = _max.text.trim().isEmpty ? null : int.tryParse(_max.text.trim());
                if (_max.text.trim().isNotEmpty && (max == null || max < 1)) return setState(() => _error = s.t('ea_maxRule'));
                Navigator.pop(context, {
                  'titre': _titre.text.trim(),
                  'description': _desc.text.trim(),
                  'type': _type,
                  'date_debut': _start!.toUtc().toIso8601String(),
                  if (_end != null) 'date_fin': _end!.toUtc().toIso8601String(),
                  'lieu': _lieu.text.trim(),
                  'latitude': double.tryParse(_lat.text.trim().replaceAll(',', '.')),
                  'longitude': double.tryParse(_lng.text.trim().replaceAll(',', '.')),
                  'meeting_url': meet,
                  'access': _access,
                  'max_participants': max,
                  'statut': _statut,
                  'is_featured': _featured,
                  'is_published': _published,
                });
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Billetterie ─────────────────────────────────────────────────────────────────────────────

class TicketingScreen extends StatefulWidget {
  const TicketingScreen({super.key, required this.eventId, required this.title});
  final String eventId;
  final String title;
  @override
  State<TicketingScreen> createState() => _TicketingScreenState();
}

class _Row {
  _Row(Map<String, dynamic> t)
    : id = t['id'] as String?,
      label = TextEditingController(text: '${t['label'] ?? ''}'),
      price = TextEditingController(text: '${t['price_xof'] ?? ''}'),
      seats = TextEditingController(text: '${t['seats'] ?? ''}'),
      seatFrom = TextEditingController(text: t['seat_from'] == null ? '' : '${t['seat_from']}'),
      installments = t['installments_allowed'] == true,
      taken = asIntOrNull(t['taken']) ?? 0;
  final String? id;
  final TextEditingController label, price, seats, seatFrom;
  bool installments;
  final int taken;
  void dispose() {
    label.dispose();
    price.dispose();
    seats.dispose();
    seatFrom.dispose();
  }
}

class _TicketingScreenState extends State<TicketingScreen> {
  Map<String, dynamic>? _d;
  List<_Row> _rows = [];
  bool _enabled = false;
  bool _busy = false;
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

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('eventTicketingAdmin', {'evenement_id': widget.eventId}));
      if (!mounted) return;
      for (final r in _rows) {
        r.dispose();
      }
      setState(() {
        _d = d;
        _enabled = jsonMap(d['event'])['ticketing_enabled'] == true;
        _rows = [for (final t in jsonList(d['types'])) if (t['active'] != false) _Row(t)];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    final types = <Map<String, dynamic>>[];
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      final price = int.tryParse(r.price.text.trim()) ?? -1;
      final seats = int.tryParse(r.seats.text.trim()) ?? 0;
      final from = r.seatFrom.text.trim().isEmpty ? null : int.tryParse(r.seatFrom.text.trim());
      if (r.label.text.trim().length < 2 || price < 0 || seats < 1 || seats < r.taken) {
        return _snack(context, s.t('ea_t_rowRule', {'n': '${i + 1}'}));
      }
      types.add({
        if (r.id != null) 'id': r.id,
        'label': r.label.text.trim(),
        'price_xof': price,
        'seats': seats,
        'seat_from': from,
        'installments_allowed': r.installments,
        'active': true,
        'position': i,
      });
    }
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('eventTicketingSave', {'evenement_id': widget.eventId, 'enabled': _enabled, 'types': types});
      if (mounted) _snack(context, s.t('ea_t_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(Map<String, dynamic> t) async {
    final s = S.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('ea_t_cancelTicket'), keyPrefix: 'ea-tk'),
    );
    if (reason == null || reason.trim().length < 3 || !mounted) return;
    try {
      await AppScope.of(context).api.fn('ticketCancel', {'id': t['id'], 'reason': reason.trim()});
      if (mounted) _snack(context, s.t('ea_t_cancelled'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ea_ticketing'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, box) {
              final cats = <Widget>[
                SwitchListTile(
                  key: const Key('ea-t-enabled'),
                  contentPadding: EdgeInsets.zero,
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                  title: Text(s.t('ea_t_enabled')),
                  subtitle: Text(s.t('ea_t_enabledHint')),
                ),
                for (var i = 0; i < _rows.length; i++)
                  Card(
                    key: Key('ea-t-row-$i'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        TextField(key: Key('ea-t-label-$i'), controller: _rows[i].label, maxLength: 60, decoration: InputDecoration(labelText: s.t('ea_t_label'))),
                        Row(children: [
                          Expanded(child: TextField(key: Key('ea-t-price-$i'), controller: _rows[i].price, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ea_t_price')))),
                          const SizedBox(width: 8),
                          Expanded(child: TextField(key: Key('ea-t-seats-$i'), controller: _rows[i].seats, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ea_t_seats'), helperText: _rows[i].taken > 0 ? s.t('ea_t_taken', {'n': '${_rows[i].taken}'}) : null))),
                        ]),
                        TextField(controller: _rows[i].seatFrom, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ea_t_seatFrom'))),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _rows[i].installments,
                          onChanged: (v) => setState(() => _rows[i].installments = v),
                          title: Text(s.t('ea_t_installments')),
                        ),
                        if (_rows[i].taken == 0)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                              icon: const Icon(Icons.delete_outline),
                              label: Text(s.t('sp_remove')),
                            ),
                          ),
                      ]),
                    ),
                  ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (_rows.length < 12)
                    OutlinedButton.icon(
                      key: const Key('ea-t-add'),
                      onPressed: () => setState(() => _rows.add(_Row(const {'price_xof': 0}))),
                      icon: const Icon(Icons.add),
                      label: Text(s.t('ea_t_add')),
                    ),
                  FilledButton.icon(
                    key: const Key('ea-t-save'),
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(s.t('ea_t_save')),
                  ),
                ]),
              ];
              final tickets = jsonList(d['tickets']);
              final types = {for (final t in jsonList(d['types'])) '${t['id']}': '${t['label'] ?? ''}'};
              final sold = tickets.where((t) => t['status'] == 'paid' || t['status'] == 'partially_paid').length;
              final list = ListGroup(
                title: s.t('ea_t_sold', {'n': '$sold'}),
                children: tickets.isEmpty
                    ? [Padding(padding: const EdgeInsets.all(12), child: Text(s.t('ea_t_none')))]
                    : [
                        for (final t in tickets)
                          CompactTile(
                            key: Key('ea-tk-${t['id']}'),
                            icon: t['status'] == 'cancelled' ? Icons.block : Icons.confirmation_number_outlined,
                            title: '${t['full_name'] ?? ''} · ${t['code'] ?? ''}',
                            subtitle: [
                              types['${t['ticket_type_id']}'] ?? '',
                              s.t('ea_t_paid', {'paid': _money(asIntOrNull(t['paid_xof']) ?? 0), 'total': _money(asIntOrNull(t['total_xof']) ?? 0)}),
                              s.t('ea_tk_${t['status'] ?? 'pending'}'),
                              if ('${t['cancel_reason'] ?? ''}'.isNotEmpty) '« ${t['cancel_reason']} »',
                            ].where((x) => x.isNotEmpty).join(' · '),
                            trailing: t['status'] == 'cancelled'
                                ? null
                                : IconButton(
                                    key: Key('ea-tk-cancel-${t['id']}'),
                                    tooltip: s.t('ea_t_cancelTicket'),
                                    onPressed: () => _cancel(t),
                                    icon: const Icon(Icons.cancel_outlined),
                                  ),
                          ),
                      ],
              );
              final wide = box.maxWidth >= 900;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (wide)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: cats)),
                      const SizedBox(width: 20),
                      Expanded(child: list),
                    ])
                  else ...[...cats, const SizedBox(height: 16), list],
                ],
              );
            }),
    );
  }
}

// ── Accès ───────────────────────────────────────────────────────────────────────────────────

class AudienceSheet extends StatefulWidget {
  const AudienceSheet({super.key, required this.eventId});
  final String eventId;
  @override
  State<AudienceSheet> createState() => _AudienceSheetState();
}

class _AudienceSheetState extends State<AudienceSheet> {
  String? _audience;
  double _guests = 0;
  bool _ready = true;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final d = jsonMap(await AppScope.of(context).api.fn('eventAccessGet', {'evenement_id': widget.eventId}));
          if (mounted) {
            setState(() {
              _ready = d['ready'] != false;
              _audience = '${d['audience'] ?? 'public'}';
              _guests = (asIntOrNull(d['guests_per_member']) ?? 0).toDouble();
            });
          }
        } catch (e) {
          if (mounted) _snack(context, errorText(context, e));
        }
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: _audience == null
          ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.t('ea_audience'), style: Theme.of(context).textTheme.titleMedium),
                if (!_ready) Text(s.t('ea_audienceNotReady')),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'public', label: Text(s.t('ea_aud_public'))),
                    ButtonSegment(value: 'members', label: Text(s.t('ea_aud_members'))),
                  ],
                  selected: {_audience!},
                  onSelectionChanged: (v) => setState(() => _audience = v.first),
                ),
                const SizedBox(height: 8),
                Text(_audience == 'members' ? s.t('ea_aud_membersHint') : s.t('ea_aud_publicHint')),
                if (_audience == 'members') ...[
                  const SizedBox(height: 8),
                  Text(s.t('ea_guests', {'n': '${_guests.round()}'})),
                  Slider(value: _guests, min: 0, max: 20, divisions: 20, label: '${_guests.round()}', onChanged: (v) => setState(() => _guests = v)),
                ],
                FilledButton(
                  key: const Key('ea-aud-save'),
                  onPressed: _busy || !_ready
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await AppScope.of(context).api.fn('eventAudienceSave', {
                              'evenement_id': widget.eventId,
                              'audience': _audience,
                              'guests_per_member': _audience == 'members' ? _guests.round() : 0,
                            });
                            if (context.mounted) Navigator.pop(context, true);
                          } catch (e) {
                            if (context.mounted) _snack(context, errorText(context, e));
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                  child: Text(s.t('save')),
                ),
              ],
            ),
    );
  }
}

// ── Paiement en plusieurs fois (événement ou formation) ─────────────────────────────────────

class ScheduleSheet extends StatefulWidget {
  const ScheduleSheet({super.key, required this.kind, required this.targetId});
  final String kind; // evenement | formation
  final String targetId;
  @override
  State<ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<ScheduleSheet> {
  bool _loaded = false;
  bool _ready = true;
  bool _has = false;
  final _deposit = TextEditingController(text: '40');
  final List<(DateTime?, TextEditingController)> _steps = [];
  bool _busy = false;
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
    _deposit.dispose();
    for (final st in _steps) {
      st.$2.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('paymentScheduleGet', {'kind': widget.kind, 'target_id': widget.targetId}));
      final sc = d['schedule'] is Map ? jsonMap(d['schedule']) : null;
      if (!mounted) return;
      setState(() {
        _ready = d['ready'] != false;
        _has = sc != null;
        if (sc != null) {
          _deposit.text = '${sc['deposit_pct'] ?? 40}';
          for (final st in jsonList(sc['steps'])) {
            _steps.add((DateTime.tryParse('${st['due_on']}'), TextEditingController(text: '${st['pct']}')));
          }
        }
        _loaded = true;
      });
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  int get _total =>
      (int.tryParse(_deposit.text.trim()) ?? 0) + _steps.fold<int>(0, (a, st) => a + (int.tryParse(st.$2.text.trim()) ?? 0));

  bool get _valid {
    if ((int.tryParse(_deposit.text.trim()) ?? 0) < 1 || _total != 100) return false;
    DateTime? prev;
    for (final st in _steps) {
      if (st.$1 == null || (int.tryParse(st.$2.text.trim()) ?? 0) < 1) return false;
      if (prev != null && !st.$1!.isAfter(prev)) return false;
      prev = st.$1;
    }
    return true;
  }

  Future<void> _send(bool remove) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('paymentScheduleSave', {
        'kind': widget.kind,
        'target_id': widget.targetId,
        'deposit_pct': remove ? null : int.parse(_deposit.text.trim()),
        'steps': remove ? null : [for (final st in _steps) {'due_on': _iso(st.$1!), 'pct': int.parse(st.$2.text.trim())}],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: !_loaded
          ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.t('ea_schedule'), style: Theme.of(context).textTheme.titleMedium),
                  Text(s.t('ea_scheduleHint')),
                  if (!_ready) Text(s.t('ea_audienceNotReady')),
                  TextField(
                    key: const Key('ea-s-deposit'),
                    controller: _deposit,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: s.t('ea_s_deposit')),
                  ),
                  for (var i = 0; i < _steps.length; i++)
                    Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          key: Key('ea-s-date-$i'),
                          onPressed: () async {
                            final now = DateTime.now();
                            final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 730)), initialDate: _steps[i].$1 ?? now.add(const Duration(days: 30)));
                            if (d != null) setState(() => _steps[i] = (d, _steps[i].$2));
                          },
                          child: Text(_steps[i].$1 == null ? s.t('ea_s_pickDate') : dateTime(context, _steps[i].$1, time: false)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          key: Key('ea-s-pct-$i'),
                          controller: _steps[i].$2,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(suffixText: '%'),
                        ),
                      ),
                      IconButton(
                        tooltip: s.t('sp_remove'),
                        onPressed: () => setState(() => _steps.removeAt(i).$2.dispose()),
                        icon: const Icon(Icons.close),
                      ),
                    ]),
                  if (_steps.length < 12)
                    TextButton.icon(
                      key: const Key('ea-s-add'),
                      onPressed: () => setState(() => _steps.add((null, TextEditingController()))),
                      icon: const Icon(Icons.add),
                      label: Text(s.t('ea_s_add')),
                    ),
                  Text(
                    s.t('ea_s_total', {'n': '$_total'}),
                    style: TextStyle(color: _total == 100 ? null : Theme.of(context).colorScheme.error),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const Key('ea-s-save'),
                    onPressed: _busy || !_ready || !_valid ? null : () => _send(false),
                    child: Text(s.t('save')),
                  ),
                  if (_has)
                    TextButton(
                      onPressed: _busy ? null : () => _send(true),
                      child: Text(s.t('ea_s_remove')),
                    ),
                ],
              ),
            ),
    );
  }
}

// ── Entrée : QR et horaires ─────────────────────────────────────────────────────────────────

class EntrySettingsScreen extends StatefulWidget {
  const EntrySettingsScreen({super.key, required this.eventId});
  final String eventId;
  @override
  State<EntrySettingsScreen> createState() => _EntrySettingsScreenState();
}

class _EntrySettingsScreenState extends State<EntrySettingsScreen> {
  Map<String, dynamic>? _qr;
  DateTime? _from;
  DateTime? _until;
  bool _busy = false;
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
    final api = AppScope.of(context).api;
    try {
      final b = jsonMap(await api.fn('entryBoard', {'event_id': widget.eventId}));
      final q = jsonMap(await api.fn('entryQr', {'event_id': widget.eventId}));
      final st = jsonMap(b['settings']);
      if (mounted) {
        setState(() {
          _qr = q;
          _from = DateTime.tryParse('${st['entry_from'] ?? ''}')?.toLocal();
          _until = DateTime.tryParse('${st['entry_until'] ?? ''}')?.toLocal();
        });
      }
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _save({bool rotate = false}) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('entrySettingsSave', {
        'event_id': widget.eventId,
        'entry_from': _from?.toUtc().toIso8601String(),
        'entry_until': _until?.toUtc().toIso8601String(),
        if (rotate) 'rotate': true,
      });
      if (mounted) _snack(context, rotate ? s.t('ea_e_rotated') : s.t('ea_e_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<DateTime?> _pick(DateTime? base) async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now.subtract(const Duration(days: 1)), lastDate: now.add(const Duration(days: 730)), initialDate: base ?? now);
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base ?? DateTime(2000, 1, 1, 8)));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final url = '${_qr?['url'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ea_entry'))),
      body: _qr == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.t('ea_e_hint')),
                const SizedBox(height: 12),
                if (url.isNotEmpty) Center(child: QrView(url, size: 260)),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.login),
                  title: Text(_from == null ? s.t('ea_e_fromNone') : s.t('ea_e_from', {'d': dateTime(context, _from)})),
                  trailing: TextButton(
                    key: const Key('ea-e-from'),
                    onPressed: () async {
                      final d = await _pick(_from);
                      if (d != null) setState(() => _from = d);
                    },
                    child: Text(s.t('std_pickDate')),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout),
                  title: Text(_until == null ? s.t('ea_e_untilNone') : s.t('ea_e_until', {'d': dateTime(context, _until)})),
                  trailing: TextButton(
                    onPressed: () async {
                      final d = await _pick(_until ?? _from);
                      if (d != null) setState(() => _until = d);
                    },
                    child: Text(s.t('std_pickDate')),
                  ),
                ),
                FilledButton(key: const Key('ea-e-save'), onPressed: _busy ? null : () => _save(), child: Text(s.t('save'))),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('ea-e-rotate'),
                  onPressed: _busy ? null : () => _save(rotate: true),
                  icon: const Icon(Icons.autorenew),
                  label: Text(s.t('ea_e_rotate')),
                ),
                Text(s.t('ea_e_rotateHint'), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
    );
  }
}

// ── Paiement à la porte ─────────────────────────────────────────────────────────────────────

/// Billet pas encore réglé : demande Mobile Money, puis attente de l'accord sur le téléphone
/// du payeur (environ 3 minutes). Renvoie l'entrée enregistrée, ou null.
class DoorPaySheet extends StatefulWidget {
  const DoorPaySheet({super.key, required this.eventId, required this.code, this.due});
  final String eventId;
  final String code;
  final int? due;
  @override
  State<DoorPaySheet> createState() => _DoorPaySheetState();
}

class _DoorPaySheetState extends State<DoorPaySheet> {
  static const _wait = Duration(seconds: 4);
  static const _maxTries = 45;
  final _phone = TextEditingController();
  Map<String, dynamic>? _pending;
  String? _note;
  bool _busy = false;
  Timer? _timer;
  int _tries = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final s = S.of(context);
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('entryPayRequest', {
        'event_id': widget.eventId,
        'code': widget.code,
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      }));
      if (!mounted) return;
      if (r['nothing_due'] == true) return setState(() => _note = s.t('ea_p_nothingDue'));
      _tries = 0;
      setState(() => _pending = r);
      _timer = Timer(_wait, _check);
    } catch (e) {
      if (mounted) setState(() => _note = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    final p = _pending;
    if (p == null || !mounted) return;
    final s = S.of(context);
    _tries++;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('entryPayCheck', {
        'event_id': widget.eventId,
        'code': widget.code,
        'deposit_id': p['deposit_id'],
      }));
      if (!mounted) return;
      switch (r['state']) {
        case 'paid':
          Navigator.pop(context, {...jsonMap(r['entry']), 'direction': 'in'});
          return;
        case 'failed':
          return setState(() => (_pending = null, _note = s.t('ea_p_failed')));
        case 'sandbox':
          return setState(() => (_pending = null, _note = s.t('ea_p_sandbox')));
      }
    } catch (e) {
      if (mounted) setState(() => (_pending = null, _note = errorText(context, e)));
      return;
    }
    if (_tries >= _maxTries) {
      if (mounted) setState(() => (_pending = null, _note = s.t('ea_p_noAnswer')));
      return;
    }
    _timer = Timer(_wait, _check);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = _pending;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('ea_p_title'), style: Theme.of(context).textTheme.titleMedium),
          if (widget.due != null) Text(s.t('ea_p_due', {'x': _money(widget.due!)})),
          const SizedBox(height: 8),
          if (p != null) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(s.t('ea_p_sent', {'x': _money(asIntOrNull(p['amount']) ?? 0), 'phone': '${p['phone'] ?? ''}'})),
          ] else ...[
            TextField(
              key: const Key('ea-p-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: s.t('ea_p_phone')),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('ea-p-ask'),
              onPressed: _busy ? null : _ask,
              icon: const Icon(Icons.smartphone),
              label: Text(s.t('ea_p_ask')),
            ),
          ],
          if (_note != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_note!)),
        ],
      ),
    );
  }
}
