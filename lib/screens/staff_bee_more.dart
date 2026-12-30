// Urgences abeilles côté équipe, suite (14/12/2026, plan unifié, lot 2 ; reprise de ce que la
// session B avait laissé sur le site). Mêmes fonctions et mêmes règles que /admin/urgences ; le
// serveur refait chaque contrôle (administration et responsable des opérations ; organismes et
// réglages : administrateur) :
// - fiche : analyse par l'assistante (beeAlertAnalyseStaff), trajet depuis l'appareil
//   (routeLine), forces de l'ordre (beeAlertForcesCancel), services publics proches prévenus par
//   message ou appel (beeAlertServiceAlert), payeur (beeAlertPayerSet, beeAlertInvoiceResend),
//   organisme public payeur (beeAlertBodySet, beeAlertBodySend, beeAlertContestClear), équipe
//   d'intervention et parts (beeAlertCrewSet), estimation du versement (beeAlertPayoutQuote),
//   preuves demandées (beeAlertProofsRequest) ;
// - signalement saisi par l'équipe (beeAlertStaffReport : appel, WhatsApp, sur place) ;
// - réglages (beeAlertSettings, beeAlertSettingsSave, beeAlertForcesSettingsSave,
//   beeAlertPayoutGridSave, beeAlertServiceSave : annuaire des services) ;
// - organismes publics, conventions et relevés mensuels (beeAlertBodies, beeAlertBodySave,
//   beeAlertBodySettingsSave, beeAlertStatementSend, beeAlertStatementPaid).
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import 'route_map.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/text_prompt.dart';

const kBeeKinds = ['attaque', 'essaim', 'batiment', 'autre'];
const kPlaceTypes = ['voie', 'marche', 'ecole', 'sante', 'administration', 'culte', 'autre'];
const kServiceKinds = ['police', 'pompiers', 'mairie', 'sante', 'autre'];
const kPayoutKinds = ['attaque', 'essaim', 'batiment', 'autre', 'deplacement'];

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

String _xof(num v) => '${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F CFA';

String? _nz(String v) => v.trim().isEmpty ? null : v.trim();

// ── Fiche : blocs ajoutés ───────────────────────────────────────────────────────────────────

class BeeAlertExtras extends StatefulWidget {
  const BeeAlertExtras({super.key, required this.data, required this.onChanged});
  final Map<String, dynamic> data;
  final Future<void> Function() onChanged;
  @override
  State<BeeAlertExtras> createState() => _BeeAlertExtrasState();
}

class _BeeAlertExtrasState extends State<BeeAlertExtras> {
  bool _busy = false;
  String? _route;
  String? _quote;

  Map<String, dynamic> get _a => jsonMap(widget.data['alert']);
  bool get _open => !{'termine', 'annule', 'faux'}.contains(_a['status']);

