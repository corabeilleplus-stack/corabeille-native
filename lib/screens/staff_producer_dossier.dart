// Dossier d'un producteur partenaire côté équipe (14/12/2026, plan unifié lot 3) : mêmes fonctions
// et mêmes règles que /admin/producteurs sur le site — exploitation, pratiques, photos et pièces
// (producerFileUrl : lien signé court), visite de terrain (planifier : producerPlanVisit ;
// compte rendu avec la grille « agriculture durable » : producerRecordVisit), décision
// (producerReview), Mobile Money (producerAdminUpdate, administration et finances), chiffres,
// réputation (producerReputationStaff, producerReviewHide, producerAdminRate). Côté technicien
// terrain : ses visites à faire (producerVisitsForTechnician) et le même compte rendu.
// Le serveur vérifie chaque rôle ; l'application ne fait qu'afficher.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import 'route_map.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/doc_view.dart';
import '../ui/reason_dialog.dart';
import 'staff_field.dart' show openMap;
import 'producer_manager.dart' show ProducerGestionTab;
import 'settings_producers_more.dart' show DossierZoneConflicts;
import 'staff_producer_stock.dart' show QualityHistorySection;
import 'staff_producers.dart' show ProducerDocsStaffSheet;
import '../theme.dart';

/// Grille de visite : le texte français est la référence enregistrée dans le dossier (comme le
/// site) ; l'écran en affiche la traduction (`pv_crit_<rang>`).
const kVisitGrid = [
  'Aucun pesticide ni engrais chimique de synthèse sur les cultures déclarées',
  'Compost, fumure organique ou paillage réellement utilisés',
  'Semences locales ou paysannes, ou origine connue',
  'Eau gérée sans gaspillage ni pollution',
  'Abeilles et pollinisateurs respectés (aucun traitement en floraison)',
  "Stockage propre, à l'abri, sans risque de contamination",
  'Hygiène de transformation correcte (si produits transformés)',
  "Traçabilité : le producteur sait d'où vient chaque lot",
  'Les produits proposés sont bien produits sur place',
];

String criterionLabel(S s, String c) {
  final i = kVisitGrid.indexOf(c);
  return i < 0 ? c : s.t('pv_crit_$i');
}

String _cats(S s, Object? cats) =>
    [for (final c in (cats is List ? cats : const [])) s.has('sp_cat_$c') ? s.t('sp_cat_$c') : '$c'].join(', ');

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

Future<void> openProducerFile(BuildContext context, String producerId, String uri) async {
  try {
    final r = jsonMap(await AppScope.of(context).api.fn('producerFileUrl', {'producer_id': producerId, 'uri': uri}));
    if (context.mounted) await openDoc(context, '${r['url'] ?? ''}');
  } catch (e) {
    if (context.mounted) _snack(context, errorText(context, e));
  }
}

class ProducerDossierScreen extends StatefulWidget {
  const ProducerDossierScreen({super.key, required this.producerId});
  final String producerId;
  @override
  State<ProducerDossierScreen> createState() => _ProducerDossierScreenState();
}

