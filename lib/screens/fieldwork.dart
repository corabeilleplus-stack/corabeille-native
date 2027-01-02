// Travaux de terrain dans l'application (parité du 28/12/2026) : mêmes fonctions et mêmes règles que le
// site (src/components/modules/terrain/*, src/functions/fieldwork.functions.ts).
//  • Propriétaire (/travaux) : commander un travail (prix fixe payé d'avance, ou tâche confiée à SON
//    apiculteur sans argent), suivre, voir les preuves, valider ou contester ; inviter son apiculteur.
//  • Apiculteur de terrain (/mes-missions) : dossier (pièce d'identité privée), disponibilité, missions
//    proposées près de lui, au rucher : photos avant, position, puis photos après, rapport et visite au
//    carnet ; employeurs ; gains.
// Le serveur répond par des codes (fieldwork.errors.*) : traduits ici (fw_err_*).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../core/tracking.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import '../theme.dart';
<<<<<<< HEAD
import '../ui/cosign_box.dart';
=======
>>>>>>> origin/main

const kSkills = ['visite', 'traitement', 'recolte', 'nourrissement', 'transfert', 'capture', 'installation', 'autre'];
const _images = {'image/jpeg', 'image/png', 'image/webp'};

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

String fieldworkErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('fw_err_${e.message}')) return s.t('fw_err_${e.message}');
  if (e is ApiError && e.message != null && RegExp(r'^[a-z_]+$').hasMatch(e.message!)) return s.t('fw_err_failed');
  if (e is _Local) return s.t('fw_err_${e.code}');
  return errorText(context, e);
}

class _Local implements Exception {
  const _Local(this.code);
  final String code;
}

String _day(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '${v ?? ''}';
  final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

Future<bool> _confirm(BuildContext context, String text) async {
  final s = S.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('fw_back'))),
            FilledButton(key: const Key('fw-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('fw_yes'))),
          ],
        ),
      ) ==
      true;
}

/// Position du moment (preuve de présence au rucher) ; refus clair si le téléphone ne la donne pas.
Future<Map<String, double>> _position() async {
  final p = await CourierTracker.currentPosition();
  if (p == null) throw const _Local('gps_denied');
  return {'lat': double.parse(p.latitude.toStringAsFixed(6)), 'lng': double.parse(p.longitude.toStringAsFixed(6))};
}

/// Photo ou pièce envoyée dans le stockage privé des preuves ; renvoie son adresse.
Future<String?> _upload(BuildContext context, String purpose, {String? missionId}) async {
  final api = AppScope.of(context).api;
  final types = purpose == 'dossier' ? {..._images, 'application/pdf'} : _images;
  final m = await pickMedia(context, allowed: types, maxBytes: 8 * 1024 * 1024);
  if (m == null) return null;
  final slot = jsonMap(await api.fn('fieldworkUpload', {
    'purpose': purpose,
    'content_type': m.type,
    'mission_id': ?missionId,
  }));
  await uploadToSlot(api, {'bucket': 'fieldwork-proofs', 'path': slot['path'], 'token': slot['token']}, m);
  return '${slot['uri']}';
}

/// Ligne commune d'un travail : travail, rucher, dates, état.
class _MissionHead extends StatelessWidget {
  const _MissionHead({required this.m});
  final Map<String, dynamic> m;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${m['rate_label'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
        if (m['internal'] == true) Padding(padding: const EdgeInsets.only(right: 4), child: Chip(label: Text(s.t('fw_internal')))),
        Chip(label: Text(s.t('fw_st_${m['status']}'))),
      ]),
      Text('${m['apiary_name'] ?? ''} · ${m['apiary_commune'] ?? ''}'),
      Text([
        s.t('fw_orderedOn', {'d': _day(m['created_at'])}),
        if (m['wanted_by'] != null) s.t('fw_wantedBy', {'d': _day(m['wanted_by'])}),
      ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
      if (m['notes'] != null && '${m['notes']}'.isNotEmpty) Text('${m['notes']}'),
      if (m['dispute_reason'] != null) Text(s.t('fw_disputeReason', {'r': '${m['dispute_reason']}'})),
      if (m['resolution_note'] != null) Text(s.t('fw_resolution', {'r': '${m['resolution_note']}'})),
    ]);
  }
}

/// Preuves (photos avant / après), chargées à la demande.
class _Proofs extends StatefulWidget {
  const _Proofs({required this.m});
  final Map<String, dynamic> m;
  @override
  State<_Proofs> createState() => _ProofsState();
}

class _ProofsState extends State<_Proofs> {
  Map<String, dynamic>? _urls;
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final count = asInt(widget.m['proofs_before']) + asInt(widget.m['proofs_after']);
    if (count == 0) return const SizedBox.shrink();
    Widget row(String k) {
      final list = jsonList(_urls?[k]);
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.t(k == 'before' ? 'fw_before' : 'fw_after')),
        SizedBox(
          height: 100,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (i, p) in list.indexed)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Semantics(label: s.t('fw_photoAlt', {'n': '${i + 1}'}), child: NetImage('${p['url'] ?? p}', height: 100, width: 130)),
              ),
          ]),
        ),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextButton(
        key: Key('fw-proofs-${widget.m['id']}'),
        onPressed: () async {
          setState(() => _open = !_open);
          if (_open && _urls == null) {
            try {
              final r = jsonMap(await AppScope.of(context).api.fn('fieldworkProofUrls', {'mission_id': widget.m['id']}));
              if (mounted) setState(() => _urls = r);
            } catch (e) {
              if (mounted) _snack(this.context, fieldworkErrorText(this.context, e));
            }
          }
        },
        child: Text(s.t(_open ? 'fw_hideProofs' : 'fw_showProofs')),
      ),
      if (_open && _urls != null) ...[row('before'), row('after')],
    ]);
  }
}

// ── Propriétaire ───────────────────────────────────────────────────────────────────────────────────────
class OwnerWorksScreen extends StatefulWidget {
  const OwnerWorksScreen({super.key});
  @override
  State<OwnerWorksScreen> createState() => _OwnerWorksScreenState();
}