  Future<Object?> _run(String fn, Map<String, dynamic> args, {String? done}) async {
    setState(() => _busy = true);
    try {
      final r = await AppScope.of(context).api.fn(fn, args);
      if (mounted) _snack(context, done ?? S.of(context).t('bm_saved'));
      await widget.onChanged();
      return r;
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _routeFromHere() async {
    final s = S.of(context);
    final lat = (_a['lat'] as num?)?.toDouble();
    final lng = (_a['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) _snack(context, s.t('bm_noLocation'));
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final r = jsonMap(await AppScope.of(context).api.fn('routeLine', {
        'from': [p.latitude, p.longitude],
        'to': [lat, lng],
        'profile': 'driving-car',
      }));
      if (!mounted) return;
      setState(() => _route = r['distance_km'] == null
          ? s.t('bm_routeStraight')
          : s.t('bm_routeLine', {'km': '${r['distance_km']}', 'min': '${r['duration_min'] ?? '?'}'}));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = widget.data;
    final a = _a;
    final staff = d['staff'] == true;
    if (!staff) return const SizedBox.shrink();
    final services = jsonList(d['services']);
    final forces = a.containsKey('forces_state') ? '${a['forces_state'] ?? ''}' : null;
    final body = d['body'] is Map ? jsonMap(d['body']) : null;
    final showCrew = a['responder_id'] != null && a['validated_at'] == null && !{'annule', 'faux'}.contains(a['status']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Assistante et trajet.
        ListGroup(
          title: s.t('bm_assist'),
          children: [
            CompactTile(
              key: const Key('bm-ai'),
              icon: Icons.auto_awesome_outlined,
              title: '${a['ai_summary'] ?? ''}'.isEmpty ? s.t('bm_aiNone') : '${a['ai_summary']}',
              subtitle: a['ai_urgency'] == null ? null : s.t('bm_aiUrgency', {'n': '${a['ai_urgency']}'}),
              trailing: TextButton(
                key: const Key('bm-ai-run'),
                onPressed: _busy ? null : () => _run('beeAlertAnalyseStaff', {'id': a['id']}, done: s.t('bm_aiDone')),
                child: Text(s.t('bm_aiRun')),
              ),
            ),
            if (_open && a['lat'] != null && a['lng'] != null)
              CompactTile(
                key: const Key('bm-route'),
                icon: Icons.route_outlined,
                title: _route ?? s.t('bm_routeAsk'),
                onTap: _routeFromHere,
              ),
            if (a['lat'] != null && a['lng'] != null)
              CompactTile(
                key: const Key('bm-map'),
                icon: Icons.map_outlined,
                title: s.t('rm_show'),
                onTap: () => openRouteMap(context, a['lat'] as num, a['lng'] as num, label: '${a['code'] ?? ''}'),
              ),
          ],
        ),
        // Forces de l'ordre.
        if (forces != null && forces.isNotEmpty)
          ListGroup(
            title: s.t('bm_forces'),
            children: [
              CompactTile(
                key: const Key('bm-forces'),
                icon: Icons.local_police_outlined,
                title: s.t('bm_forces_$forces'),
                subtitle: forces == 'attente' && a['forces_due_at'] != null
                    ? s.t('bm_forcesAt', {'d': dateTime(context, DateTime.tryParse('${a['forces_due_at']}'))})
                    : null,
                trailing: forces == 'attente' || forces == 'revue'
                    ? TextButton(
                        key: const Key('bm-forces-cancel'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final note = await promptText(context, title: s.t('bm_forcesCancel'), label: s.t('bm_forcesWhy'), keyPrefix: 'bm-forces');
                                if (note == null || !mounted) return;
                                await _run('beeAlertForcesCancel', {'id': a['id'], if (note.isNotEmpty) 'note': note});
                              },
                        child: Text(s.t('bm_forcesCancel')),
                      )
                    : null,
              ),
              CompactTile(
                icon: a['phone_verified_at'] != null ? Icons.verified_outlined : Icons.phone_disabled_outlined,
                title: a['phone_verified_at'] != null
                    ? s.t('bm_phoneOk', {'d': dateTime(context, DateTime.tryParse('${a['phone_verified_at']}'))})
                    : s.t('bm_phoneWaiting'),
              ),
            ],
          ),
        // Services publics proches.
        if (_open && services.isNotEmpty)
          ListGroup(
            title: s.t('bm_services'),
            children: [
              for (final sv in services)
                CompactTile(
                  key: Key('bm-svc-${sv['id']}'),
                  icon: Icons.account_balance_outlined,
                  title: '${sv['name'] ?? ''}',
                  subtitle: [
                    s.t('bm_svc_${sv['kind'] ?? 'autre'}'),
                    if (sv['km'] != null) s.t('bm_km', {'n': '${sv['km']}'}),
                    if (sv['message'] != null) s.t('bm_svcMessaged'),
                    if (sv['call'] != null) s.t('bm_svcCalled'),
                  ].join(' · '),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      key: Key('bm-svc-msg-${sv['id']}'),
                      tooltip: s.t('bm_svcMessage'),
                      onPressed: _busy || ('${sv['whatsapp'] ?? ''}${sv['email'] ?? ''}').isEmpty
                          ? null
                          : () => _run('beeAlertServiceAlert', {'id': a['id'], 'service_id': sv['id'], 'message': true, 'call': false}, done: s.t('bm_svcSent')),
                      icon: const Icon(Icons.message_outlined),
                    ),
                    IconButton(
                      key: Key('bm-svc-call-${sv['id']}'),
                      tooltip: s.t('bm_svcCall'),
                      onPressed: _busy || '${sv['phone'] ?? ''}'.isEmpty
                          ? null
                          : () => _run('beeAlertServiceAlert', {'id': a['id'], 'service_id': sv['id'], 'message': false, 'call': true}, done: s.t('bm_svcSent')),
                      icon: const Icon(Icons.call_outlined),
                    ),
                  ]),
                ),
            ],
          ),
        // Payeur.
        ListGroup(
          title: s.t('bm_payer'),
          children: [
            CompactTile(
              key: const Key('bm-payer'),
              icon: Icons.person_outline,
              title: '${a['payer_name'] ?? ''}'.isEmpty ? s.t('bm_payerNone') : '${a['payer_name']} · ${a['payer_phone'] ?? ''}',
              subtitle: a['terms_accepted_at'] != null
                  ? s.t('bm_termsOk', {'d': dateTime(context, DateTime.tryParse('${a['terms_accepted_at']}'))})
                  : s.t('bm_termsNo'),
              trailing: TextButton(
                key: const Key('bm-payer-edit'),
                onPressed: _busy
                    ? null
                    : () async {
                        final v = await showModalBottomSheet<Map<String, dynamic>>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => _PayerSheet(name: '${a['payer_name'] ?? ''}', phone: '${a['payer_phone'] ?? ''}'),
                        );
                        if (v != null && mounted) await _run('beeAlertPayerSet', {'id': a['id'], ...v});
                      },
                child: Text(s.t('bm_edit')),
              ),
            ),
            if (a['status'] == 'termine' && (asIntOrNull(a['price_xof']) ?? 0) > 0 && a['paid_at'] == null && a['place_kind'] != 'public')
              CompactTile(
                key: const Key('bm-invoice-resend'),
                icon: Icons.send_outlined,
                title: s.t('bm_resend'),
                subtitle: a['invoice_link_sent_at'] == null
                    ? null
                    : s.t('bm_sentOn', {'d': dateTime(context, DateTime.tryParse('${a['invoice_link_sent_at']}'))}),
                onTap: _busy ? null : () => _run('beeAlertInvoiceResend', {'id': a['id']}, done: s.t('bm_resent')),
              ),
          ],
        ),
        // Organisme public payeur.
        if (body != null) _BodyBlock(alert: a, info: body, busy: _busy, run: _run),
        // Équipe d'intervention et versement.
        if (showCrew) _CrewEditor(data: d, busy: _busy, run: _run),
        if (showCrew && a['status'] == 'termine')
          ListGroup(
            title: s.t('bm_payoutTitle'),
            children: [
              CompactTile(
                key: const Key('bm-quote'),
                icon: Icons.calculate_outlined,
                title: _quote ?? s.t('bm_quoteAsk'),
                onTap: () async {
                  final km = await promptText(
                    context,
                    title: s.t('bm_quoteAsk'),
                    initial: d['default_distance_km'] == null ? '' : '${d['default_distance_km']}',
                    label: s.t('bm_distance'),
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    keyPrefix: 'bm-quote',
                  );
                  final dist = double.tryParse((km ?? '').replaceAll(',', '.'));
                  if (dist == null || !context.mounted) return;
                  try {
                    final r = jsonMap(await AppScope.of(context).api.fn('beeAlertPayoutQuote', {'id': a['id'], 'outcome': 'fait', 'distance_km': dist}));
                    if (mounted) {
                      setState(() => _quote = r['amount'] == null ? s.t('bm_noQuote') : s.t('bm_quote', {'x': _xof(asIntOrNull(r['amount']) ?? 0), 'km': '$dist'}));
                    }
                  } catch (e) {
                    if (context.mounted) _snack(context, errorText(context, e));
                  }
                },
              ),
              CompactTile(
                key: const Key('bm-proofs-request'),
                icon: Icons.add_a_photo_outlined,
                title: s.t('bm_proofsRequest'),
                subtitle: a['proofs_requested_at'] == null
                    ? null
                    : s.t('bm_sentOn', {'d': dateTime(context, DateTime.tryParse('${a['proofs_requested_at']}'))}),
                onTap: _busy
                    ? null
                    : () async {
                        final note = await promptText(context, title: s.t('bm_proofsRequest'), label: s.t('bm_proofsWhat'), multiline: true, keyPrefix: 'bm-proofs');
                        if (note == null || note.length < 5 || !mounted) return;
                        await _run('beeAlertProofsRequest', {'id': a['id'], 'note': note}, done: s.t('bm_proofsSent'));
                      },
              ),
            ],
          ),
      ],
    );
  }
}

