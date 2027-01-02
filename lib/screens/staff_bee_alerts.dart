// Urgences abeilles côté équipe dans l'application (propriétaire, 10/12/2026 : finir les écrans
// d'équipe encore partiels). Mêmes fonctions et mêmes règles que le tableau du site :
// beeAlertBoard (en cours / terminées / toutes), beeAlertDetail (fiche : lieu, photos par liens
// courts, intervenants proches, historique), beeAlertAct (classer public/privé, désigner un
// intervenant, faire avancer, annuler ou classer faux, noter), beeAlertValidate (valider la
// mission : fait ou déplacement, distance). Administration et responsable des opérations ;
// l'intervenant désigné voit sa fiche.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ids.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../core/phone_call.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'bee_invoice.dart';
import 'bee_phase2.dart';
import 'staff_bee_more.dart';
import 'staff_field.dart' show openMap;
import '../theme.dart';

const kBeeStaffRoles = {'admin', 'operations_manager'};
const _closed = {'termine', 'annule', 'faux'};

String beeStatus(S s, Object? st) => s.has('bs_st_$st') ? s.t('bs_st_$st') : '$st';

class BeeAlertsStaffScreen extends StatefulWidget {
  const BeeAlertsStaffScreen({super.key});
  @override
  State<BeeAlertsStaffScreen> createState() => _BeeAlertsStaffScreenState();
}

class _BeeAlertsStaffScreenState extends State<BeeAlertsStaffScreen> {
  bool _admin = false;