class _OwnerWorksScreenState extends State<OwnerWorksScreen> {
  Map<String, dynamic>? _catalog, _mine;
  List<Map<String, dynamic>> _apiaries = const [];
  Object? _error;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final r = await Future.wait([
        api.fn('fieldworkCatalog', {}),
        api.fn('fieldworkOwner', {}),
        api.fn('apiariesList', {}).catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      setState(() {
        _catalog = jsonMap(r[0]);
        _mine = jsonMap(r[1]);
        _apiaries = jsonList(jsonMap(r[2])['apiaries']).where((a) => a['mine'] == true).toList();
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    try {
      final r = await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return;
      _snack(context, s.t(fn == 'fieldworkCancel' && jsonMap(r)['refund'] != null && jsonMap(r)['refund'] != false ? 'fw_cancelledRefund' : done));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    }
  }

  Future<void> _pay(Map<String, dynamic> m) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    try {
      final p = jsonMap(await api.fn('fieldworkPayPrepare', {'mission_id': m['id']}));
      if (!mounted) return;
      final ok = await payWithMobileMoney(
        context,
        amount: asInt(p['amount']),
        partnerId: '${p['partnerId']}',
        description: s.t('fw_payFor', {'w': '${m['rate_label'] ?? ''}'}),
        confirm: (deposit) async {
          await api.fn('fieldworkPayConfirm', {'mission_id': m['id'], 'transaction_id': deposit});
        },
      );
      if (ok == true && mounted) {
        _snack(context, s.t('fw_paid'));
        await _load();
      }
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    }
  }

  Future<void> _review(Map<String, dynamic> m, bool accept) async {
    final reason = await showDialog<String>(context: context, builder: (_) => _ReasonDialog(required: !accept, accept: accept));
    if (reason == null || !mounted) return;
    await _act('fieldworkValidate', {'mission_id': m['id'], 'accept': accept, if (reason.isNotEmpty) 'reason': reason},
        accept ? 'fw_validated' : 'fw_disputed');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final catalog = _catalog, mine = _mine;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(fieldworkErrorText(context, _error!))));
    } else if (catalog == null || mine == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final missions = jsonList(mine['missions']);
      final crew = jsonList(mine['crew']);
      final active = crew.where((c) => c['status'] == 'active').toList();
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('fw_ownerIntro')),
          const SizedBox(height: 8),
          if (catalog['open'] != true)
            Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('fw_notOpen'))))
          else if (_apiaries.isEmpty)
            Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('fw_noApiary'))))
          else
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const Key('fw-order'),
                icon: const Icon(Icons.add),
                onPressed: () async {
                  final r = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
                    builder: (_) => OrderFormScreen(apiaries: _apiaries, catalog: catalog, crew: active),
                  ));
                  if (r == null || !mounted) return;
                  await _load();
                  if (r['status'] == 'awaiting_payment' && mounted) {
                    final m = jsonList(_mine?['missions']).where((x) => x['id'] == r['id']).firstOrNull;
                    if (m != null) await _pay(m);
                  }
                },
                label: Text(s.t('fw_order')),
              ),
            ),
          SectionTitle(s.t('fw_listTitle')),
          if (missions.isEmpty) EmptyState(s.t('fw_ownerEmpty')),
          for (final m in missions)
            Card(
              key: Key('fw-m-${m['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _MissionHead(m: m),
                  if (m['internal'] != true) Text('${s.t('fw_price')} : ${fcfa(context, asIntOrNull(m['price_xof']))}'),
                  if (m['worker_name'] != null) Text('${s.t('fw_worker')} : ${m['worker_name']}'),
                  if (m['refund'] != null)
                    Text('${s.t('fw_refund')} : ${fcfa(context, asIntOrNull(jsonMap(m['refund'])['amount_xof']))} · ${s.t('fw_ps_${jsonMap(m['refund'])['status']}')}'),
                  _Proofs(m: m),
                  if (m['status'] == 'submitted') ...[
                    Text(s.t('fw_reviewIntro', {'d': m['review_due_at'] == null ? '—' : _day(m['review_due_at'])})),
                    Wrap(spacing: 8, children: [
                      FilledButton(key: Key('fw-validate-${m['id']}'), onPressed: () => _review(m, true), child: Text(s.t('fw_validate'))),
                      OutlinedButton(key: Key('fw-dispute-${m['id']}'), onPressed: () => _review(m, false), child: Text(s.t('fw_dispute'))),
                    ]),
                  ],
                  Wrap(spacing: 8, children: [
                    if (m['status'] == 'awaiting_payment')
                      FilledButton(
                        key: Key('fw-pay-${m['id']}'),
                        onPressed: () => _pay(m),
                        child: Text(s.t('fw_pay', {'a': fcfa(context, asIntOrNull(m['price_xof']))})),
                      ),
                    if (['awaiting_payment', 'open'].contains(m['status']) || (m['internal'] == true && m['status'] == 'assigned'))
                      TextButton(
                        key: Key('fw-cancel-${m['id']}'),
                        onPressed: () async {
                          if (await _confirm(context, s.t('fw_cancelConfirm'))) {
                            await _act('fieldworkCancel', {'mission_id': m['id']}, 'fw_cancelled');
                          }
                        },
                        child: Text(s.t('fw_cancelOrder')),
                      ),
                  ]),
                ]),
              ),
            ),
          SectionTitle(s.t('fw_crewTitle')),
          Text(s.t('fw_crewIntro'), style: Theme.of(context).textTheme.bodySmall),
          Row(children: [
            Expanded(
              child: TextField(
                key: const Key('fw-crew-code'),
                controller: _code,
                maxLength: 10,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: s.t('fw_crewCode'), hintText: 'AT…'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('fw-crew-invite'),
              onPressed: _code.text.trim().length < 3
                  ? null
                  : () async {
                      final code = _code.text.trim().toUpperCase();
                      _code.clear();
                      await _act('fieldworkCrewInvite', {'code': code}, 'fw_crewInvited');
                    },
              child: Text(s.t('fw_crewInvite')),
            ),
          ]),
          for (final c in crew)
            CompactTile(
              icon: Icons.person_outline,
              title: '${c['worker_name'] ?? '—'}',
              subtitle: s.t('fw_crew_${c['status']}'),
              trailing: TextButton(
                key: Key('fw-crew-end-${c['id']}'),
                onPressed: () async {
                  if (await _confirm(context, s.t('fw_crewEndConfirm'))) await _act('fieldworkCrewEnd', {'crew_id': c['id']}, 'fw_done');
                },
                child: Text(s.t('fw_crewEnd')),
              ),
            ),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('fw_ownerTitle'))), body: body);
  }
}

/// Remarque d'une validation (obligatoire pour contester).
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.required, required this.accept});
  final bool required;
  final bool accept;
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = !widget.required || _c.text.trim().length >= 3;
    return AlertDialog(
      title: Text(s.t(widget.accept ? 'fw_validate' : 'fw_dispute')),
      content: TextField(
        key: const Key('fw-reason'),
        controller: _c,
        maxLines: 3,
        maxLength: 2000,
        decoration: InputDecoration(labelText: s.t('fw_reason')),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('fw_back'))),
        FilledButton(key: const Key('fw-reason-send'), onPressed: ok ? () => Navigator.pop(context, _c.text.trim()) : null, child: Text(s.t('fw_send'))),
      ],
    );
  }
}