class _ProducerDossierScreenState extends State<ProducerDossierScreen> {
  Map<String, dynamic>? _board;
  Object? _error;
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
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('producersBoard', {}));
      if (mounted) setState(() => (_board = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _snack(context, done);
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String decision) async {
    final s = S.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('pa_dec_$decision'), optional: decision == 'verified' || decision == 'reinstated', keyPrefix: 'pdo'),
    );
    if (note == null || !mounted) return;
    await _run('producerReview', {'producer_id': widget.producerId, 'decision': decision, if (note.isNotEmpty) 'note': note}, s.t('pdo_decided'));
  }

  Future<void> _plan(List<Map<String, dynamic>> techs) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PlanSheet(techs: techs),
    );
    if (v == null || !mounted) return;
    await _run('producerPlanVisit', {'producer_id': widget.producerId, ...v}, s.t('pdo_planned'));
  }

  Future<void> _visit() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProducerVisitSheet(producerId: widget.producerId),
    );
    if (ok == true) await _load();
  }

  Future<void> _momo(Map<String, dynamic> p) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MomoSheet(operator: '${p['momo_operator'] ?? 'mtn'}', number: '${p['momo_number'] ?? ''}'),
    );
    if (v == null || !mounted) return;
    await _run('producerAdminUpdate', {'producer_id': widget.producerId, 'values': v}, s.t('pdo_momoSaved'));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _board;
    Map<String, dynamic>? p;
    for (final x in jsonList(d?['profiles'])) {
      if (x['user_id'] == widget.producerId) p = x;
    }
    final Widget body;
    if (_error != null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (p == null) {
      body = Center(child: EmptyState(s.t('pdo_gone')));
    } else {
      body = RefreshIndicator(onRefresh: _load, child: _content(context, s, d, p));
    }
    return Scaffold(
      appBar: AppBar(title: Text('${p?['display_name'] ?? s.t('pa_unnamed')}')),
      body: body,
    );
  }

  Widget _content(BuildContext context, S s, Map<String, dynamic> d, Map<String, dynamic> p) {
    final admin = d['is_admin'] == true;
    final field = d['scope'] == 'field';
    final status = '${p['status'] ?? ''}';
    final id = widget.producerId;
    final techs = jsonList(d['technicians']);
    final products = jsonList(d['links']).where((l) => l['producer_id'] == id).length;
    final sales = jsonList(d['sales']).where((x) => x['producer_id'] == id && x['status'] != 'cancelled').toList();
    int sum(Iterable<Map<String, dynamic>> it) => it.fold(0, (a, x) => a + asInt(x['net_xof']));
    final grid = jsonList(p['visit_grid']);
    final photos = [for (final u in (p['photos'] as List? ?? const [])) '$u'];
    final docs = [for (final u in (p['documents'] as List? ?? const [])) '$u'];
    final favorable = p['visit_result'] == 'favorable';
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
      children: [
        DossierZoneConflicts(producerId: id),
        Align(
          alignment: Alignment.centerLeft,
          child: Chip(
            key: const Key('pdo-status'),
            avatar: Icon(status == 'verified' ? Icons.verified : Icons.info_outline, size: 18),
            label: Text(s.has('pa_st_$status') ? s.t('pa_st_$status') : status),
          ),
        ),
        if (!field)
          KpiGrid(items: [
            Kpi(id: 'pdo-products', label: s.t('pdo_products'), value: '$products', icon: Icons.storefront_outlined),
            Kpi(id: 'pdo-sales', label: s.t('pdo_salesNet'), value: fcfa(context, sum(sales)), icon: Icons.payments_outlined),
            Kpi(
              id: 'pdo-topay',
              label: s.t('pdo_toPay'),
              value: fcfa(context, sum(sales.where((x) => x['status'] == 'due' || x['status'] == 'in_statement'))),
              icon: Icons.account_balance_wallet_outlined,
            ),
          ]),
        ListGroup(
          title: s.t('pdo_farm'),
          children: [
            CompactTile(icon: Icons.agriculture_outlined, title: '${p['farm_name'] ?? '—'}', subtitle: _cats(s, p['categories'])),
            CompactTile(
              key: const Key('pdo-map'),
              icon: Icons.place_outlined,
              title: '${p['locality'] ?? '—'}',
              subtitle: p['lat'] != null ? s.t('pdo_map') : null,
              onTap: p['lat'] != null && p['lng'] != null ? () => openMap(p['lat'] as num, p['lng'] as num) : null,
            ),
            if ('${p['practices'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.t('pdo_practices'), style: Theme.of(context).textTheme.labelLarge),
                  Text('${p['practices']}'),
                ]),
              ),
            if (!field)
              CompactTile(
                key: const Key('pdo-momo'),
                icon: Icons.smartphone,
                title: p['momo_operator'] != null ? '${'${p['momo_operator']}'.toUpperCase()} ${p['momo_number'] ?? ''}' : '—',
                subtitle: s.t('pdo_momo'),
                trailing: admin && status == 'verified'
                    ? TextButton(key: const Key('pdo-momo-edit'), onPressed: _busy ? null : () => _momo(p), child: Text(s.t('bm_edit')))
                    : null,
              ),
            CompactTile(
              icon: Icons.handshake_outlined,
              title: p['contract_version'] != null
                  ? s.t('pdo_contractOn', {'v': '${p['contract_version']}', 'd': dateTime(context, DateTime.tryParse('${p['contract_accepted_at'] ?? ''}'), time: false)})
                  : s.t('pdo_contractNo'),
            ),
            CompactTile(
              key: const Key('pdo-docs'),
              icon: Icons.folder_open_outlined,
              title: s.t('pd_title'),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => ProducerDocsStaffSheet(producerId: id, name: '${p['display_name'] ?? ''}'),
              ),
            ),
          ],
        ),
        if (photos.isNotEmpty || docs.isNotEmpty) ...[
          SectionTitle(s.t('pdo_files')),
          if (photos.isNotEmpty)
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => InkWell(
                  onTap: () => openDoc(context, photos[i]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.m),
                    child: Image.network(photos[i], width: 88, height: 88, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 88, child: Icon(Icons.broken_image_outlined))),
                  ),
                ),
              ),
            ),
          for (var i = 0; i < docs.length; i++)
            CompactTile(
              key: Key('pdo-file-$i'),
              icon: Icons.description_outlined,
              title: s.t('pdo_document', {'n': '${i + 1}'}),
              onTap: () => openProducerFile(context, id, docs[i]),
            ),
        ],
        if (p['visit_at'] != null)
          Card(
            key: const Key('pdo-visit'),
            color: toneColor(context, favorable ? Tone.ok : Tone.bad),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  s.t('pdo_visitDone', {'d': dateTime(context, DateTime.tryParse('${p['visit_at']}'), time: false), 'r': s.t(favorable ? 'pv_favorable' : 'pv_unfavorable')}),
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87),
                ),
                for (final g in grid)
                  Text(
                    '${g['ok'] == true ? '✓' : '✗'} ${criterionLabel(s, '${g['critere'] ?? ''}')}${'${g['note'] ?? ''}'.isEmpty ? '' : ' — ${g['note']}'}',
                    style: const TextStyle(color: Colors.black87),
                  ),
                if ('${p['visit_note'] ?? ''}'.isNotEmpty) Text('${p['visit_note']}', style: const TextStyle(color: Colors.black87)),
              ]),
            ),
          ),
        if (['submitted', 'visit_planned'].contains(status) && p['visit_at'] == null)
          ListGroup(
            title: s.t('pdo_visitTitle'),
            children: [
              CompactTile(
                key: const Key('pdo-plan'),
                icon: Icons.event_available_outlined,
                title: status == 'visit_planned' ? s.t('pdo_replan') : s.t('pdo_plan'),
                subtitle: techs.isEmpty ? s.t('pdo_noTech') : null,
                onTap: _busy || techs.isEmpty ? null : () => _plan(techs),
              ),
              if (status == 'visit_planned' && admin)
                CompactTile(
                  key: const Key('pdo-record'),
                  icon: Icons.fact_check_outlined,
                  title: s.t('pv_title'),
                  onTap: _busy ? null : _visit,
                ),
            ],
          ),
        if (admin && ['submitted', 'visit_planned', 'verified', 'suspended'].contains(status)) ...[
          SectionTitle(s.t('pdo_decision')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (status == 'visit_planned' && favorable)
              FilledButton(key: const Key('pdo-verify'), onPressed: _busy ? null : () => _decide('verified'), child: Text(s.t('pa_dec_verified'))),
            if (['submitted', 'visit_planned'].contains(status))
              OutlinedButton(onPressed: _busy ? null : () => _decide('rejected'), child: Text(s.t('pa_dec_rejected'))),
            if (status == 'verified')
              OutlinedButton(onPressed: _busy ? null : () => _decide('suspended'), child: Text(s.t('pa_dec_suspended'))),
            if (status == 'suspended')
              FilledButton(onPressed: _busy ? null : () => _decide('reinstated'), child: Text(s.t('pa_dec_reinstated'))),
          ]),
        ],
        if (status == 'verified') ProducerReputationStaff(producerId: id),
        if (!field && status == 'verified') QualityHistorySection(producerId: id),
        if (!field && status == 'verified')
          ListGroup(children: [
            CompactTile(
              key: const Key('pdo-gestion'),
              icon: Icons.insights_outlined,
              title: s.t('pdo_gestion'),
              subtitle: s.t('pdo_gestionHint'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text('${s.t('pmg_tab')} · ${p['display_name'] ?? ''}')),
                  body: ProducerGestionTab(products: const [], producerId: id),
                ),
              )),
            ),
          ]),
      ],
    );
  }
}