class _PayerSheet extends StatefulWidget {
  const _PayerSheet({required this.name, required this.phone});
  final String name;
  final String phone;
  @override
  State<_PayerSheet> createState() => _PayerSheetState();
}

class _PayerSheetState extends State<_PayerSheet> {
  late final _name = TextEditingController(text: widget.name);
  late final _phone = TextEditingController(text: widget.phone);
  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('bm_payer'), style: Theme.of(context).textTheme.titleMedium),
        TextField(key: const Key('bm-payer-name'), controller: _name, decoration: InputDecoration(labelText: s.t('bm_name'))),
        TextField(key: const Key('bm-payer-phone'), controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: s.t('bm_phone'))),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('bm-payer-save'),
          onPressed: () {
            if (_name.text.trim().length < 2 || _phone.text.trim().length < 8) return;
            Navigator.pop(context, {'name': _name.text.trim(), 'phone': _phone.text.trim()});
          },
          child: Text(S.of(context).t('save')),
        ),
      ]),
    );
  }
}

class _BodyBlock extends StatefulWidget {
  const _BodyBlock({required this.alert, required this.info, required this.busy, required this.run});
  final Map<String, dynamic> alert;
  final Map<String, dynamic> info;
  final bool busy;
  final Future<Object?> Function(String, Map<String, dynamic>, {String? done}) run;
  @override
  State<_BodyBlock> createState() => _BodyBlockState();
}

class _BodyBlockState extends State<_BodyBlock> {
  late String? _body = widget.info['chosen'] == true ? widget.alert['body_id'] as String? : null;
  late String? _place = kPlaceTypes.contains(widget.alert['place_type']) ? '${widget.alert['place_type']}' : null;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final a = widget.alert;
    final b = widget.info['body'] is Map ? jsonMap(widget.info['body']) : null;
    final options = jsonList(widget.info['options']);
    return ListGroup(
      title: s.t('bm_body'),
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(b == null ? s.t('bm_bodyNone') : '${b['name']}${b['price_xof'] != null ? ' · ${_xof(b['price_xof'] as num)}' : ''}'),
            Text(widget.info['chosen'] == true ? s.t('bm_bodyChosen') : s.t('bm_bodyAuto'), style: Theme.of(context).textTheme.bodySmall),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _place,
              decoration: InputDecoration(labelText: s.t('bm_placeType')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(s.t('bm_unset'))),
                for (final p in kPlaceTypes) DropdownMenuItem<String?>(value: p, child: Text(s.t('bm_pt_$p'))),
              ],
              onChanged: (v) => setState(() => _place = v),
            ),
            DropdownButtonFormField<String?>(
              key: const Key('bm-body-choice'),
              isExpanded: true,
              initialValue: options.any((o) => o['id'] == _body) ? _body : null,
              decoration: InputDecoration(labelText: s.t('bm_bodyPayer')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(s.t('bm_bodyAutomatic'))),
                for (final o in options) DropdownMenuItem<String?>(value: '${o['id']}', child: Text('${o['name']}${o['city'] != null ? ' · ${o['city']}' : ''}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _body = v),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonal(
                key: const Key('bm-body-save'),
                onPressed: widget.busy ? null : () => widget.run('beeAlertBodySet', {'id': a['id'], 'body_id': _body, 'place_type': _place}),
                child: Text(s.t('save')),
              ),
              if (a['status'] == 'termine' && b != null)
                OutlinedButton(
                  key: const Key('bm-body-send'),
                  onPressed: widget.busy ? null : () => widget.run('beeAlertBodySend', {'id': a['id']}, done: s.t('bm_bodySent', {'n': '${b['name']}'})),
                  child: Text(a['body_sent_at'] != null ? s.t('bm_bodyResend') : s.t('bm_bodySend')),
                ),
              if (a['service_contested_at'] != null)
                TextButton(
                  key: const Key('bm-contest-clear'),
                  onPressed: widget.busy ? null : () => widget.run('beeAlertContestClear', {'id': a['id']}),
                  child: Text(s.t('bm_contestClear')),
                ),
            ]),
            if (a['body_sent_at'] != null) Text(s.t('bm_sentOn', {'d': dateTime(context, DateTime.tryParse('${a['body_sent_at']}'))})),
            if (a['service_done_at'] != null) Text(s.t('bm_serviceDone', {'n': '${a['service_done_name'] ?? ''}', 'd': dateTime(context, DateTime.tryParse('${a['service_done_at']}'))})),
            if (a['service_contested_at'] != null) Text(s.t('bm_contested', {'note': '${a['service_contest_note'] ?? ''}'})),
          ]),
        ),
      ],
    );
  }
}