class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key, required this.apiaries, required this.catalog, this.crew = const [], this.corabeille = false, this.initialRate});
  final bool corabeille;
  final String? initialRate;
  final List<Map<String, dynamic>> apiaries;
  final Map<String, dynamic> catalog;
  final List<Map<String, dynamic>> crew;
  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  late String _apiary = '${widget.apiaries.first['id']}';
  late final List<Map<String, dynamic>> _rates = jsonList(widget.catalog['rates']);
  late String? _rate = _rates.any((r) => '${r['id']}' == widget.initialRate)
      ? widget.initialRate
      : _rates.isEmpty
      ? null
      : '${_rates.first['id']}';
  String _who = 'market';
  String _wanted = '';
  final _notes = TextEditingController();
  bool _accept = false;
  bool _busy = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = S.of(context);
    setState(() => _busy = true);
    final terms = jsonMap(widget.catalog['terms']);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('fieldworkOrder', {
        'apiary_id': _apiary,
        'rate_id': _rate,
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        if (_wanted.isNotEmpty) 'wanted_by': _wanted,
        if (!widget.corabeille) ...{'terms_version': terms['version'], 'accept_terms': true},
        if (_who != 'market') 'crew_worker_id': _who,
      }));
      if (!mounted) return;
      _snack(context, s.t(r['status'] == 'awaiting_payment' ? 'fw_toPay' : 'fw_sent'));
      Navigator.pop(context, r);
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final place = widget.apiaries.where((a) => '${a['id']}' == _apiary).firstOrNull;
    final chosen = _rates.where((r) => '${r['id']}' == _rate).firstOrNull;
    final terms = jsonMap(widget.catalog['terms']);
    final internal = _who != 'market';
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.corabeille ? 'fw_orderTitleCorabeille' : 'fw_orderTitle'))),
      body: _rates.isEmpty
          ? Center(child: EmptyState(s.t('fw_noRates')))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
              DropdownButtonFormField<String>(
                key: const Key('fw-o-apiary'),
                initialValue: _apiary,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('fw_apiary')),
                items: [for (final a in widget.apiaries) DropdownMenuItem(value: '${a['id']}', child: Text('${a['name']} · ${a['commune']}'))],
                onChanged: (v) => setState(() => _apiary = v ?? _apiary),
              ),
              if (place != null && (place['lat'] == null || place['lng'] == null))
                Text(s.t('fw_needsPosition'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: const Key('fw-o-rate'),
                initialValue: _rate,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('fw_work')),
                items: [
                  for (final r in _rates)
                    DropdownMenuItem(value: '${r['id']}', child: Text('${r['label']} · ${fcfa(context, asIntOrNull(r['price_xof']))}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _rate = v),
              ),
              if (chosen?['description'] != null) Text('${chosen!['description']}', style: Theme.of(context).textTheme.bodySmall),
              if (!widget.corabeille && widget.crew.isNotEmpty) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: const Key('fw-o-who'),
                  initialValue: _who,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: s.t('fw_who')),
                  items: [
                    DropdownMenuItem(value: 'market', child: Text(s.t('fw_market'), overflow: TextOverflow.ellipsis)),
                    for (final c in widget.crew)
                      DropdownMenuItem(value: '${c['worker_id']}', child: Text(s.t('fw_myBeekeeper', {'n': '${c['worker_name'] ?? '—'}'}))),
                  ],
                  onChanged: (v) => setState(() => _who = v ?? 'market'),
                ),
                if (internal) Text(s.t('fw_internalNote'), style: Theme.of(context).textTheme.bodySmall),
              ],
              ListTile(
                key: const Key('fw-o-wanted'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(s.t('fw_wantedByLabel')),
                subtitle: Text(_wanted.isEmpty ? '—' : _day(_wanted)),
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(context: context, initialDate: now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
                  if (d != null) setState(() => _wanted = d.toIso8601String().substring(0, 10));
                },
              ),
              TextField(
                key: const Key('fw-o-notes'),
                controller: _notes,
                maxLines: 3,
                maxLength: 2000,
                decoration: InputDecoration(labelText: s.t('fw_notes'), border: const OutlineInputBorder()),
              ),
              if (chosen != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(widget.corabeille
                      ? s.t('fw_corabeilleNote')
                      : internal
                      ? s.t('fw_internalPrice')
                      : s.t('fw_priceNote', {'p': fcfa(context, asIntOrNull(chosen['price_xof'])), 'd': '${widget.catalog['review_days'] ?? 3}'})),
                ),
              if (!widget.corabeille && terms['text'] != null) ...[
                SectionTitle(s.t('fw_terms', {'v': '${terms['version'] ?? ''}'})),
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(Radii.s)),
                  child: SingleChildScrollView(child: Text('${terms['text']}')),
                ),
              ],
              if (!widget.corabeille)
              CheckboxListTile(
                key: const Key('fw-o-accept'),
                value: _accept,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(s.t('fw_accept')),
                onChanged: (v) => setState(() => _accept = v ?? false),
              ),
              FilledButton(
                key: const Key('fw-o-submit'),
                onPressed: _busy || (!_accept && !widget.corabeille) || _rate == null ? null : _submit,
                child: Text(s.t('fw_submit')),
              ),
            ]),
    );
  }
}

// ── Apiculteur de terrain ──────────────────────────────────────────────────────────────────────────────
class WorkerSpaceScreen extends StatefulWidget {
  const WorkerSpaceScreen({super.key});
  @override
  State<WorkerSpaceScreen> createState() => _WorkerSpaceScreenState();
}