class _PlanSheet extends StatefulWidget {
  const _PlanSheet({required this.techs});
  final List<Map<String, dynamic>> techs;
  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  late String _tech = '${widget.techs.first['id']}';
  DateTime? _due;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now.add(const Duration(days: 1)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (t == null) return;
    setState(() => _due = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('pdo_plan'), style: Theme.of(context).textTheme.titleMedium),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _tech,
          decoration: InputDecoration(labelText: s.t('pdo_tech')),
          items: [for (final t in widget.techs) DropdownMenuItem(value: '${t['id']}', child: Text('${t['full_name'] ?? t['email'] ?? ''}'))],
          onChanged: (v) => setState(() => _tech = v ?? _tech),
        ),
        ListTile(
          key: const Key('pdo-plan-date'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(_due == null ? s.t('pdo_pickDate') : dateTime(context, _due)),
          onTap: _pick,
        ),
        TextField(controller: _note, maxLength: 1000, decoration: InputDecoration(labelText: s.t('pdo_planNote'))),
        FilledButton(
          key: const Key('pdo-plan-ok'),
          onPressed: _due == null
              ? null
              : () => Navigator.pop(context, {
                  'technician_id': _tech,
                  'due_at': _due!.toUtc().toIso8601String(),
                  if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                }),
          child: Text(s.t('pdo_planOk')),
        ),
      ]),
    );
  }
}