class _CrewEditor extends StatefulWidget {
  const _CrewEditor({required this.data, required this.busy, required this.run});
  final Map<String, dynamic> data;
  final bool busy;
  final Future<Object?> Function(String, Map<String, dynamic>, {String? done}) run;
  @override
  State<_CrewEditor> createState() => _CrewEditorState();
}

class _CrewEditorState extends State<_CrewEditor> {
  late final Map<String, dynamic> _a = jsonMap(widget.data['alert']);
  late List<(String, String, TextEditingController)> _crew = () {
    final saved = jsonList(widget.data['crew']);
    if (saved.isNotEmpty) {
      return [for (final c in saved) ('${c['user_id']}', '${c['name'] ?? ''}', TextEditingController(text: '${c['share_pct']}'))];
    }
    return [('${_a['responder_id']}', '${widget.data['responder_name'] ?? ''}', TextEditingController(text: '100'))];
  }();

  @override
  void dispose() {
    for (final c in _crew) {
      c.$3.dispose();
    }
    super.dispose();
  }

  double get _total => _crew.fold<double>(0, (t, c) => t + (double.tryParse(c.$3.text.replaceAll(',', '.')) ?? 0));

  void _even() {
    final n = _crew.length;
    final base = (100 / n * 100).floor() / 100;
    for (var i = 0; i < n; i++) {
      _crew[i].$3.text = i == 0 ? (100 - base * (n - 1)).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '') : base.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final responders = jsonList(widget.data['responders']).where((r) => !_crew.any((c) => c.$1 == '${r['user_id']}')).toList();
    final total = (_total * 100).round() / 100;
    return ListGroup(
      title: s.t('bm_crew'),
      children: [
        for (var i = 0; i < _crew.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(children: [
              Expanded(child: Text('${_crew[i].$2} · ${_crew[i].$1 == '${_a['responder_id']}' ? s.t('bm_lead') : s.t('bm_helper')}')),
              SizedBox(
                width: 90,
                child: TextField(
                  key: Key('bm-crew-pct-$i'),
                  controller: _crew[i].$3,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(suffixText: '%'),
                ),
              ),
              if (_crew[i].$1 != '${_a['responder_id']}')
                IconButton(
                  tooltip: s.t('sp_remove'),
                  onPressed: () => setState(() => _crew.removeAt(i).$3.dispose()),
                  icon: const Icon(Icons.close),
                ),
            ]),
          ),
        if (responders.isNotEmpty && _crew.length < 6)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(spacing: 8, children: [
              for (final r in responders)
                ActionChip(
                  key: Key('bm-crew-add-${r['user_id']}'),
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text('${r['name'] ?? ''}'),
                  onPressed: () => setState(() {
                    _crew = [..._crew, ('${r['user_id']}', '${r['name'] ?? ''}', TextEditingController())];
                    _even();
                  }),
                ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: Text(s.t('bm_crewTotal', {'n': '$total'}), style: TextStyle(color: total == 100 ? null : Theme.of(context).colorScheme.error)),
            ),
            FilledButton.tonal(
              key: const Key('bm-crew-save'),
              onPressed: widget.busy || total != 100
                  ? null
                  : () => widget.run('beeAlertCrewSet', {
                      'id': _a['id'],
                      'crew': [
                        for (final c in _crew) {'user_id': c.$1, 'share_pct': double.parse(c.$3.text.replaceAll(',', '.'))},
                      ],
                    }),
              child: Text(s.t('save')),
            ),
          ]),
        ),
      ],
    );
  }
}

// ── Signalement saisi par l'équipe ──────────────────────────────────────────────────────────

class BeeStaffReportSheet extends StatefulWidget {
  const BeeStaffReportSheet({super.key});
  @override
  State<BeeStaffReportSheet> createState() => _BeeStaffReportSheetState();
}

class _BeeStaffReportSheetState extends State<BeeStaffReportSheet> {
  String _source = 'phone';
  String _kind = 'essaim';
  String _place = 'unknown';
  bool _danger = false;
  final _c = {for (final k in ['address', 'city', 'district', 'name', 'phone', 'description']) k: TextEditingController()};
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('bm_report'), style: Theme.of(context).textTheme.titleMedium),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _source,
            decoration: InputDecoration(labelText: s.t('bm_source')),
            items: [for (final v in ['phone', 'whatsapp', 'staff']) DropdownMenuItem(value: v, child: Text(s.t('bm_src_$v')))],
            onChanged: (v) => setState(() => _source = v ?? _source),
          ),
          DropdownButtonFormField<String>(
            key: const Key('bm-r-kind'),
            isExpanded: true,
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.t('bm_kind')),
            items: [for (final v in kBeeKinds) DropdownMenuItem(value: v, child: Text(s.t('bm_k_$v')))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _place,
            decoration: InputDecoration(labelText: s.t('bm_placeKind')),
            items: [for (final v in ['public', 'private', 'unknown']) DropdownMenuItem(value: v, child: Text(s.t('bm_pk_$v')))],
            onChanged: (v) => setState(() => _place = v ?? _place),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _danger, onChanged: (v) => setState(() => _danger = v), title: Text(s.t('bm_danger'))),
          for (final k in ['address', 'city', 'district', 'name', 'phone'])
            TextField(
              key: Key('bm-r-$k'),
              controller: _c[k],
              keyboardType: k == 'phone' ? TextInputType.phone : TextInputType.text,
              decoration: InputDecoration(labelText: s.t('bm_f_$k')),
            ),
          TextField(controller: _c['description'], minLines: 2, maxLines: 6, decoration: InputDecoration(labelText: s.t('bm_f_description'))),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('bm-r-save'),
            onPressed: () {
              if (_c['address']!.text.trim().isEmpty && _c['city']!.text.trim().isEmpty) return setState(() => _error = s.t('bm_placeRule'));
              if (_c['phone']!.text.trim().length < 8) return setState(() => _error = s.t('bm_phoneRule'));
              Navigator.pop(context, {
                'source': _source,
                'kind': _kind,
                'danger': _danger,
                'place_kind': _place,
                for (final k in ['address', 'city', 'district', 'name', 'description']) k: _c[k]!.text.trim(),
                'phone': _c['phone']!.text.trim(),
              });
            },
            child: Text(s.t('bm_reportSave')),
          ),
        ]),
      ),
    );
  }
}