class _WorkerSpaceScreenState extends State<WorkerSpaceScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('fieldworkWorker', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return;
      _snack(context, s.t(done));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _presence(bool online) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      Map<String, double>? pos;
      if (online) {
        try {
          pos = await _position();
        } catch (_) {
          if (mounted) _snack(context, s.t('fw_baseUsed'));
        }
      }
      if (!mounted) return;
      await AppScope.of(context).api.fn('fieldworkPresence', {'online': online, ...?pos});
      await _load();
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(fieldworkErrorText(context, _error!))));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final w = d['worker'] == null ? null : jsonMap(d['worker']);
      final status = '${w?['status'] ?? ''}';
      final List<Widget> children;
      if (w == null || status == 'rejected') {
        children = [
          if (status == 'rejected') Card(child: ListTile(title: Text(s.t('fw_rejected', {'n': '${w?['review_note'] ?? '—'}'})))),
          if (d['can_apply'] != true)
            Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('fw_beekeeperOnly'))))
          else if (d['phone_verified'] != true)
            Card(child: ListTile(leading: const Icon(Icons.phone_outlined), title: Text(s.t('fw_phoneFirst'))))
          else
            _ApplyForm(onDone: _load),
        ];
      } else {
        final online = w['is_online'] == true;
        final offers = jsonList(d['offers']);
        final missions = jsonList(d['missions']);
        final payouts = jsonList(d['payouts']);
        final crew = jsonList(d['crew']);
        final sent = payouts.where((p) => p['status'] == 'sent').fold<int>(0, (a, p) => a + asInt(p['amount_xof']));
        final waiting = payouts.where((p) => p['status'] != 'sent').fold<int>(0, (a, p) => a + asInt(p['amount_xof']));
        children = [
          Card(
            child: ListTile(
              title: Text('${s.t('fw_code')} ${w['code'] ?? ''}'),
              subtitle: Text('${s.t('fw_ws_$status')} · ${s.t('fw_codeNote')}'),
            ),
          ),
          if (status == 'pending') Card(child: ListTile(leading: const Icon(Icons.hourglass_top), title: Text(s.t('fw_pending')))),
          if (status == 'suspended') Card(child: ListTile(leading: const Icon(Icons.block), title: Text(s.t('fw_suspended', {'n': '${w['review_note'] ?? '—'}'})))),
          if (status == 'active') ...[
            SwitchListTile(
              key: const Key('fw-online'),
              value: online,
              onChanged: _busy ? null : _presence,
              title: Text(s.t(online ? 'fw_online' : 'fw_offline')),
              subtitle: Text(s.t('fw_availabilityNote')),
            ),
            SectionTitle(s.t('fw_offersTitle')),
            if (!online)
              Text(s.t('fw_offersOffline'))
            else if (offers.isEmpty)
              EmptyState(s.t('fw_noOffers'))
            else
              for (final o in offers)
                Card(
                  child: ListTile(
                    title: Text('${o['rate_label'] ?? ''}'),
                    subtitle: Text([
                      '${o['commune'] ?? ''}',
                      if (o['wanted_by'] != null) s.t('fw_wantedBy', {'d': _day(o['wanted_by'])}),
                      if (o['distance_km'] != null) s.t('fw_distance', {'km': '${o['distance_km']}'}),
                      '${s.t('fw_share')} : ${fcfa(context, asIntOrNull(o['worker_share_xof']))}',
                      if (o['notes'] != null && '${o['notes']}'.isNotEmpty) '${o['notes']}',
                    ].join(' · ')),
                    trailing: FilledButton(
                      key: Key('fw-accept-${o['id']}'),
                      onPressed: _busy ? null : () => _act('fieldworkAccept', {'mission_id': o['id']}, 'fw_accepted'),
                      child: Text(s.t('fw_acceptMission')),
                    ),
                  ),
                ),
          ],
          SectionTitle(s.t('fw_missionsTitle')),
          if (missions.isEmpty) EmptyState(s.t('fw_noMissions')),
          for (final m in missions) _WorkerMission(m: m, onChanged: _load),
          if (crew.isNotEmpty) ...[
            SectionTitle(s.t('fw_employers')),
            for (final c in crew)
              CompactTile(
                icon: Icons.business_center_outlined,
                title: '${c['owner_name'] ?? '—'}',
                subtitle: s.t('fw_crew_${c['status']}'),
                trailing: c['status'] == 'invited'
                    ? Wrap(spacing: 4, children: [
                        TextButton(key: Key('fw-crew-yes-${c['id']}'), onPressed: () => _act('fieldworkCrewRespond', {'crew_id': c['id'], 'accept': true}, 'fw_done'), child: Text(s.t('fw_crewAccept'))),
                        TextButton(onPressed: () => _act('fieldworkCrewRespond', {'crew_id': c['id'], 'accept': false}, 'fw_done'), child: Text(s.t('fw_crewDecline'))),
                      ])
                    : TextButton(
                        onPressed: () async {
                          if (await _confirm(context, s.t('fw_crewEndConfirm'))) await _act('fieldworkCrewEnd', {'crew_id': c['id']}, 'fw_done');
                        },
                        child: Text(s.t('fw_crewEnd')),
                      ),
              ),
          ],
          SectionTitle(s.t('fw_earningsTitle')),
          KpiGrid(items: [
            Kpi(id: 'fw-earned', label: s.t('fw_earned'), value: fcfa(context, sent), icon: Icons.payments_outlined),
            Kpi(id: 'fw-waiting', label: s.t('fw_waiting'), value: fcfa(context, waiting), icon: Icons.hourglass_bottom),
          ]),
          Text(s.t('fw_payoutNote'), style: Theme.of(context).textTheme.bodySmall),
        ];
      }
      body = RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: children));
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('fw_workerTitle'))), body: body);
  }
}

class _WorkerMission extends StatefulWidget {
  const _WorkerMission({required this.m, required this.onChanged});
  final Map<String, dynamic> m;
  final Future<void> Function() onChanged;
  @override
  State<_WorkerMission> createState() => _WorkerMissionState();
}

class _WorkerMissionState extends State<_WorkerMission> {
  final _photos = <String>[];
  final _report = TextEditingController();
  final _honey = TextEditingController();
  String? _strength;
  bool? _queen;
  bool _busy = false;

  @override
  void dispose() {
    _report.dispose();
    _honey.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    setState(() => _busy = true);
    try {
      final uri = await _upload(context, 'mission', missionId: '${widget.m['id']}');
      if (uri != null && mounted) setState(() => _photos.add(uri));
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _step(String fn, Map<String, dynamic> extra, String done) async {
    final s = S.of(context);
    if (_photos.isEmpty) return _snack(context, s.t('fw_err_photos_required'));
    setState(() => _busy = true);
    try {
      final p = await _position();
      if (!mounted) return;
      await AppScope.of(context).api.fn(fn, {'mission_id': widget.m['id'], ...p, 'photos': _photos, ...extra});
      if (!mounted) return;
      _snack(context, s.t(done));
      _photos.clear();
      await widget.onChanged();
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final m = widget.m;
    final status = '${m['status']}';
    final lat = m['apiary_lat'], lng = m['apiary_lng'];
    Widget photoRow(String label) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label),
          Wrap(spacing: 6, children: [
            for (final p in _photos) InputChip(label: Text(p.split('/').last), onDeleted: () => setState(() => _photos.remove(p))),
            ActionChip(
              key: Key('fw-photo-${m['id']}'),
              avatar: const Icon(Icons.add_a_photo_outlined),
              label: Text(s.t('fw_addPhoto')),
              onPressed: _busy ? null : _addPhoto,
            ),
          ]),
          Text(s.t('fw_photosCount', {'n': '${_photos.length}'}), style: Theme.of(context).textTheme.bodySmall),
        ]);
    return Card(
      key: Key('fw-wm-${m['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _MissionHead(m: m),
          if (m['internal'] != true && m['worker_share_xof'] != null) Text('${s.t('fw_share')} : ${fcfa(context, asIntOrNull(m['worker_share_xof']))}'),
          if (lat != null && lng != null && ['assigned', 'in_progress'].contains(status))
            TextButton.icon(
              icon: const Icon(Icons.map_outlined),
              onPressed: () => launchUrl(Uri.parse('https://www.openstreetmap.org/?mlat=$lat&mlon=$lng#map=17/$lat/$lng'), mode: LaunchMode.externalApplication),
              label: Text(s.t('fw_openMap')),
            ),
          _Proofs(m: m),
          if (status == 'assigned') ...[
            Text(s.t('fw_startIntro')),
            photoRow(s.t('fw_photosBefore')),
            Wrap(spacing: 8, children: [
              FilledButton(key: Key('fw-start-${m['id']}'), onPressed: _busy ? null : () => _step('fieldworkStart', const {}, 'fw_started'), child: Text(s.t('fw_start'))),
              if (m['internal'] != true)
                TextButton(
                  onPressed: () async {
                    if (await _confirm(context, s.t('fw_releaseConfirm')) && context.mounted) {
                      try {
                        await AppScope.of(context).api.fn('fieldworkRelease', {'mission_id': m['id']});
                        await widget.onChanged();
                      } catch (e) {
                        if (context.mounted) _snack(context, fieldworkErrorText(context, e));
                      }
                    }
                  },
                  child: Text(s.t('fw_release')),
                ),
            ]),
          ],
          if (status == 'in_progress') ...[
            Text(s.t('fw_finishIntro')),
            photoRow(s.t('fw_photosAfter')),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _strength,
              decoration: InputDecoration(labelText: s.t('ap_strength')),
              items: [
                const DropdownMenuItem<String>(value: null, child: Text('—')),
                for (final v in ['faible', 'moyenne', 'forte']) DropdownMenuItem(value: v, child: Text(s.t('ap_strength_$v'))),
              ],
              onChanged: (v) => setState(() => _strength = v),
            ),
            DropdownButtonFormField<bool>(
              isExpanded: true,
              initialValue: _queen,
              decoration: InputDecoration(labelText: s.t('ap_queen')),
              items: [
                const DropdownMenuItem<bool>(value: null, child: Text('—')),
                DropdownMenuItem(value: true, child: Text(s.t('ap_yes'))),
                DropdownMenuItem(value: false, child: Text(s.t('ap_no'))),
              ],
              onChanged: (v) => setState(() => _queen = v),
            ),
            TextField(
              controller: _honey,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('ap_honey')),
            ),
            TextField(
              key: Key('fw-report-${m['id']}'),
              controller: _report,
              maxLines: 4,
              maxLength: 4000,
              decoration: InputDecoration(labelText: s.t('fw_report')),
              onChanged: (_) => setState(() {}),
            ),
            FilledButton(
              key: Key('fw-finish-${m['id']}'),
              onPressed: _busy || _report.text.trim().length < 10
                  ? null
                  : () {
                      final honey = double.tryParse(_honey.text.trim().replaceAll(',', '.'));
                      _step('fieldworkFinish', {
                        'report': _report.text.trim(),
                        'visit': {
                          if (_strength != null) 'colony_strength': _strength,
                          if (_queen != null) 'queen_seen': _queen,
                          'harvest_honey_kg': ?honey,
                        },
                      }, 'fw_finished');
                    },
              child: Text(s.t('fw_finish')),
            ),
          ],
        ]),
      ),
    );
  }
}