class _MomoSheet extends StatefulWidget {
  const _MomoSheet({required this.operator, required this.number});
  final String operator;
  final String number;
  @override
  State<_MomoSheet> createState() => _MomoSheetState();
}

class _MomoSheetState extends State<_MomoSheet> {
  late String _op = ['mtn', 'moov', 'celtiis'].contains(widget.operator) ? widget.operator : 'mtn';
  late final _num = TextEditingController(text: widget.number);
  @override
  void dispose() {
    _num.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('pdo_momo'), style: Theme.of(context).textTheme.titleMedium),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'mtn', label: Text('MTN MoMo')),
            ButtonSegment(value: 'moov', label: Text('Moov Money')),
            ButtonSegment(value: 'celtiis', label: Text('Celtiis Cash')),
          ],
          selected: {_op},
          onSelectionChanged: (v) => setState(() => _op = v.first),
        ),
        TextField(key: const Key('pdo-momo-number'), controller: _num, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: s.t('bm_phone'))),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('pdo-momo-save'),
          onPressed: () {
            if (_num.text.trim().length < 8) return;
            Navigator.pop(context, {'momo_operator': _op, 'momo_number': _num.text.trim()});
          },
          child: Text(s.t('save')),
        ),
      ]),
    );
  }
}

/// Compte rendu de visite (technicien sur place, ou administrateur) ; renvoie true si enregistré.
class ProducerVisitSheet extends StatefulWidget {
  const ProducerVisitSheet({super.key, required this.producerId});
  final String producerId;
  @override
  State<ProducerVisitSheet> createState() => _ProducerVisitSheetState();
}

class _ProducerVisitSheetState extends State<ProducerVisitSheet> {
  final _ok = List<bool>.filled(kVisitGrid.length, false);
  final _notes = [for (final _ in kVisitGrid) TextEditingController()];
  final _note = TextEditingController();
  String _result = 'favorable';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _notes) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('producerRecordVisit', {
        'producer_id': widget.producerId,
        'result': _result,
        'grid': [
          for (var i = 0; i < kVisitGrid.length; i++)
            {'critere': kVisitGrid[i], 'ok': _ok[i], if (_notes[i].text.trim().isNotEmpty) 'note': _notes[i].text.trim()},
        ],
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });
      if (!mounted) return;
      _snack(context, s.t('pv_saved'));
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
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
        children: [
          Text(s.t('pv_title'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (var i = 0; i < kVisitGrid.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
                child: Column(children: [
                  CheckboxListTile(
                    key: Key('pv-ok-$i'),
                    value: _ok[i],
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(s.t('pv_crit_$i')),
                    onChanged: (v) => setState(() => _ok[i] = v ?? false),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: TextField(controller: _notes[i], maxLength: 300, decoration: InputDecoration(labelText: s.t('pv_finding'), counterText: '')),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          Text(s.t('pv_opinion'), style: Theme.of(context).textTheme.labelLarge),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'favorable', label: Text(s.t('pv_favorable'))),
              ButtonSegment(value: 'defavorable', label: Text(s.t('pv_unfavorable'))),
            ],
            selected: {_result},
            onSelectionChanged: (v) => setState(() => _result = v.first),
          ),
          TextField(key: const Key('pv-note'), controller: _note, minLines: 2, maxLines: 6, maxLength: 2000, decoration: InputDecoration(labelText: s.t('pv_note'))),
          FilledButton(key: const Key('pv-save'), onPressed: _busy ? null : _save, child: Text(s.t('pv_save'))),
        ],
      ),
    );
  }
}