// ── Réglages ────────────────────────────────────────────────────────────────────────────────

class BeeSettingsScreen extends StatefulWidget {
  const BeeSettingsScreen({super.key});
  @override
  State<BeeSettingsScreen> createState() => _BeeSettingsScreenState();
}

class _BeeSettingsScreenState extends State<BeeSettingsScreen> {
  Map<String, dynamic>? _st;
  List<Map<String, dynamic>> _services = const [];
  final _t = <String, TextEditingController>{};
  final _b = <String, bool>{};
  final _grid = <String, (TextEditingController, TextEditingController)>{};
  final _freeKm = TextEditingController();
  final _proofDays = TextEditingController();
  bool _busy = false;
  Object? _error;
  bool _started = false;

  static const _texts = [
    'team_phone', 'team_whatsapp', 'report_email', 'private_price_xof', 'public_price_xof', 'terms_text',
    'responder_radius_km', 'services_radius_km', 'responder_share_pct', 'forces_min_urgency', 'share_hours', 'forces_delay_min',
  ];
  static const _bools = ['enabled', 'ai_enabled', 'reporter_messages', 'services_auto', 'services_call', 'payout_auto', 'forces_auto', 'verify_phone'];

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
    for (final c in [..._t.values, _freeKm, _proofDays, for (final g in _grid.values) ...[g.$1, g.$2]]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('beeAlertSettings', {}));
      final st = jsonMap(d['settings']);
      if (!mounted) return;
      setState(() {
        _st = st;
        _services = jsonList(d['services']);
        for (final k in _texts) {
          (_t[k] ??= TextEditingController()).text = st[k] == null ? '' : '${st[k]}';
        }
        for (final k in _bools) {
          _b[k] = st[k] == true;
        }
        final grid = jsonMap(st['payout_grid']);
        _freeKm.text = grid['free_km'] == null ? '' : '${grid['free_km']}';
        _proofDays.text = st['proof_days'] == null ? '' : '${st['proof_days']}';
        final kinds = jsonMap(grid['kinds']);
        for (final k in kPayoutKinds) {
          final v = jsonMap(kinds[k]);
          final g = _grid[k] ??= (TextEditingController(), TextEditingController());
          g.$1.text = v['base'] == null ? '' : '${v['base']}';
          g.$2.text = v['per_km'] == null ? '' : '${v['per_km']}';
        }
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  num? _num(String k) => num.tryParse(_t[k]!.text.trim().replaceAll(',', '.'));

  Future<void> _save(String fn, Map<String, dynamic> v) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, v);
      if (mounted) _snack(context, s.t('bm_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tf(S s, String k, {TextInputType? kb, int lines = 1}) => TextField(
    key: Key('bm-s-$k'),
    controller: _t[k],
    keyboardType: kb,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 10,
    decoration: InputDecoration(labelText: s.t('bm_s_$k')),
  );

  Widget _sw(S s, String k) => SwitchListTile(
    key: Key('bm-s-$k'),
    contentPadding: EdgeInsets.zero,
    value: _b[k] ?? false,
    onChanged: (v) => setState(() => _b[k] = v),
    title: Text(s.t('bm_s_$k')),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    const num = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bm_settings'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : _st == null
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    SectionTitle(s.t('bm_general')),
                    _sw(s, 'enabled'),
                    _tf(s, 'team_phone', kb: TextInputType.phone),
                    _tf(s, 'team_whatsapp', kb: TextInputType.phone),
                    _tf(s, 'report_email', kb: TextInputType.emailAddress),
                    Row(children: [
                      Expanded(child: _tf(s, 'private_price_xof', kb: TextInputType.number)),
                      const SizedBox(width: 8),
                      Expanded(child: _tf(s, 'public_price_xof', kb: TextInputType.number)),
                    ]),
                    _tf(s, 'terms_text', lines: 4),
                    _tf(s, 'responder_radius_km', kb: num),
                    _tf(s, 'responder_share_pct', kb: num),
                    _sw(s, 'ai_enabled'),
                    _sw(s, 'reporter_messages'),
                    _sw(s, 'services_auto'),
                    _sw(s, 'services_call'),
                    _tf(s, 'services_radius_km', kb: num),
                    _sw(s, 'payout_auto'),
                    FilledButton(
                      key: const Key('bm-s-save'),
                      onPressed: _busy
                          ? null
                          : () => _save('beeAlertSettingsSave', {
                              for (final k in ['enabled', 'ai_enabled', 'reporter_messages', 'services_auto', 'services_call', 'payout_auto']) k: _b[k] ?? false,
                              for (final k in ['team_phone', 'team_whatsapp', 'report_email', 'terms_text']) k: _t[k]!.text.trim(),
                              'private_price_xof': _num('private_price_xof')?.round(),
                              'public_price_xof': _num('public_price_xof')?.round(),
                              'responder_share_pct': _num('responder_share_pct'),
                              if (_num('responder_radius_km') != null) 'responder_radius_km': _num('responder_radius_km'),
                              if (_num('services_radius_km') != null) 'services_radius_km': _num('services_radius_km'),
                            }),
                      child: Text(s.t('save')),
                    ),
                    SectionTitle(s.t('bm_forces')),
                    _sw(s, 'forces_auto'),
                    _tf(s, 'forces_min_urgency', kb: TextInputType.number),
                    _tf(s, 'share_hours', kb: TextInputType.number),
                    _tf(s, 'forces_delay_min', kb: TextInputType.number),
                    _sw(s, 'verify_phone'),
                    FilledButton(
                      key: const Key('bm-s-forces-save'),
                      onPressed: _busy
                          ? null
                          : () => _save('beeAlertForcesSettingsSave', {
                              'forces_auto': _b['forces_auto'] ?? false,
                              'verify_phone': _b['verify_phone'] ?? false,
                              if (_num('forces_min_urgency') != null) 'forces_min_urgency': _num('forces_min_urgency')!.round(),
                              if (_num('share_hours') != null) 'share_hours': _num('share_hours')!.round(),
                              if (_num('forces_delay_min') != null) 'forces_delay_min': _num('forces_delay_min')!.round(),
                            }),
                      child: Text(s.t('save')),
                    ),
                    SectionTitle(s.t('bm_grid')),
                    Text(s.t('bm_gridHint'), style: Theme.of(context).textTheme.bodySmall),
                    TextField(key: const Key('bm-grid-free'), controller: _freeKm, keyboardType: num, decoration: InputDecoration(labelText: s.t('bm_freeKm'))),
                    for (final k in kPayoutKinds)
                      Row(children: [
                        Expanded(flex: 2, child: Text(s.t(k == 'deplacement' ? 'bm_k_deplacement' : 'bm_k_$k'))),
                        Expanded(child: TextField(key: Key('bm-grid-base-$k'), controller: _grid[k]!.$1, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('bm_base')))),
                        const SizedBox(width: 8),
                        Expanded(child: TextField(controller: _grid[k]!.$2, keyboardType: num, decoration: InputDecoration(labelText: s.t('bm_perKm')))),
                      ]),
                    TextField(controller: _proofDays, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('bm_proofDays'))),
                    FilledButton(
                      key: const Key('bm-grid-save'),
                      onPressed: _busy
                          ? null
                          : () {
                              final free = double.tryParse(_freeKm.text.replaceAll(',', '.'));
                              final kinds = <String, dynamic>{
                                for (final k in kPayoutKinds)
                                  if (int.tryParse(_grid[k]!.$1.text.trim()) != null)
                                    k: {'base': int.parse(_grid[k]!.$1.text.trim()), 'per_km': double.tryParse(_grid[k]!.$2.text.replaceAll(',', '.')) ?? 0},
                              };
                              _save('beeAlertPayoutGridSave', {
                                'payout_grid': free == null && kinds.isEmpty ? null : {'free_km': free ?? 0, 'kinds': kinds},
                                if (int.tryParse(_proofDays.text.trim()) != null) 'proof_days': int.parse(_proofDays.text.trim()),
                              });
                            },
                      child: Text(s.t('save')),
                    ),
                    SectionTitle(s.t('bm_directory')),
                    for (final sv in _services)
                      ListTile(
                        key: Key('bm-dir-${sv['id']}'),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(sv['active'] == false ? Icons.toggle_off_outlined : Icons.account_balance_outlined),
                        title: Text('${sv['name'] ?? ''}'),
                        subtitle: Text('${s.t('bm_svc_${sv['kind'] ?? 'autre'}')} · ${sv['city'] ?? ''}'),
                        onTap: () => _editService(sv),
                      ),
                    OutlinedButton.icon(
                      key: const Key('bm-dir-add'),
                      onPressed: () => _editService(null),
                      icon: const Icon(Icons.add),
                      label: Text(s.t('bm_dirAdd')),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Future<void> _editService(Map<String, dynamic>? sv) async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ServiceSheet(service: sv),
    );
    if (v != null && mounted) await _save('beeAlertServiceSave', v);
  }
}