class _ApplyForm extends StatefulWidget {
  const _ApplyForm({required this.onDone});
  final Future<void> Function() onDone;
  @override
  State<_ApplyForm> createState() => _ApplyFormState();
}

class _ApplyFormState extends State<_ApplyForm> {
  final _commune = TextEditingController(), _zone = TextEditingController(), _lat = TextEditingController();
  final _lng = TextEditingController(), _equipment = TextEditingController();
  final _skills = <String>{};
  String? _doc;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_commune, _zone, _lat, _lng, _equipment]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
  bool get _ready => _commune.text.trim().length >= 2 && _skills.isNotEmpty && _doc != null && _n(_lat) != null && _n(_lng) != null;

  Future<void> _submit() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('fieldworkApply', {
        'commune': _commune.text.trim(),
        if (_zone.text.trim().isNotEmpty) 'zone': _zone.text.trim(),
        'base_lat': _n(_lat),
        'base_lng': _n(_lng),
        'skills': [for (final k in kSkills) if (_skills.contains(k)) k],
        if (_equipment.text.trim().isNotEmpty) 'equipment': _equipment.text.trim(),
        'id_document': _doc,
      });
      if (!mounted) return;
      _snack(context, s.t('fw_applySent'));
      await widget.onDone();
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget f(String k, TextEditingController c, String label, {TextInputType? type}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(key: Key(k), controller: c, keyboardType: type, decoration: InputDecoration(labelText: label), onChanged: (_) => setState(() {})),
        );
    const dec = TextInputType.numberWithOptions(decimal: true, signed: true);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('fw_applyTitle'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('fw_applyIntro')),
          f('fw-a-commune', _commune, s.t('fw_commune')),
          f('fw-a-zone', _zone, s.t('fw_zone')),
          Text(s.t('fw_base'), style: Theme.of(context).textTheme.titleSmall),
          Row(children: [
            Expanded(child: f('fw-a-lat', _lat, s.t('ap_lat'), type: dec)),
            const SizedBox(width: 8),
            Expanded(child: f('fw-a-lng', _lng, s.t('ap_lng'), type: dec)),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('fw-a-gps'),
              icon: const Icon(Icons.my_location),
              onPressed: () async {
                try {
                  final p = await _position();
                  setState(() {
                    _lat.text = '${p['lat']}';
                    _lng.text = '${p['lng']}';
                  });
                } catch (e) {
                  if (context.mounted) _snack(context, fieldworkErrorText(context, e));
                }
              },
              label: Text(s.t('ap_useGps')),
            ),
          ),
          Text(s.t('fw_basePrivate'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(s.t('fw_skills'), style: Theme.of(context).textTheme.titleSmall),
          Wrap(spacing: 6, children: [
            for (final k in kSkills)
              FilterChip(
                key: Key('fw-a-skill-$k'),
                label: Text(s.t('fw_sk_$k')),
                selected: _skills.contains(k),
                onSelected: (v) => setState(() => v ? _skills.add(k) : _skills.remove(k)),
              ),
          ]),
          f('fw-a-equipment', _equipment, s.t('fw_equipment')),
          ListTile(
            key: const Key('fw-a-doc'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(_doc == null ? Icons.badge_outlined : Icons.check_circle, color: _doc == null ? null : Colors.green),
            title: Text(s.t('fw_document')),
            subtitle: Text(s.t(_doc == null ? 'fw_docPrivate' : 'fw_docReady')),
            onTap: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      final uri = await _upload(context, 'dossier');
                      if (uri != null && mounted) setState(() => _doc = uri);
                    } catch (e) {
                      if (context.mounted) _snack(context, fieldworkErrorText(context, e));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
          ),
          FilledButton(key: const Key('fw-a-submit'), onPressed: _busy || !_ready ? null : _submit, child: Text(s.t('fw_applySubmit'))),
        ]),
      ),
    );
  }
}

// ── Équipe (admin, technicien de terrain) ──────────────────────────────────────────────────────────────
const kFieldworkTeamRoles = {'admin', 'field_technician'};
const _settingKeys = [
  'start_radius_km', 'step_km', 'max_radius_km', 'widen_after_minutes', 'position_fresh_minutes', 'arrival_radius_m', 'owner_review_days',
];
const _intSettings = {'widen_after_minutes', 'position_fresh_minutes', 'arrival_radius_m', 'owner_review_days'};

class FieldworkBoardScreen extends StatefulWidget {
  const FieldworkBoardScreen({super.key});
  @override
  State<FieldworkBoardScreen> createState() => _FieldworkBoardScreenState();
}