/// Réputation d'un producteur vérifié (équipe) : note des clients, avis (masquer avec un motif,
/// réafficher), note de l'administration, quota de parrainages du mois.
class ProducerReputationStaff extends StatefulWidget {
  const ProducerReputationStaff({super.key, required this.producerId});
  final String producerId;
  @override
  State<ProducerReputationStaff> createState() => _ProducerReputationStaffState();
}

class _ProducerReputationStaffState extends State<ProducerReputationStaff> {
  Map<String, dynamic>? _d;
  bool _busy = false;
  bool _started = false;
  int _rating = 0;
  final _rateNote = TextEditingController();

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
    _rateNote.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('producerReputationStaff', {'producer_id': widget.producerId}));
      if (mounted) setState(() => _d = r);
    } catch (_) {
      if (mounted) setState(() => _d = const {});
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _snack(context, done);
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _stars(int n, {double size = 16}) => Row(mainAxisSize: MainAxisSize.min, children: [
    for (var i = 1; i <= 5; i++) Icon(i <= n ? Icons.star : Icons.star_border, size: size, color: const Color(0xFFD4AF37)),
  ]);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d.isEmpty) return const SizedBox.shrink();
    final reviews = asInt(d['reviews']);
    final items = jsonList(d['items']);
    final history = jsonList(d['history']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('rep_title')),
      ListGroup(
        footer: [
          s.t('rep_sales', {'n': '${d['sales'] ?? 0}'}),
          if (d['admin_rating'] != null) s.t('rep_adminRating', {'n': '${d['admin_rating']}'}),
          s.t('rep_quota', {'left': '${d['left'] ?? 0}', 'q': '${d['quota'] ?? 0}'}),
        ].join(' · '),
        children: [
          CompactTile(
            key: const Key('rep-rating'),
            icon: Icons.star_outline,
            title: reviews > 0 ? s.t('rep_rating', {'r': (d['rating'] as num? ?? 0).toStringAsFixed(1), 'n': '$reviews'}) : s.t('rep_noRating'),
          ),
          if (items.isEmpty) CompactTile(icon: Icons.rate_review_outlined, title: s.t('rep_noReviews')),
          for (final r in items)
            Opacity(
              opacity: r['hidden'] == true ? 0.6 : 1,
              child: Padding(
                key: Key('rep-review-${r['id']}'),
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    _stars(asInt(r['rating'])),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${r['author'] ?? ''} · ${dateTime(context, DateTime.tryParse('${r['created_at'] ?? ''}'), time: false)}', overflow: TextOverflow.ellipsis)),
                    if (d['can_hide'] == true)
                      TextButton(
                        key: Key('rep-hide-${r['id']}'),
                        onPressed: _busy
                            ? null
                            : () async {
                                if (r['hidden'] == true) {
                                  await _run('producerReviewHide', {'review_id': r['id'], 'hidden': false}, s.t('rep_shown'));
                                  return;
                                }
                                final reason = await showDialog<String>(
                                  context: context,
                                  builder: (_) => ReasonDialog(title: s.t('rep_hide'), label: s.t('rep_hideReason'), keyPrefix: 'rep-hide'),
                                );
                                if (reason == null || reason.trim().length < 3 || !mounted) return;
                                await _run('producerReviewHide', {'review_id': r['id'], 'hidden': true, 'reason': reason.trim()}, s.t('rep_hidden'));
                              },
                        child: Text(r['hidden'] == true ? s.t('rep_show') : s.t('rep_hide')),
                      ),
                  ]),
                  Text('${r['comment'] ?? ''}'.isEmpty ? s.t('rep_noComment') : '${r['comment']}'),
                  if (r['hidden'] == true) Text(s.t('rep_hiddenBecause', {'r': '${r['hide_reason'] ?? ''}'}), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ]),
              ),
            ),
        ],
      ),
      if (d['can_rate'] == true)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.t('rep_rateTitle'), style: Theme.of(context).textTheme.titleSmall),
              Row(children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    key: Key('rep-star-$i'),
                    tooltip: '$i',
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(i <= _rating ? Icons.star : Icons.star_border, color: const Color(0xFFD4AF37)),
                  ),
              ]),
              TextField(key: const Key('rep-rate-note'), controller: _rateNote, maxLength: 500, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('rep_rateNote'))),
              FilledButton(
                key: const Key('rep-rate'),
                onPressed: _busy || _rating == 0 || _rateNote.text.trim().length < 3
                    ? null
                    : () async {
                        await _run('producerAdminRate', {'producer_id': widget.producerId, 'rating': _rating, 'note': _rateNote.text.trim()}, s.t('rep_rated'));
                        if (mounted) {
                          _rateNote.clear();
                          setState(() => _rating = 0);
                        }
                      },
                child: Text(s.t('rep_rate')),
              ),
            ]),
          ),
        ),
      if (history.isNotEmpty)
        ListGroup(
          title: s.t('rep_history'),
          children: [
            for (final h in history)
              CompactTile(
                icon: Icons.history,
                title: '${h['by'] ?? ''} — ${h['note'] ?? ''}',
                subtitle: '${'★' * asInt(h['rating'])} · ${dateTime(context, DateTime.tryParse('${h['created_at'] ?? ''}'), time: false)}',
              ),
          ],
        ),
    ]);
  }
}