class _ServiceSheet extends StatefulWidget {
  const _ServiceSheet({this.service});
  final Map<String, dynamic>? service;
  @override
  State<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<_ServiceSheet> {
  Map<String, dynamic> get _v => widget.service ?? const {};
  late final _c = {
    for (final k in ['name', 'phone', 'whatsapp', 'email', 'city', 'lat', 'lng']) k: TextEditingController(text: _v[k] == null ? '' : '${_v[k]}'),
  };
  late String _kind = kServiceKinds.contains(_v['kind']) ? '${_v['kind']}' : 'pompiers';
  late bool _active = _v['active'] != false;
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('bm_directory'), style: Theme.of(context).textTheme.titleMedium),
          TextField(key: const Key('bm-sv-name'), controller: _c['name'], decoration: InputDecoration(labelText: s.t('bm_name'))),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.t('bm_kind')),
            items: [for (final k in kServiceKinds) DropdownMenuItem(value: k, child: Text(s.t('bm_svc_$k')))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          for (final k in ['phone', 'whatsapp', 'email', 'city'])
            TextField(key: Key('bm-sv-$k'), controller: _c[k], decoration: InputDecoration(labelText: s.t('bm_f_$k'))),
          Row(children: [
            Expanded(child: TextField(controller: _c['lat'], keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: s.t('ea_lat')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _c['lng'], keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: s.t('ea_lng')))),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('bm_active'))),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(
            key: const Key('bm-sv-save'),
            onPressed: () {
              if (_c['name']!.text.trim().length < 2 || _c['city']!.text.trim().isEmpty) return setState(() => _error = s.t('bm_svcRule'));
              Navigator.pop(context, {
                if (_v['id'] != null) 'id': _v['id'],
                'name': _c['name']!.text.trim(),
                'kind': _kind,
                for (final k in ['phone', 'whatsapp', 'email']) k: _c[k]!.text.trim(),
                'city': _c['city']!.text.trim(),
                'lat': double.tryParse(_c['lat']!.text.replaceAll(',', '.')),
                'lng': double.tryParse(_c['lng']!.text.replaceAll(',', '.')),
                'active': _active,
              });
            },
            child: Text(s.t('save')),
          ),
        ]),
      ),
    );
  }
}