class _FieldworkBoardScreenState extends State<FieldworkBoardScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  String _view = 'missions';
  String _filter = 'todo';

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('fieldworkBoard', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Action d'équipe : appel, message, rechargement. Renvoie vrai si elle a abouti.
  Future<bool> _act(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return true;
      _snack(context, s.t(done));
      await _load();
      return true;
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
      return false;
    }
  }

  Future<String?> _note(String label, {bool required = true}) => showDialog<String>(
        context: context,
        builder: (_) => _NoteDialog(label: label, required: required),
      );

  Future<void> _orderCorabeille() async {
    final api = AppScope.of(context).api;
    try {
      final r = await Future.wait([api.fn('fieldworkCatalog', {}), api.fn('apiariesList', {})]);
      final catalog = jsonMap(r[0]);
      final corab = jsonList(jsonMap(r[1])['apiaries']).where((a) => a['owner_kind'] == 'corabeille').toList();
      if (!mounted) return;
      if (catalog['open'] != true || corab.isEmpty) {
        _snack(context, S.of(context).t(catalog['open'] != true ? 'fw_notOpen' : 'fw_noApiary'));
        return;
      }
      final done = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(builder: (_) => OrderFormScreen(apiaries: corab, catalog: catalog, corabeille: true)),
      );
      if (done != null) await _load();
    } catch (e) {
      if (mounted) _snack(context, fieldworkErrorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final admin = d['admin'] == true;
      final views = ['missions', 'dossiers', if (admin) ...['payouts', 'settings']];
      final view = views.contains(_view) ? _view : 'missions';
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          if (d['module_on'] == true && jsonMap(d['settings'])['terms_version'] == null)
            Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('fw_closedNote')))),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<String>(
              segments: [for (final v in views) ButtonSegment(value: v, label: Text(s.t('fw_view_$v')))],
              selected: {view},
              onSelectionChanged: (v) => setState(() => _view = v.first),
            ),
          ),
          const SizedBox(height: 8),
          ...switch (view) {
            'dossiers' => _dossiers(d),
            'payouts' => _payouts(d),
            'settings' => [_SettingsForm(settings: jsonMap(d['settings']), onSave: (v) => _act('fieldworkSettingsSave', v, 'fw_settingsSaved')), ..._rates(d)],
            _ => _missions(d),
          },
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('fw_boardTitle'))), body: body);
  }

  List<Widget> _missions(Map<String, dynamic> d) {
    final s = S.of(context);
    final admin = d['admin'] == true;
    bool todo(Map<String, dynamic> m) => m['needs_team'] == true || m['team_can_review'] == true || m['status'] == 'disputed';
    final rows = jsonList(d['missions']).where((m) => switch (_filter) {
          'todo' => todo(m),
          'active' => ['open', 'assigned', 'in_progress', 'submitted'].contains(m['status']),
          _ => true,
        }).toList();
    final workers = jsonList(d['workers']);
    return [
      Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final f in ['todo', 'active', 'all'])
          ChoiceChip(key: Key('fw-f-$f'), label: Text(s.t('fw_filter_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
        if (admin) OutlinedButton(key: const Key('fw-order-corab'), onPressed: _orderCorabeille, child: Text(s.t('fw_orderCorabeille'))),
      ]),
      if (rows.isEmpty) EmptyState(s.t('fw_noMissionsTeam')),
      for (final m in rows) _teamMission(d, m, admin, workers),
    ];
  }

  Widget _teamMission(Map<String, dynamic> d, Map<String, dynamic> m, bool admin, List<Map<String, dynamic>> workers) {
    final s = S.of(context);
    final self = m['worker_id'] == d['me'] || m['ordered_by'] == d['me'];
    final capable = workers
        .where((w) => w['status'] == 'active' && (w['skills'] as List? ?? const []).contains(m['skill']) && w['user_id'] != m['ordered_by'])
        .toList();
    return Card(
      key: Key('fw-tm-${m['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _MissionHead(m: m),
          Text('${s.t('fw_orderer')} : ${m['owner_kind'] == 'corabeille' ? 'CORABEILLE' : m['orderer_name'] ?? '—'}'),
          if (m['worker_name'] != null) Text('${s.t('fw_worker')} : ${m['worker_name']}'),
          if (m['internal'] != true)
            Text('${s.t('fw_price')} : ${fcfa(context, asIntOrNull(m['price_xof']))} · ${s.t('fw_shareOf', {'a': fcfa(context, asIntOrNull(m['worker_share_xof']))})}'),
          if (m['status'] == 'open' && m['radius_km'] != null) Text('${s.t('fw_radius')} : ${m['radius_km']} km'),
          if (m['status'] == 'submitted' && m['review_due_at'] != null) Text('${s.t('fw_ownerDue')} : ${dateTime(context, DateTime.tryParse('${m['review_due_at']}')?.toLocal())}'),
          if (m['needs_team'] == true) Text(s.t('fw_needsTeam'), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
          if (m['cancel_reason'] != null) Text(s.t('fw_cancelReason', {'r': '${m['cancel_reason']}'})),
          _Proofs(m: m),
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (m['status'] == 'open' && capable.isNotEmpty)
              OutlinedButton(
                key: Key('fw-assign-${m['id']}'),
                onPressed: () async {
                  final w = await showDialog<String>(
                    context: context,
                    builder: (c) => SimpleDialog(title: Text(s.t('fw_assignTo')), children: [
                      for (final w in capable)
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(c, '${w['user_id']}'),
                          child: Text('${w['name'] ?? '—'} · ${w['commune'] ?? ''}${w['is_online'] == true ? ' · ${s.t('fw_online')}' : ''}'),
                        ),
                    ]),
                  );
                  if (w != null) await _act('fieldworkAssign', {'mission_id': m['id'], 'worker_id': w}, 'fw_assigned');
                },
                child: Text(s.t('fw_assign')),
              ),
            if (m['team_can_review'] == true && !self) ...[
              FilledButton(
                key: Key('fw-tr-ok-${m['id']}'),
                onPressed: () async {
                  final n = await _note(s.t('fw_reviewLabel'));
                  if (n != null) await _act('fieldworkTeamReview', {'mission_id': m['id'], 'decision': 'validate', 'note': n}, 'fw_reviewed');
                },
                child: Text(s.t('fw_teamValidate')),
              ),
              OutlinedButton(
                onPressed: () async {
                  final n = await _note(s.t('fw_reviewLabel'));
                  if (n != null) await _act('fieldworkTeamReview', {'mission_id': m['id'], 'decision': 'dispute', 'note': n}, 'fw_reviewed');
                },
                child: Text(s.t('fw_dispute')),
              ),
            ],
            if (m['status'] == 'submitted' && m['owner_kind'] == 'corabeille' && admin && !self)
              FilledButton(
                key: Key('fw-corab-ok-${m['id']}'),
                onPressed: () => _act('fieldworkValidate', {'mission_id': m['id'], 'accept': true}, 'fw_validated'),
                child: Text(s.t('fw_validate')),
              ),
            if (m['status'] == 'disputed' && admin && !self) ...[
              FilledButton(
                key: Key('fw-resolve-w-${m['id']}'),
                onPressed: () async {
                  final n = await _note(s.t('fw_resolveLabel'));
                  if (n != null) await _act('fieldworkResolve', {'mission_id': m['id'], 'outcome': 'worker', 'note': n}, 'fw_resolved');
                },
                child: Text(s.t('fw_payWorker')),
              ),
              OutlinedButton(
                onPressed: () async {
                  final n = await _note(s.t('fw_resolveLabel'));
                  if (n != null) await _act('fieldworkResolve', {'mission_id': m['id'], 'outcome': 'owner', 'note': n}, 'fw_resolved');
                },
                child: Text(s.t('fw_refundOwner')),
              ),
            ],
            if (admin && ['awaiting_payment', 'open', 'assigned', 'in_progress'].contains(m['status']))
              TextButton(
                key: Key('fw-tcancel-${m['id']}'),
                onPressed: () async {
                  final n = await _note(s.t('fw_cancelLabel'));
                  if (n != null) await _act('fieldworkCancel', {'mission_id': m['id'], 'reason': n}, 'fw_cancelled');
                },
                child: Text(s.t('fw_teamCancel')),
              ),
          ]),
        ]),
      ),
    );
  }

  List<Widget> _dossiers(Map<String, dynamic> d) {
    final s = S.of(context);
    final workers = jsonList(d['workers']);
    if (workers.isEmpty) return [EmptyState(s.t('fw_noWorkers'))];
    return [
      for (final w in workers)
        Card(
          key: Key('fw-w-${w['user_id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${w['name'] ?? '—'}', style: Theme.of(context).textTheme.titleMedium)),
                Chip(label: Text(s.t('fw_ws_${w['status']}'))),
              ]),
              Text('${w['commune'] ?? ''} · ${w['code'] ?? ''}${w['submitted_at'] == null ? '' : ' · ${s.t('fw_submittedOn', {'d': _day(w['submitted_at'])})}'}'),
              Text([for (final k in (w['skills'] as List? ?? const [])) s.has('fw_sk_$k') ? s.t('fw_sk_$k') : '$k'].join(', ')),
              if (w['zone'] != null) Text('${w['zone']}', style: Theme.of(context).textTheme.bodySmall),
              if (w['equipment'] != null) Text('${w['equipment']}', style: Theme.of(context).textTheme.bodySmall),
              if (w['review_note'] != null) Text(s.t('fw_lastNote', {'n': '${w['review_note']}'})),
              Wrap(spacing: 8, children: [
                TextButton.icon(
                  key: Key('fw-doc-${w['user_id']}'),
                  icon: const Icon(Icons.badge_outlined),
                  onPressed: () async {
                    try {
                      final r = jsonMap(await AppScope.of(context).api.fn('fieldworkDossierUrl', {'user_id': w['user_id']}));
                      await launchUrl(Uri.parse('${r['url']}'), mode: LaunchMode.externalApplication);
                    } catch (e) {
                      if (mounted) _snack(context, fieldworkErrorText(context, e));
                    }
                  },
                  label: Text(s.t('fw_seeDocument')),
                ),
                if (w['user_id'] != d['me'] && ['pending', 'suspended', 'rejected'].contains(w['status']))
                  FilledButton(
                    key: Key('fw-activate-${w['user_id']}'),
                    onPressed: () => _act('fieldworkReview', {'user_id': w['user_id'], 'decision': 'active'}, 'fw_activated'),
                    child: Text(s.t('fw_activate')),
                  ),
                if (w['user_id'] != d['me'] && w['status'] == 'pending')
                  OutlinedButton(
                    onPressed: () async {
                      final n = await _note(s.t('fw_reasonLabel'));
                      if (n != null) await _act('fieldworkReview', {'user_id': w['user_id'], 'decision': 'rejected', 'note': n}, 'fw_decided');
                    },
                    child: Text(s.t('fw_reject')),
                  ),
                if (w['user_id'] != d['me'] && w['status'] == 'active')
                  OutlinedButton(
                    onPressed: () async {
                      final n = await _note(s.t('fw_reasonLabel'));
                      if (n != null) await _act('fieldworkReview', {'user_id': w['user_id'], 'decision': 'suspended', 'note': n}, 'fw_decided');
                    },
                    child: Text(s.t('fw_suspend')),
                  ),
              ]),
            ]),
          ),
        ),
    ];
  }

  List<Widget> _payouts(Map<String, dynamic> d) {
    final s = S.of(context);
    final payouts = jsonList(d['payouts']);
    if (payouts.isEmpty) return [EmptyState(s.t('fw_noPayouts'))];
    return [
      for (final p in payouts)
        Card(
          key: Key('fw-p-${p['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${fcfa(context, asIntOrNull(p['amount_xof']))} · ${s.t('fw_pk_${p['kind']}')}', style: Theme.of(context).textTheme.titleMedium)),
                Chip(label: Text(s.t('fw_ps_${p['status']}'))),
              ]),
              Text('${p['beneficiary_name'] ?? '—'}'),
              if (p['reference'] != null) Text(s.t('fw_reference', {'r': '${p['reference']}'}), style: Theme.of(context).textTheme.bodySmall),
              if (p['last_error'] != null) Text('${p['last_error']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              if (p['status'] != 'sent' && p['beneficiary_id'] != d['me'])
                Wrap(spacing: 8, children: [
                  FilledButton.icon(
                    key: Key('fw-send-${p['id']}'),
                    icon: const Icon(Icons.send_to_mobile),
                    onPressed: () async {
                      if (await _confirm(context, s.t('fw_sendConfirm', {'a': fcfa(context, asIntOrNull(p['amount_xof']))}))) {
                        await _act('pawapaySend', {'source': 'fieldwork', 'ref': '${p['id']}'}, 'fw_sendDone');
                      }
                    },
                    label: Text(s.t('fw_sendMoney')),
                  ),
                  OutlinedButton(
                    key: Key('fw-mark-${p['id']}'),
                    onPressed: () async {
                      final ref = await _note(s.t('fw_referenceLabel'));
                      if (ref != null) await _act('fieldworkPayoutMark', {'payout_id': p['id'], 'status': 'sent', 'reference': ref}, 'fw_payoutMarked');
                    },
                    child: Text(s.t('fw_markSent')),
                  ),
                  CosignBox(source: 'fieldwork', refId: '${p['id']}'),
                  TextButton(
                    onPressed: () async {
                      final ref = await _note(s.t('fw_referenceLabel'));
                      if (ref != null) await _act('fieldworkPayoutMark', {'payout_id': p['id'], 'status': 'failed', 'reference': ref}, 'fw_payoutMarked');
                    },
                    child: Text(s.t('fw_markFailed')),
                  ),
                ]),
            ]),
          ),
        ),
    ];
  }

  List<Widget> _rates(Map<String, dynamic> d) {
    final s = S.of(context);
    final rates = jsonList(d['rates']);
    Future<void> edit([Map<String, dynamic>? r]) async {
      final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => RateFormScreen(rate: r)));
      if (v != null) await _act('fieldworkRateSave', v, 'fw_rateSaved');
    }

    return [
      SectionTitle(s.t('fw_ratesTitle')),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(key: const Key('fw-rate-add'), icon: const Icon(Icons.add), onPressed: edit, label: Text(s.t('fw_addRate'))),
      ),
      if (rates.isEmpty) EmptyState(s.t('fw_noRatesTeam')),
      for (final r in rates)
        CompactTile(
          icon: r['active'] == true ? Icons.check_circle_outline : Icons.pause_circle_outline,
          title: '${r['label']}',
          subtitle: [
            fcfa(context, asIntOrNull(r['price_xof'])),
            s.t('fw_commission', {'p': '${r['commission_pct'] ?? 0}'}),
            s.t(r['active'] == true ? 'fw_rateOn' : 'fw_rateOff'),
          ].join(' · '),
          onTap: () => edit(r),
        ),
    ];
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.label, this.required = true});
  final String label;
  final bool required;
  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = !widget.required || _c.text.trim().length >= 3;
    return AlertDialog(
      content: TextField(
        key: const Key('fw-note'),
        controller: _c,
        maxLines: 3,
        maxLength: 2000,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('fw_back'))),
        FilledButton(key: const Key('fw-note-send'), onPressed: ok ? () => Navigator.pop(context, _c.text.trim()) : null, child: Text(s.t('fw_send'))),
      ],
    );
  }
}