/// Technicien terrain : visites de producteurs à faire (dossier utile, itinéraire, pièces, compte
/// rendu). Rien n'est montré s'il n'en a aucune.
class ProducerVisitsSection extends StatefulWidget {
  const ProducerVisitsSection({super.key});
  @override
  State<ProducerVisitsSection> createState() => _ProducerVisitsSectionState();
}

class _ProducerVisitsSectionState extends State<ProducerVisitsSection> {
  List<Map<String, dynamic>> _items = const [];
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
      final r = await AppScope.of(context).api.fn('producerVisitsForTechnician', {});
      if (mounted) setState(() => _items = r is List ? [for (final x in r) if (x is Map) Map<String, dynamic>.from(x)] : const []);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('pv_listTitle')),
      for (final p in _items)
        Card(
          key: Key('pv-item-${p['user_id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p['display_name'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
              Text([
                if ('${p['farm_name'] ?? ''}'.isNotEmpty) '${p['farm_name']}',
                '${p['locality'] ?? ''}',
                if (p['due_at'] != null) s.t('pv_due', {'d': dateTime(context, DateTime.tryParse('${p['due_at']}'))}),
              ].join(' · ')),
              if ((p['categories'] as List? ?? const []).isNotEmpty) Text(_cats(s, p['categories'])),
              if ('${p['practices'] ?? ''}'.isNotEmpty) Text(s.t('pv_practices', {'t': '${p['practices']}'})),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (p['lat'] != null && p['lng'] != null)
                  OutlinedButton.icon(onPressed: () => openMap(p['lat'] as num, p['lng'] as num), icon: const Icon(Icons.navigation_outlined), label: Text(s.t('pv_route'))),
                if (p['lat'] != null && p['lng'] != null)
                  RouteMapButton(lat: p['lat'], lng: p['lng'], label: '${p['farm_name'] ?? p['display_name'] ?? ''}'),
                for (final (i, u) in (p['documents'] as List? ?? const []).indexed)
                  TextButton(onPressed: () => openProducerFile(context, '${p['user_id']}', '$u'), child: Text(s.t('pdo_document', {'n': '${i + 1}'}))),
                for (final u in (p['photos'] as List? ?? const []))
                  IconButton(tooltip: s.t('pdo_files'), onPressed: () => openDoc(context, '$u'), icon: const Icon(Icons.photo_outlined)),
                FilledButton.icon(
                  key: Key('pv-report-${p['user_id']}'),
                  onPressed: () async {
                    final ok = await showModalBottomSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ProducerVisitSheet(producerId: '${p['user_id']}'),
                    );
                    if (ok == true) await _load();
                  },
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(s.t('pv_report')),
                ),
              ]),
            ]),
          ),
        ),
    ]);
  }
}