// ── Organismes publics ──────────────────────────────────────────────────────────────────────

class BeeBodiesScreen extends StatefulWidget {
  const BeeBodiesScreen({super.key});
  @override
  State<BeeBodiesScreen> createState() => _BeeBodiesScreenState();
}

class _BeeBodiesScreenState extends State<BeeBodiesScreen> {
  Map<String, dynamic>? _d;
  final _bank = TextEditingController();
  bool _auto = false;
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
    _bank.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final d = jsonMap(await api.fn('beeAlertBodies'));
      final st = jsonMap(jsonMap(await api.fn('beeAlertSettings', {}))['settings']);
      if (!mounted) return;
      setState(() {
        _d = d;
        _bank.text = '${st['bank_details'] ?? ''}';
        _auto = st['body_auto'] == true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> v) async {
    try {
      await AppScope.of(context).api.fn(fn, v);
      if (mounted) _snack(context, S.of(context).t('bm_saved'));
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
      appBar: AppBar(title: Text(s.t('bm_bodies'))),
      floatingActionButton: d == null || d['ready'] == false
          ? null
          : FloatingActionButton.extended(
              key: const Key('bm-body-new'),
              onPressed: () async {
                final v = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => const _BodySheet());
                if (v != null && mounted) await _run('beeAlertBodySave', v);
              },
              icon: const Icon(Icons.add),
              label: Text(s.t('bm_bodyAdd')),
            ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : d['ready'] == false
          ? Center(child: Text(s.t('sp_notReady')))
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              children: [
                Text(s.t('bm_bodiesIntro')),
                AdaptiveListGroup(
                  title: s.t('bm_bodies'),
                  children: [
                    for (final b in jsonList(d['bodies']))
                      CompactTile(
                        key: Key('bm-bd-${b['id']}'),
                        icon: b['active'] == false ? Icons.toggle_off_outlined : Icons.account_balance,
                        title: '${b['name'] ?? ''}',
                        subtitle: [
                          s.t('bm_bk_${b['kind'] ?? 'commune'}'),
                          if (b['city'] != null) '${b['city']}',
                          if (b['convention_ends_on'] != null) s.t('bm_until', {'d': dateTime(context, DateTime.tryParse('${b['convention_ends_on']}'), time: false)}),
                          if (b['partner_id'] != null)
                            '${s.t('bm_partner')} : ${jsonList(d['partners']).firstWhere((p) => p['id'] == b['partner_id'], orElse: () => {})['name'] ?? '—'}',
                        ].join(' · '),
                        trailing: jsonList(d['partners']).isEmpty
                            ? null
                            : IconButton(
                                key: Key('bm-bd-link-${b['id']}'),
                                tooltip: s.t('bm_partner'),
                                icon: const Icon(Icons.link),
                                onPressed: () async {
                                  final picked = await showDialog<String>(
                                    context: context,
                                    builder: (c) => SimpleDialog(title: Text(s.t('bm_partner')), children: [
                                      SimpleDialogOption(onPressed: () => Navigator.pop(c, ''), child: Text(s.t('bm_partnerNone'))),
                                      for (final p in jsonList(d['partners']))
                                        SimpleDialogOption(key: Key('bm-bd-pick-${p['id']}'), onPressed: () => Navigator.pop(c, '${p['id']}'), child: Text('${p['name']}')),
                                    ]),
                                  );
                                  if (picked == null || !mounted) return;
                                  try {
                                    await AppScope.of(this.context).api.fn('orgBodyLink', {'body_id': b['id'], 'partner_id': picked.isEmpty ? null : picked});
                                    if (mounted) _snack(this.context, s.t('bm_partnerSaved'));
                                    await _load();
                                  } catch (e) {
                                    if (mounted) _snack(this.context, errorText(this.context, e));
                                  }
                                },
                              ),
                        onTap: () async {
                          final v = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => _BodySheet(body: b));
                          if (v != null && mounted) await _run('beeAlertBodySave', v);
                        },
                      ),
                  ],
                ),
                ListGroup(
                  title: s.t('bm_statements'),
                  children: [
                    if (jsonList(d['statements']).isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(s.t('bm_noStatements'))),
                    for (final st in jsonList(d['statements']))
                      CompactTile(
                        key: Key('bm-stmt-${st['id']}'),
                        icon: st['paid_at'] != null ? Icons.check_circle_outline : Icons.receipt_long,
                        title: '${jsonList(d['bodies']).firstWhere((b) => b['id'] == st['body_id'], orElse: () => {})['name'] ?? ''} · ${st['month'] ?? ''}',
                        subtitle: st['paid_at'] != null
                            ? s.t('bm_stmtPaid', {'ref': '${st['payment_reference'] ?? ''}'})
                            : st['sent_at'] != null
                            ? s.t('bm_sentOn', {'d': dateTime(context, DateTime.tryParse('${st['sent_at']}'))})
                            : s.t('bm_stmtNotSent'),
                        trailing: st['paid_at'] != null
                            ? null
                            : Row(mainAxisSize: MainAxisSize.min, children: [
                                IconButton(
                                  tooltip: s.t('bm_stmtSend'),
                                  onPressed: () => _run('beeAlertStatementSend', {'statement_id': st['id']}),
                                  icon: const Icon(Icons.send_outlined),
                                ),
                                IconButton(
                                  key: Key('bm-stmt-paid-${st['id']}'),
                                  tooltip: s.t('bm_stmtMarkPaid'),
                                  onPressed: () async {
                                    final ref = await promptText(context, title: s.t('bm_stmtMarkPaid'), label: s.t('bm_reference'), keyPrefix: 'bm-stmt');
                                    if (ref == null || ref.length < 2 || !mounted) return;
                                    await _run('beeAlertStatementPaid', {'statement_id': st['id'], 'reference': ref});
                                  },
                                  icon: const Icon(Icons.price_check),
                                ),
                              ]),
                      ),
                  ],
                ),
                SectionTitle(s.t('bm_bodySettings')),
                TextField(key: const Key('bm-bank'), controller: _bank, minLines: 2, maxLines: 6, maxLength: 1000, decoration: InputDecoration(labelText: s.t('bm_bank'))),
                SwitchListTile(contentPadding: EdgeInsets.zero, value: _auto, onChanged: (v) => setState(() => _auto = v), title: Text(s.t('bm_bodyAutoSend'))),
                FilledButton(
                  key: const Key('bm-body-settings-save'),
                  onPressed: () => _run('beeAlertBodySettingsSave', {'bank_details': _bank.text.trim(), 'body_auto': _auto}),
                  child: Text(s.t('save')),
                ),
              ],
            ),
    );
  }
}