  String _filter = 'ouvertes';
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      // Organismes et réglages : administrateur (le serveur refuse les autres de toute façon).
      unawaited(() async {
        try {
          final me = await AppScope.of(context).api.me();
          if (mounted) setState(() => _admin = me.isAdmin);
        } catch (_) {}
      }());
    }
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('beeAlertBoard', {'status': _filter}));
      if (mounted) setState(() => (_items = jsonList(r['items']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    final Widget body;
    if (_error != null && items == null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items.isEmpty) {
      body = Center(child: EmptyState(s.t('bs_empty')));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          children: [
            ListGroup(
              children: [
                for (final a in items)
                  CompactTile(
                    key: Key('bs-${a['id']}'),
                    icon: a['danger'] == true ? Icons.warning_amber : Icons.hive_outlined,
                    title: '${a['code'] ?? ''} · ${[a['city'], a['district']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ')}',
                    subtitle: [
                      beeStatus(s, a['status']),
                      if (a['danger'] == true) s.t('bs_danger'),
                      if ('${a['place_kind'] ?? ''}'.isNotEmpty) s.t('bs_place_${a['place_kind']}'),
                    ].join(' · '),
                    onTap: () async {
                      await context.push('/equipe/urgences/${a['id']}');
                      if (mounted) await _load();
                    },
                  ),
              ],
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('bs_title')),
        actions: [
          IconButton(
            key: const Key('bs-quarantine'),
            tooltip: s.t('p2_staff_title'),
            icon: const Icon(Icons.hive_outlined),
            onPressed: () => context.push('/equipe/urgences/ruches'),
          ),
          if (_admin)
            IconButton(
              key: const Key('bs-bodies'),
              tooltip: s.t('bm_bodies'),
              icon: const Icon(Icons.account_balance_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BeeBodiesScreen())),
            ),
          if (_admin)
            IconButton(
              key: const Key('bs-settings'),
              tooltip: s.t('bm_settings'),
              icon: const Icon(Icons.tune),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BeeSettingsScreen())),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('bs-report'),
        onPressed: () async {
          final v = await showModalBottomSheet<Map<String, dynamic>>(
            context: context,
            isScrollControlled: true,
            builder: (_) => const BeeStaffReportSheet(),
          );
          if (v == null || !context.mounted) return;
          try {
            await AppScope.of(context).api.fn('beeAlertStaffReport', v);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('bm_reported'))));
            await _load();
          } catch (e) {
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
          }
        },
        icon: const Icon(Icons.add_alert_outlined),
        label: Text(s.t('bm_report')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<String>(
              segments: [
                for (final f in const ['ouvertes', 'terminees', 'toutes'])
                  ButtonSegment(value: f, label: Text(s.t('bs_f_$f'))),
              ],
              selected: {_filter},
              onSelectionChanged: (v) {
                setState(() => (_filter = v.first, _items = null));
                unawaited(_load());
              },
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class BeeAlertStaffDetail extends StatefulWidget {
  const BeeAlertStaffDetail({super.key, required this.id});
  final String id;
  @override
  State<BeeAlertStaffDetail> createState() => _BeeAlertStaffDetailState();
}

class _BeeAlertStaffDetailState extends State<BeeAlertStaffDetail> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  final _note = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  final _report = TextEditingController();
  bool _reportLoaded = false;

  @override
  void dispose() {
    _note.dispose();
    _report.dispose();
    super.dispose();
  }

  /// Preuve photo ou vidéo de l'équipe d'intervention (emplacement signé, envoi, enregistrement
  /// rejouable sans doublon grâce à l'identifiant choisi ici).
  Future<void> _addProof() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context,
        allowed: const {'image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/webm', 'video/quicktime'},
        maxBytes: 20 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('beeAlertProofUpload', {'id': widget.id, 'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, slot, m);
      if (!mounted) return;
      setState(() => _busy = false);
      await _run('beeAlertProofAdd', {'id': widget.id, 'proof_id': newUuid(), 'path': path});
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('beeAlertDetail', {'id': widget.id}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body) async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('bs_saved'))));
      _note.clear();
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(String action, {String? value}) => _run('beeAlertAct', {
        'id': widget.id,
        'action': action,
        'value': ?value,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });

  Future<void> _validate() async {
    final s = S.of(context);
    final km = TextEditingController();
    String outcome = 'fait';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(s.t('bs_validate')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'fait', label: Text(s.t('bs_out_fait'))),
                  ButtonSegment(value: 'deplacement', label: Text(s.t('bs_out_deplacement'))),
                ],
                selected: {outcome},
                onSelectionChanged: (v) => set(() => outcome = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('bs-km'),
                controller: km,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: s.t('bs_distance')),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
            FilledButton(key: const Key('bs-validate-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('bs_validate'))),
          ],
        ),
      ),
    );
    final distance = double.tryParse(km.text.replaceAll(',', '.'));
    // Le champ sert encore pendant la fermeture animée de la fenêtre : libéré après.
    Future<void>.delayed(const Duration(seconds: 1), km.dispose);
    if (ok != true || distance == null || !mounted) return;
    await _run('beeAlertValidate', {
      'id': widget.id,
      'outcome': outcome,
      'distance_km': distance,
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('bs_title'))),
        body: Center(child: _error != null ? ErrorState(_error!, onRetry: _load) : const CircularProgressIndicator()),
      );
    }
    final a = jsonMap(d['alert']);
    final staff = d['staff'] == true;
    final open = !_closed.contains(a['status']);
    final media = jsonList(a['media']);
    final responders = jsonList(d['responders']);
    final events = jsonList(d['events']);
    final lat = a['lat'] as num?, lng = a['lng'] as num?;
    final lot3 = d['lot3'] == true;
    final proofs = jsonList(d['proofs']);
    final onSite = ['sur_place', 'termine'].contains(a['status']) && a['validated_at'] == null;
    if (!_reportLoaded) {
      _reportLoaded = true;
      _report.text = '${a['responder_report'] ?? ''}';
    }
    return Scaffold(
      appBar: AppBar(title: Text('${a['code'] ?? s.t('bs_title')}')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            ListGroup(
              children: [
                CompactTile(icon: Icons.flag_outlined, title: beeStatus(s, a['status']), subtitle: a['danger'] == true ? s.t('bs_danger') : null),
                CompactTile(
                  icon: Icons.place_outlined,
                  title: [a['address'], a['district'], a['city']].where((x) => '${x ?? ''}'.isNotEmpty).join(', '),
                  subtitle: '${a['place_kind'] ?? ''}'.isEmpty ? null : s.t('bs_place_${a['place_kind']}'),
                  trailing: lat != null && lng != null
                      ? IconButton(tooltip: s.t('bs_route'), icon: const Icon(Icons.directions), onPressed: () => openMap(lat, lng))
                      : null,
                ),
                if ('${a['description'] ?? ''}'.isNotEmpty) CompactTile(icon: Icons.notes, title: '${a['description']}'),
                if ('${a['reporter_phone'] ?? ''}'.isNotEmpty)
                  CompactTile(
                    icon: Icons.call_outlined,
                    title: s.t('bs_reporter'),
                    subtitle: '${a['reporter_phone']}',
                    onTap: () => callNumber(context, '${a['reporter_phone']}'),
                  ),
              ],
            ),
            if (media.isNotEmpty)
              SizedBox(
                height: 120,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final m in media)
                      if ('${m['url'] ?? ''}'.startsWith('https://'))
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(Radii.s),
                            child: Image.network('${m['url']}', width: 140, height: 112, fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox(width: 140, child: Icon(Icons.videocam_outlined))),
                          ),
                        ),
                  ],
                ),
              ),
            if (staff && open) ...[
              SectionTitle(s.t('bs_classify')),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in const ['public', 'private'])
                    ChoiceChip(
                      key: Key('bs-place-$p'),
                      label: Text(s.t('bs_place_$p')),
                      selected: a['place_kind'] == p,
                      onSelected: _busy ? null : (_) => _act('classer', value: p),
                    ),
                ],
              ),
              SectionTitle(s.t('bs_responders')),
              if (responders.isEmpty)
                Text(s.t('bs_noResponders'), style: t.bodySmall)
              else
                ListGroup(
                  children: [
                    for (final r in responders)
                      CompactTile(
                        key: Key('bs-resp-${r['user_id']}'),
                        icon: a['responder_id'] == r['user_id'] ? Icons.check_circle : Icons.person_outline,
                        title: '${r['name'] ?? '—'}',
                        subtitle: '${r['km']} km',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if ('${r['phone'] ?? ''}'.isNotEmpty)
                              IconButton(tooltip: s.t('bs_call'), icon: const Icon(Icons.call), onPressed: () => callNumber(context, '${r['phone']}')),
                            if (a['responder_id'] != r['user_id'])
                              TextButton(
                                key: Key('bs-assign-${r['user_id']}'),
                                onPressed: _busy ? null : () => _act('assigner', value: '${r['user_id']}'),
                                child: Text(s.t('bs_assign')),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
            if (open && a['responder_id'] != null) ...[
              SectionTitle(s.t('bs_progress')),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final st in const ['en_route', 'sur_place', 'termine'])
                    ChoiceChip(
                      key: Key('bs-st-$st'),
                      label: Text(s.t('bs_to_$st')),
                      selected: a['status'] == st,
                      onSelected: _busy ? null : (_) => _act('statut', value: st),
                    ),
                ],
              ),
            ],
            if (lot3 && (proofs.isNotEmpty || onSite)) ...[
              SectionTitle(s.t('bs_proofs')),
              if (proofs.isEmpty)
                Text(s.t('bs_noProofs'), style: t.bodySmall)
              else
                SizedBox(
                  height: 120,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in proofs)
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: p['kind'] == 'video' || !'${p['url'] ?? ''}'.startsWith('https://')
                              ? const SizedBox(width: 112, height: 112, child: Icon(Icons.videocam_outlined))
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(Radii.s),
                                  child: Image.network('${p['url']}', width: 140, height: 112, fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const SizedBox(width: 140, child: Icon(Icons.broken_image_outlined))),
                                ),
                        ),
                    ],
                  ),
                ),
              if (onSite) ...[
                Text(s.t('bs_proofDays', {'n': '${d['proof_days'] ?? 7}'}), style: t.bodySmall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('bs-proof'),
                    onPressed: _busy ? null : _addProof,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(s.t('bs_addProof')),
                  ),
                ),
              ],
            ],
            // Phase 2 (0198–0199) : inspection, questionnaire, plan et approbation, quarantaine.
            BeePhase2Section(
              alertId: widget.id,
              status: '${a['status']}',
              isResponder: d['is_lead'] == true ||
                  (a['responder_id'] != null && a['responder_id'] == AppScope.of(context).auth.userId),
              staff: staff,
              onChanged: _load,
            ),
            if (lot3 && onSite && (d['is_lead'] == true || staff)) ...[
              SectionTitle(s.t('bs_report')),
              TextField(
                key: const Key('bs-report'),
                controller: _report,
                minLines: 2,
                maxLines: 6,
                maxLength: 4000,
                decoration: InputDecoration(hintText: s.t('bs_reportHint')),
                onChanged: (_) => setState(() {}),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  key: const Key('bs-report-save'),
                  onPressed: _busy || _report.text.trim().length < 20
                      ? null
                      : () => _run('beeAlertReportSet', {'id': widget.id, 'text': _report.text.trim()}),
                  child: Text(s.t('bs_reportSave')),
                ),
              ),
            ],
            if (staff && ['sur_place', 'termine'].contains(a['status']) && d['payout'] == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  key: const Key('bs-validate'),
                  onPressed: _busy ? null : _validate,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(s.t('bs_validate')),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('bs-note'),
              controller: _note,
              maxLines: 3,
              minLines: 1,
              maxLength: 2000,
              decoration: InputDecoration(labelText: s.t('bs_note')),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  key: const Key('bs-add-note'),
                  onPressed: _busy ? null : () => _note.text.trim().isEmpty ? null : _run('beeAlertAct', {'id': widget.id, 'action': 'note', 'note': _note.text.trim()}),
                  child: Text(s.t('bs_addNote')),
                ),
                if (staff && open)
                  for (final st in const ['annule', 'faux'])
                    TextButton(
                      key: Key('bs-st-$st'),
                      onPressed: _busy ? null : () => _act('statut', value: st),
                      child: Text(s.t('bs_to_$st')),
                    ),
              ],
            ),
            if (events.isNotEmpty) ...[
              BeeAlertExtras(data: d, onChanged: _load),
              BeeInvoiceBlock(data: d, onChanged: _load),
              SectionTitle(s.t('bs_history')),
              ListGroup(
                children: [
                  for (final e in events.reversed)
                    CompactTile(
                      icon: Icons.history,
                      title: s.has('bs_ev_${e['kind']}') ? s.t('bs_ev_${e['kind']}') : '${e['kind']}',
                      subtitle: [
                        dateTime(context, DateTime.tryParse('${e['at']}')),
                        if ('${e['note'] ?? ''}'.isNotEmpty) '${e['note']}',
                      ].join(' · '),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