/// Réglages (rayons, délais, clauses) : on n'envoie que ce qui a changé ; rien n'est pré-rempli d'office.
class _SettingsForm extends StatefulWidget {
  const _SettingsForm({required this.settings, required this.onSave});
  final Map<String, dynamic> settings;
  final Future<bool> Function(Map<String, dynamic>) onSave;
  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late final Map<String, TextEditingController> _c = {
    for (final k in [..._settingKeys, 'terms_version', 'terms_text']) k: TextEditingController(text: widget.settings[k] == null ? '' : '${widget.settings[k]}'),
  };
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _changes() {
    final out = <String, dynamic>{};
    for (final k in _settingKeys) {
      final t = _c[k]!.text.trim().replaceAll(',', '.');
      final before = widget.settings[k] == null ? '' : '${widget.settings[k]}';
      if (t == before || t.isEmpty) continue;
      final n = _intSettings.contains(k) ? int.tryParse(t) : double.tryParse(t);
      if (n == null) return null;
      out[k] = n;
    }
    for (final k in ['terms_version', 'terms_text']) {
      final t = _c[k]!.text.trim();
      if (t.isNotEmpty && t != '${widget.settings[k] ?? ''}') out[k] = t;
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
          Text(s.t('fw_settingsTitle'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('fw_radiusHelp'), style: Theme.of(context).textTheme.bodySmall),
          for (final k in _settingKeys)
            TextField(
              key: Key('fw-set-$k'),
              controller: _c[k],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('fw_set_$k')),
              onChanged: (_) => setState(() {}),
            ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('fw-set-terms_version'),
            controller: _c['terms_version'],
            maxLength: 40,
            decoration: InputDecoration(labelText: s.t('fw_termsVersion')),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            key: const Key('fw-set-terms_text'),
            controller: _c['terms_text'],
            maxLines: 8,
            maxLength: 20000,
            decoration: InputDecoration(labelText: s.t('fw_termsText'), helperText: s.t('fw_termsHelp'), helperMaxLines: 3, border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (ch == null) Text(s.t('fw_err_invalid_values'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(
            key: const Key('fw-set-save'),
            onPressed: _busy || ch == null || ch.isEmpty
                ? null
                : () async {
                    setState(() => _busy = true);
                    await widget.onSave(ch);
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(s.t('fw_save')),
          ),
        ]),
      ),
    );
  }
}

/// Un tarif de la grille. Nouveau tarif : rien n'est pré-rempli (ni prix ni commission) et il part retiré.
class RateFormScreen extends StatefulWidget {
  const RateFormScreen({super.key, this.rate});
  final Map<String, dynamic>? rate;
  @override
  State<RateFormScreen> createState() => _RateFormScreenState();
}

class _RateFormScreenState extends State<RateFormScreen> {
  late String _skill = '${widget.rate?['skill'] ?? 'visite'}';
  late final _label = TextEditingController(text: '${widget.rate?['label'] ?? ''}');
  late final _desc = TextEditingController(text: '${widget.rate?['description'] ?? ''}');
  late final _price = TextEditingController(text: widget.rate?['price_xof'] == null ? '' : '${widget.rate!['price_xof']}');
  late final _pct = TextEditingController(text: widget.rate?['commission_pct'] == null ? '' : '${widget.rate!['commission_pct']}');
  late bool _active = widget.rate?['active'] == true;

  @override
  void dispose() {
    for (final c in [_label, _desc, _price, _pct]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final price = int.tryParse(_price.text.trim());
    final pct = double.tryParse(_pct.text.trim().replaceAll(',', '.'));
    final ok = _label.text.trim().length >= 2 && price != null && price >= 0 && pct != null && pct >= 0 && pct <= 100;
    final share = ok ? price - (price * pct / 100).round() : null;
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.rate == null ? 'fw_addRate' : 'fw_edit'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        TextField(key: const Key('fw-r-label'), controller: _label, maxLength: 120, decoration: InputDecoration(labelText: s.t('fw_rateLabel')), onChanged: (_) => setState(() {})),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _skill,
          decoration: InputDecoration(labelText: s.t('fw_rateSkill')),
          items: [for (final k in kSkills) DropdownMenuItem(value: k, child: Text(s.t('fw_sk_$k')))],
          onChanged: (v) => setState(() => _skill = v ?? _skill),
        ),
        TextField(key: const Key('fw-r-price'), controller: _price, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('fw_ratePrice')), onChanged: (_) => setState(() {})),
        TextField(key: const Key('fw-r-pct'), controller: _pct, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: s.t('fw_rateCommission')), onChanged: (_) => setState(() {})),
        if (share != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('fw_rateShare', {'a': fcfa(context, share)}))),
        TextField(controller: _desc, maxLines: 3, maxLength: 2000, decoration: InputDecoration(labelText: s.t('fw_rateDescription'))),
        SwitchListTile(key: const Key('fw-r-active'), contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('fw_rateActive'))),
        FilledButton(
          key: const Key('fw-r-save'),
          onPressed: !ok
              ? null
              : () => Navigator.pop(context, {
                    if (widget.rate?['id'] != null) 'id': widget.rate!['id'],
                    'skill': _skill,
                    'label': _label.text.trim(),
                    if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
                    'price_xof': price,
                    'commission_pct': pct,
                    'active': _active,
                  }),
          child: Text(s.t('fw_save')),
        ),
      ]),
    );
  }
}