class _BodySheet extends StatefulWidget {
  const _BodySheet({this.body});
  final Map<String, dynamic>? body;
  @override
  State<_BodySheet> createState() => _BodySheetState();
}

class _BodySheetState extends State<_BodySheet> {
  Map<String, dynamic> get _v => widget.body ?? const {};
  late final _c = {
    for (final k in ['name', 'city', 'referent_name', 'referent_phone', 'referent_email', 'convention_ref', 'convention_signed_on', 'convention_ends_on', 'price_xof', 'pay_days'])
      k: TextEditingController(text: _v[k] == null ? '' : '${_v[k]}'),
  };
  late String _kind = ['commune', 'etablissement', 'national'].contains(_v['kind']) ? '${_v['kind']}' : 'commune';
  late final Set<String> _types = {for (final t in (_v['place_types'] as List? ?? const [])) '$t'};
  late bool _active = _v['active'] != false;
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _date(String k) async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: DateTime(now.year - 5), lastDate: DateTime(now.year + 10), initialDate: DateTime.tryParse(_c[k]!.text) ?? now);
    if (d != null) {
      setState(() => _c[k]!.text = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('bm_bodyAdd'), style: Theme.of(context).textTheme.titleMedium),
          TextField(key: const Key('bm-bd-name'), controller: _c['name'], decoration: InputDecoration(labelText: s.t('bm_name'))),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.t('bm_kind')),
            items: [for (final k in ['commune', 'etablissement', 'national']) DropdownMenuItem(value: k, child: Text(s.t('bm_bk_$k')))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          TextField(key: const Key('bm-bd-city'), controller: _c['city'], decoration: InputDecoration(labelText: s.t('bm_f_city'))),
          const SizedBox(height: 8),
          Text(s.t('bm_placeTypes')),
          Wrap(spacing: 6, children: [
            for (final t in kPlaceTypes)
              FilterChip(
                selected: _types.contains(t),
                label: Text(s.t('bm_pt_$t')),
                onSelected: (v) => setState(() => v ? _types.add(t) : _types.remove(t)),
              ),
          ]),
          for (final k in ['referent_name', 'referent_phone', 'referent_email', 'convention_ref'])
            TextField(controller: _c[k], decoration: InputDecoration(labelText: s.t('bm_b_$k'))),
          for (final k in ['convention_signed_on', 'convention_ends_on'])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.t('bm_b_$k')),
              subtitle: Text(_c[k]!.text.isEmpty ? '—' : _c[k]!.text),
              trailing: TextButton(onPressed: () => _date(k), child: Text(s.t('ea_s_pickDate'))),
            ),
          Row(children: [
            Expanded(child: TextField(controller: _c['price_xof'], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('bm_b_price_xof')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _c['pay_days'], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('bm_b_pay_days')))),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('bm_active'))),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(
            key: const Key('bm-bd-save'),
            onPressed: () {
              if (_c['name']!.text.trim().length < 2) return setState(() => _error = s.t('bm_nameRule'));
              if (_kind == 'commune' && _c['city']!.text.trim().isEmpty) return setState(() => _error = s.t('bm_cityRule'));
              Navigator.pop(context, {
                if (_v['id'] != null) 'id': _v['id'],
                'name': _c['name']!.text.trim(),
                'kind': _kind,
                if (_nz(_c['city']!.text) != null) 'city': _c['city']!.text.trim(),
                'place_types': _types.toList(),
                for (final k in ['referent_name', 'referent_phone', 'referent_email', 'convention_ref', 'convention_signed_on', 'convention_ends_on'])
                  k: _c[k]!.text.trim(),
                'price_xof': int.tryParse(_c['price_xof']!.text.trim()),
                if (int.tryParse(_c['pay_days']!.text.trim()) != null) 'pay_days': int.parse(_c['pay_days']!.text.trim()),
                'active': _active,
              });
            },
            child: Text(s.t('save')),
          ),
        ]),
      ),
    );
  }
}
