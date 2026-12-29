// Urgence Abeille phase 2 dans l'application (0198–0199, propriétaire 16/12/2026) — mêmes fonctions
// et mêmes règles que le site :
// - fiche d'une alerte : rapport d'inspection et de mise en sécurité (liste standard sans réseau),
//   questionnaire, plan proposé (devis tiré de la grille), approbation ou refus motivé, plan rédigé
//   par l'équipe, étapes de la ruche de quarantaine ;
// - « Mes ruches de quarantaine » (détenteur) : demandes à accepter dans le délai, ruche prête,
//   scan du QR avec la position du téléphone, départ ;
// - ruches de quarantaine et grille de tarifs pour l'équipe (les réglages restent sur le site,
//   pour l'administrateur seulement).
// Tous les droits sont vérifiés par le serveur (fonctions bee_p2_*).
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/tracking.dart' show CourierTracker;
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

const _colony = ['position', 'taille', 'hauteur', 'situation', 'age'];

/// Code de ruche lu dans un QR (lien ou code seul).
String? hiveCodeFrom(String text) => RegExp(r'QR-[0-9A-Z]{4,8}').firstMatch(text.toUpperCase())?.group(0);

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Une question (texte, nombre, choix, oui/non) du questionnaire ou de la liste standard.
class P2Question extends StatelessWidget {
  const P2Question({super.key, required this.q, required this.value, required this.onChanged});
  final Map<String, dynamic> q;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final label = '${q['label']}${q['required'] == true ? ' *' : ''}';
    final type = q['type'];
    if (type == 'choice') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          key: Key('p2-q-${q['id']}'),
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final o in jsonList(q['options'])) DropdownMenuItem(value: '$o', child: Text('$o')),
          ],
          onChanged: (v) => v == null ? null : onChanged(v),
        ),
      );
    }
    if (type == 'yesno') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 4),
            SegmentedButton<String>(
              key: Key('p2-q-${q['id']}'),
              emptySelectionAllowed: true,
              segments: [
                ButtonSegment(value: 'oui', label: Text(s.t('p2_yes'))),
                ButtonSegment(value: 'non', label: Text(s.t('p2_no'))),
              ],
              selected: {?value},
              onSelectionChanged: (v) => v.isEmpty ? null : onChanged(v.first),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        key: Key('p2-q-${q['id']}'),
        initialValue: value,
        maxLength: 2000,
        keyboardType: type == 'number' ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        decoration: InputDecoration(labelText: label, counterText: ''),
        onChanged: onChanged,
      ),
    );
  }
}

bool _missing(List<dynamic> questions, Map<String, String> answers) => questions
    .map(jsonMap)
    .any((q) => q['required'] == true && (answers['${q['id']}'] ?? '').trim().isEmpty);

/// Partie « phase 2 » de la fiche d'une alerte (intervenant, approbateurs, équipe).
class BeePhase2Section extends StatefulWidget {
  const BeePhase2Section({
    super.key,
    required this.alertId,
    required this.status,
    required this.isResponder,
    required this.staff,
    this.onChanged,
  });
  final String alertId;
  final String status;
  final bool isResponder;
  final bool staff;
  final VoidCallback? onChanged;

  @override
  State<BeePhase2Section> createState() => _BeePhase2SectionState();
}

class _BeePhase2SectionState extends State<BeePhase2Section> {
  Map<String, dynamic>? _b;
  bool _started = false;
  bool _busy = false;
  bool _offline = false;
  bool _editing = false;
  final _colonyCtl = {for (final k in _colony) k: TextEditingController()};
  final _safety = TextEditingController();
  final _report = TextEditingController();
  final _note = TextEditingController();
  final _summary = TextEditingController();
  final Map<String, String> _std = {};
  final Map<String, String> _answers = {};
  final Map<String, TextEditingController> _qty = {};
  List<dynamic> _grid = const [];
  String _dispatch = 'same';
  bool _quarantine = false;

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
    for (final c in [..._colonyCtl.values, _safety, _report, _note, _summary, ..._qty.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final b = jsonMap(await AppScope.of(context).api.fn('beeP2Board', {'id': widget.alertId}));
      if (mounted) setState(() => _b = b);
    } catch (_) {
      // Fiche non concernée (droits, base pas encore à jour) : la section ne s'affiche pas.
      if (mounted) setState(() => _b = null);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body, String okKey) async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (!mounted) return;
      _snack(context, s.t(okKey));
      _editing = false;
      await _load();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditor(Map<String, dynamic>? base) async {
    try {
      final g = jsonList(await AppScope.of(context).api.fn('beeP2PriceItems', {}));
      if (!mounted) return;
      final items = {for (final i in jsonList(base?['items']).map(jsonMap)) '${i['code']}': '${i['qty']}'};
      setState(() {
        _grid = g.map(jsonMap).where((x) => x['active'] == true).toList();
        for (final x in _grid) {
          final code = '${jsonMap(x)['code']}';
          _qty.putIfAbsent(code, TextEditingController.new).text = items[code] ?? '';
        }
        _summary.text = '${base?['summary'] ?? ''}';
        _dispatch = '${base?['dispatch'] ?? 'same'}';
        _quarantine = base?['needs_quarantine'] == true;
        _editing = true;
      });
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Widget _inspection(S s, List<dynamic> checklist) {
    final ready = _colony.every((k) => _colonyCtl[k]!.text.trim().isNotEmpty) &&
        _report.text.trim().isNotEmpty &&
        (!_offline || !_missing(checklist, _std));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('p2_insp_title'), style: Theme.of(context).textTheme.titleSmall),
        Text(s.t('p2_insp_help'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        for (final k in _colony)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              key: Key('p2-c-$k'),
              controller: _colonyCtl[k],
              maxLength: 300,
              decoration: InputDecoration(labelText: '${s.t('p2_col_$k')} *', counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
          ),
        TextField(
          key: const Key('p2-safety'),
          controller: _safety,
          maxLines: 3,
          maxLength: 2000,
          decoration: InputDecoration(labelText: s.t('p2_insp_safety')),
        ),
        TextField(
          key: const Key('p2-report'),
          controller: _report,
          maxLines: 4,
          maxLength: 4000,
          decoration: InputDecoration(labelText: '${s.t('p2_insp_report')} *'),
          onChanged: (_) => setState(() {}),
        ),
        if (checklist.isNotEmpty)
          SwitchListTile(
            key: const Key('p2-offline'),
            contentPadding: EdgeInsets.zero,
            value: _offline,
            title: Text(s.t('p2_insp_offline')),
            onChanged: (v) => setState(() => _offline = v),
          ),
        if (_offline)
          for (final q in checklist.map(jsonMap))
            P2Question(q: q, value: _std['${q['id']}'], onChanged: (v) => setState(() => _std['${q['id']}'] = v)),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('p2-insp-send'),
            onPressed: !ready || _busy
                ? null
                : () => _run('beeP2InspectionSubmit', {
                      'id': widget.alertId,
                      'colony': {for (final k in _colony) k: _colonyCtl[k]!.text.trim()},
                      if (_safety.text.trim().isNotEmpty) 'safety': _safety.text.trim(),
                      'report': _report.text.trim(),
                      if (_offline) 'standard': _std,
                    }, 'p2_insp_sent'),
            child: Text(s.t('p2_insp_send')),
          ),
        ),
      ],
    );
  }

  Widget _questions(S s, Map<String, dynamic> insp) {
    final questions = jsonList(insp['questions']);
    if (questions.isEmpty) return Text(s.t('p2_q_preparing'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t(insp['questions_source'] == 'ai' ? 'p2_q_ai' : 'p2_q_std'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final q in questions.map(jsonMap))
          P2Question(q: q, value: _answers['${q['id']}'], onChanged: (v) => setState(() => _answers['${q['id']}'] = v)),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('p2-answers-send'),
            onPressed: _busy || _missing(questions, _answers)
                ? null
                : () => _run('beeP2AnswersSubmit', {'id': widget.alertId, 'answers': _answers}, 'p2_q_sent'),
            child: Text(s.t('p2_q_send')),
          ),
        ),
      ],
    );
  }

  Widget _plan(S s, Map<String, dynamic> p) {
    final t = Theme.of(context).textTheme;
    String join(List<dynamic> l, List<String> keys) =>
        l.map(jsonMap).map((x) => keys.map((k) => x[k]).where((v) => v != null && '$v'.isNotEmpty).join(' — ')).join('\n');
    final approvals = jsonList(p['approvals']).map(jsonMap).where((x) => x['decision'] == 'approve').length;
    return Card(
      key: const Key('p2-plan'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 8, children: [
              Text(s.t('p2_plan_version', {'n': '${p['version']}'}), style: t.titleSmall),
              Chip(label: Text(s.t('p2_plan_st_${p['status']}'))),
              Chip(label: Text(s.t('p2_plan_src_${p['source']}'))),
            ]),
            Text('${p['summary']}'),
            const SizedBox(height: 4),
            Text(s.t('p2_disp_${p['dispatch']}') + (p['needs_quarantine'] == true ? ' · ${s.t('p2_plan_quar')}' : ''),
                style: t.bodySmall),
            if (jsonList(p['tasks']).isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(s.t('p2_plan_tasks'), style: t.labelMedium),
              Text(join(jsonList(p['tasks']), ['task', 'who'])),
            ],
            if (p['total_xof'] != null) ...[
              const SizedBox(height: 6),
              Text(s.t('p2_plan_quote'), style: t.labelMedium),
              for (final i in jsonList(p['items']).map(jsonMap))
                Text('${i['label']} — ${i['qty']} ${i['unit']} : ${fcfa(context, asInt(i['total_xof']))}'),
              Text(s.t('p2_plan_total', {'amount': fcfa(context, asInt(p['total_xof']))}), style: t.titleSmall),
              if (p['pay_required'] == true)
                Text(p['paid_at'] != null ? s.t('p2_plan_paid') : s.t('p2_plan_topay'), style: t.bodySmall),
            ],
            if (p['status'] == 'proposed')
              Text(
                s.t('p2_plan_approvals', {'done': '$approvals', 'needed': '${p['required_approvals']}'}) +
                    (p['required_approvals'] == 2 ? ' · ${s.t('p2_plan_admin')}' : ''),
                style: t.bodySmall,
              ),
            if (p['decision_note'] != null) Text('${p['decision_note']}', style: t.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _editor(S s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('p2-summary'),
          controller: _summary,
          maxLines: 3,
          maxLength: 2000,
          decoration: InputDecoration(labelText: s.t('p2_plan_summary')),
          onChanged: (_) => setState(() {}),
        ),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'same', label: Text(s.t('p2_disp_same'))),
            ButtonSegment(value: 'new', label: Text(s.t('p2_disp_new'))),
          ],
          selected: {_dispatch},
          onSelectionChanged: (v) => setState(() => _dispatch = v.first),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _quarantine,
          title: Text(s.t('p2_plan_quar')),
          onChanged: (v) => setState(() => _quarantine = v),
        ),
        if (_grid.isEmpty) Text(s.t('p2_plan_nogrid')),
        for (final g in _grid.map(jsonMap))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(child: Text('${g['label']} (${fcfa(context, asInt(g['price_xof']))} / ${g['unit']})')),
              SizedBox(
                width: 90,
                child: TextField(
                  key: Key('p2-qty-${g['code']}'),
                  controller: _qty['${g['code']}'],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: s.t('p2_qty')),
                ),
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('p2-plan-save'),
            onPressed: _busy || _summary.text.trim().isEmpty
                ? null
                : () => _run('beeP2PlanSave', {
                      'id': widget.alertId,
                      'summary': _summary.text.trim(),
                      'dispatch': _dispatch,
                      'needs_quarantine': _quarantine,
                      'tasks': const [],
                      'materials': const [],
                      'people': const [],
                      'schedule': const [],
                      'items': [
                        for (final e in _qty.entries)
                          if ((double.tryParse(e.value.text.replaceAll(',', '.')) ?? 0) > 0)
                            {'code': e.key, 'qty': double.parse(e.value.text.replaceAll(',', '.'))},
                      ],
                    }, 'p2_plan_saved'),
            child: Text(s.t('p2_plan_save')),
          ),
        ),
      ],
    );
  }

  Widget _quarantineBlock(S s, Map<String, dynamic> b) {
    final q = b['quarantine'] == null ? null : jsonMap(b['quarantine']);
    final t = Theme.of(context).textTheme;
    final canStep = widget.isResponder || widget.staff;
    return Card(
      key: const Key('p2-quarantine'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('p2_quar_title'), style: t.titleSmall),
            if (q == null)
              Text(s.t('p2_quar_searching'))
            else ...[
              Text('${q['hive']} · ${s.t('p2_owner_${q['owner_kind']}')}'
                  '${q['battery_pct'] != null ? ' · ${s.t('p2_battery', {'pct': '${q['battery_pct']}'})}' : ''}'),
              for (final k in ['reserved_at', 'departed_at', 'brought_at', 'colony_in_at', 'collect_planned_at', 'collected_at'])
                if (q[k] != null) Text('${s.t('p2_step_$k')} : ${dateTime(context, DateTime.tryParse('${q[k]}'))}', style: t.bodySmall),
              if (q['outcome'] != null) Text(s.t('p2_out_${q['outcome']}'), style: t.bodySmall),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (canStep && q['brought_at'] == null)
                  OutlinedButton(
                    key: const Key('p2-brought'),
                    onPressed: _busy ? null : () => _run('beeP2QuarantineStep', {'id': widget.alertId, 'step': 'apportee'}, 'p2_step_done'),
                    child: Text(s.t('p2_quar_brought')),
                  ),
                if (canStep && q['colony_in_at'] == null)
                  FilledButton(
                    key: const Key('p2-colony'),
                    onPressed: _busy ? null : () => _run('beeP2QuarantineStep', {'id': widget.alertId, 'step': 'colonie'}, 'p2_step_done'),
                    child: Text(s.t('p2_quar_colony')),
                  ),
              ]),
              if (widget.staff && q['colony_in_at'] != null && q['collected_at'] == null)
                Text(s.t('p2_quar_manual'), style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _decide(String decision) async {
    final s = S.of(context);
    if (decision == 'reject' && _note.text.trim().isEmpty) {
      _snack(context, s.t('p2_reject_note'));
      return;
    }
    final plan = jsonList(_b?['plans']).map(jsonMap).firstWhere((p) => p['status'] == 'proposed');
    await _run('beeP2PlanDecide', {
      'plan_id': plan['id'],
      'decision': decision,
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
    }, decision == 'approve' ? 'p2_decided' : 'p2_rejected');
    _note.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _b;
    if (b == null) return const SizedBox.shrink();
    final phase = b['phase'] as String?;
    final enabled = b['enabled'] == true;
    final canApprove = b['can_approve'] == true;
    final checklist = jsonList(b['checklist']);
    final plans = jsonList(b['plans']).map(jsonMap).toList();
    final live = plans.where((p) => p['status'] == 'proposed' || p['status'] == 'approved').firstOrNull;
    final insp = b['inspection'] == null ? null : jsonMap(b['inspection']);
    final showInspection = widget.isResponder && widget.status == 'sur_place' && (phase == null || phase == 'inspection') && enabled;
    if (phase == null && !showInspection) return const SizedBox.shrink();
    return Column(
      key: const Key('p2-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(s.t('p2_title')),
        if (phase != null) Text(s.t('p2_phase_$phase'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        if (showInspection) _inspection(s, checklist),
        if (insp != null && phase != 'questions')
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(s.t('p2_insp_view')),
            children: [
              for (final k in _colony)
                ListTile(dense: true, title: Text(s.t('p2_col_$k')), subtitle: Text('${jsonMap(insp['colony'])[k] ?? ''}')),
              ListTile(dense: true, title: Text(s.t('p2_insp_report')), subtitle: Text('${insp['report'] ?? ''}')),
            ],
          ),
        if (phase == 'questions' && widget.isResponder && insp != null) _questions(s, insp),
        if (phase == 'questions' && !widget.isResponder) Text(s.t('p2_q_waiting')),
        if (live != null) _plan(s, live),
        if (canApprove && phase == 'plan' && live == null) Text(s.t('p2_plan_none')),
        if (canApprove && ['questions', 'plan', 'approbation'].contains(phase))
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              key: const Key('p2-regen'),
              onPressed: _busy ? null : () => _run('beeP2PlanGenerate', {'id': widget.alertId}, 'p2_regen_done'),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(s.t(phase == 'questions' ? 'p2_q_regen' : 'p2_plan_regen')),
            ),
            if (phase != 'questions')
              OutlinedButton(
                key: const Key('p2-edit'),
                onPressed: _busy ? null : () => _editing ? setState(() => _editing = false) : _openEditor(live),
                child: Text(s.t('p2_plan_edit')),
              ),
          ]),
        if (_editing && canApprove) _editor(s),
        if (canApprove && live?['status'] == 'proposed') ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('p2-note'),
            controller: _note,
            maxLength: 1000,
            decoration: InputDecoration(labelText: s.t('p2_note')),
          ),
          Wrap(spacing: 8, children: [
            FilledButton(key: const Key('p2-approve'), onPressed: _busy ? null : () => _decide('approve'), child: Text(s.t('p2_approve'))),
            OutlinedButton(key: const Key('p2-reject'), onPressed: _busy ? null : () => _decide('reject'), child: Text(s.t('p2_reject'))),
          ]),
        ],
        if (phase == 'intervention' && live?['needs_quarantine'] == true) _quarantineBlock(s, b),
      ],
    );
  }
}

/// « Mes ruches de quarantaine » : ruches du détenteur, demandes, dossiers en cours, scan.
class QuarantineHivesScreen extends StatefulWidget {
  const QuarantineHivesScreen({super.key, this.qr, this.position});

  /// Code lu par le scanner de l'application (lien /urgences/ruches?qr=…).
  final String? qr;

  /// Position du téléphone (remplaçable dans les essais).
  final Future<({double lat, double lng})?> Function()? position;

  @override
  State<QuarantineHivesScreen> createState() => _QuarantineHivesScreenState();
}

class _QuarantineHivesScreenState extends State<QuarantineHivesScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  Timer? _tick;
  final _code = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
    final qr = widget.qr == null ? null : hiveCodeFrom(widget.qr!);
    if (qr != null) unawaited(Future<void>.microtask(() => _scan(qr)));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('beeP2MyHives', {}));
      if (!mounted) return;
      setState(() => (_d = d, _error = null));
      // Compte à rebours seulement pendant qu'une demande avec délai attend une réponse.
      final waiting = jsonList(d['requests']).map(jsonMap).any((r) => r['status'] == 'pending' && r['deadline_at'] != null);
      if (waiting && _tick == null) {
        _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
      } else if (!waiting) {
        _tick?.cancel();
        _tick = null;
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<({double lat, double lng})?> _here() async {
    if (widget.position != null) return widget.position!();
    final p = await CourierTracker.currentPosition();
    return p == null ? null : (lat: p.latitude, lng: p.longitude);
  }

  Future<void> _run(String fn, Map<String, dynamic> body, String Function(Map<String, dynamic>) ok) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fn, body));
      if (!mounted) return;
      _snack(context, ok(r));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan(String text) async {
    final s = S.of(context);
    final code = hiveCodeFrom(text);
    if (code == null) {
      _snack(context, s.t('p2_bad_qr'));
      return;
    }
    final pos = await _here();
    if (!mounted) return;
    if (pos == null) {
      _snack(context, s.t('p2_no_gps'));
      return;
    }
    await _run('beeP2HiveScan', {'code': code, 'lat': pos.lat, 'lng': pos.lng},
        (r) => s.t('p2_scan_${r['action'] ?? 'vue'}', {'hive': '${r['hive'] ?? code}'}));
  }

  String _left(Object? deadline) {
    final d = DateTime.tryParse('${deadline ?? ''}');
    if (d == null) return '';
    final sec = d.difference(DateTime.now()).inSeconds.clamp(0, 1 << 30);
    return S.of(context).t('p2_left', {'min': '${sec ~/ 60}', 'sec': '${sec % 60}'.padLeft(2, '0')});
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    final me = AppScope.of(context).auth.userId;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('p2_my_title'))),
      body: d == null
          ? Center(child: _error != null ? ErrorState(_error!, onRetry: _load) : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(s.t('p2_my_help'), style: t.bodySmall),
                  for (final r in jsonList(d['requests']).map(jsonMap).where((r) => r['status'] == 'pending'))
                    Card(
                      key: Key('p2-req-${r['id']}'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.t('p2_my_request'), style: t.titleSmall),
                          Text('${jsonMap(r['alert'])['code'] ?? ''} · ${s.t('p2_km', {'km': '${r['site_km']}'})}'),
                          if (r['deadline_at'] != null) Text(_left(r['deadline_at']), style: t.bodySmall),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, children: [
                            FilledButton(
                              key: const Key('p2-accept'),
                              onPressed: _busy ? null : () => _run('beeP2QuarantineAnswer', {'request_id': r['id'], 'accept': true}, (_) => s.t('p2_accepted')),
                              child: Text(s.t('p2_accept')),
                            ),
                            OutlinedButton(
                              key: const Key('p2-refuse'),
                              onPressed: _busy ? null : () => _run('beeP2QuarantineAnswer', {'request_id': r['id'], 'accept': false}, (_) => s.t('p2_refused')),
                              child: Text(s.t('p2_refuse')),
                            ),
                          ]),
                        ]),
                      ),
                    ),
                  for (final q in jsonList(d['active']).map(jsonMap))
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${jsonMap(q['alert'])['code'] ?? ''} ${jsonMap(q['alert'])['city'] ?? ''}', style: t.titleSmall),
                          if (q['collect_planned_at'] != null) Text(s.t('p2_collect', {'date': dateTime(context, DateTime.tryParse('${q['collect_planned_at']}'))})),
                          if (q['departed_at'] == null && q['brought_at'] == null)
                            FilledButton(
                              key: const Key('p2-depart'),
                              onPressed: _busy ? null : () => _run('beeP2QuarantineStep', {'id': q['alert_id'], 'step': 'depart'}, (_) => s.t('p2_step_done')),
                              child: Text(s.t('p2_depart')),
                            ),
                          if (q['brought_at'] == null) Text(s.t('p2_arrive_help'), style: t.bodySmall),
                        ]),
                      ),
                    ),
                  SectionTitle(s.t('p2_scan_title')),
                  Text(s.t('p2_scan_help'), style: t.bodySmall),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        key: const Key('p2-code'),
                        controller: _code,
                        decoration: InputDecoration(labelText: s.t('p2_code')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(key: const Key('p2-scan'), onPressed: _busy ? null : () => _scan(_code.text), child: Text(s.t('p2_scan_ok'))),
                  ]),
                  TextButton.icon(
                    onPressed: () => context.push('/scanner'),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(s.t('p2_open_scanner')),
                  ),
                  SectionTitle(s.t('p2_my_hives')),
                  if (jsonList(d['hives']).isEmpty) Text(s.t('p2_my_none')),
                  for (final h in jsonList(d['hives']).map(jsonMap))
                    Card(
                      key: Key('p2-hive-${h['code']}'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${h['code']} · ${s.t('p2_hst_${h['status']}')} · ${s.t('p2_acq_${h['acquisition']}')}', style: t.titleSmall),
                          Text(
                            '${h['battery_pct'] != null ? s.t('p2_battery', {'pct': '${h['battery_pct']}'}) : s.t('p2_no_battery')}'
                            ' · '
                            '${h['last_signal_at'] != null ? s.t('p2_signal', {'date': dateTime(context, DateTime.tryParse('${h['last_signal_at']}'))}) : s.t('p2_no_signal')}',
                            style: t.bodySmall,
                          ),
                          if (h['pending_holder_id'] != null && h['pending_holder_id'] == me)
                            Text(s.t('p2_incoming'))
                          else if (h['pending_holder_id'] != null)
                            Text(s.t('p2_handover'))
                          else if (h['holder_confirmed_at'] == null)
                            Text(s.t('p2_confirm'))
                          else
                            SwitchListTile(
                              key: Key('p2-ready-${h['code']}'),
                              contentPadding: EdgeInsets.zero,
                              title: Text(s.t('p2_ready')),
                              value: h['ready'] == true,
                              onChanged: _busy || h['status'] != 'available'
                                  ? null
                                  : (v) => _run('beeP2HiveReady', {'hive_id': h['id'], 'ready': v}, (_) => s.t('bs_saved')),
                            ),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Équipe : ruches de quarantaine (état, attribution, changement de détenteur) et grille de tarifs.
class StaffQuarantineScreen extends StatefulWidget {
  const StaffQuarantineScreen({super.key});
  @override
  State<StaffQuarantineScreen> createState() => _StaffQuarantineScreenState();
}

class _StaffQuarantineScreenState extends State<StaffQuarantineScreen> {
  Map<String, dynamic>? _hives;
  List<dynamic> _grid = const [];
  List<dynamic> _people = const [];
  Object? _error;
  bool _started = false;
  bool _busy = false;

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
      final h = jsonMap(await api.fn('beeP2Hives', {}));
      final g = jsonList(await api.fn('beeP2PriceItems', {}));
      final st = jsonMap(await api.fn('beeP2Settings', {}));
      if (mounted) setState(() => (_hives = h, _grid = g, _people = jsonList(st['people']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _transfer(Map<String, dynamic> h) async {
    final s = S.of(context);
    final to = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(s.t('p2_transfer')),
        children: [
          for (final p in _people.map(jsonMap).where((p) => p['user_id'] != h['holder_id']))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, '${p['user_id']}'),
              child: Text('${p['full_name'] ?? p['code']}'),
            ),
        ],
      ),
    );
    if (to == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('beeP2HiveTransfer', {'hive_id': h['id'], 'new_holder_id': to});
      if (mounted) _snack(context, s.t('p2_transfer_started'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final h = _hives;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('p2_staff_title'))),
      body: h == null
          ? Center(child: _error != null ? ErrorState(_error!, onRetry: _load) : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(s.t('p2_staff_help'), style: t.bodySmall),
                  TextButton.icon(
                    onPressed: () => launchUrl(Uri.parse('https://corabeille.com/admin/urgences'), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(s.t('p2_open_site')),
                  ),
                  SectionTitle(s.t('p2_staff_hives')),
                  if (jsonList(h['hives']).isEmpty) Text(s.t('p2_staff_none')),
                  for (final x in jsonList(h['hives']).map(jsonMap))
                    Card(
                      key: Key('p2-shive-${x['code']}'),
                      child: ListTile(
                        title: Text('${x['code']} · ${s.t('p2_hst_${x['status']}')} · ${s.t('p2_acq_${x['acquisition']}')}'),
                        subtitle: Text(
                          '${s.t('p2_holder', {'name': '${x['holder_name'] ?? '—'}'})}'
                          '${x['holder_confirmed_at'] == null ? ' · ${s.t('p2_unconfirmed')}' : ''}'
                          ' · ${x['battery_pct'] != null ? s.t('p2_battery', {'pct': '${x['battery_pct']}'}) : s.t('p2_no_battery')}',
                        ),
                        trailing: ['available', 'retired'].contains(x['status']) && x['pending_holder_id'] == null
                            ? IconButton(
                                tooltip: s.t('p2_transfer'),
                                onPressed: _busy ? null : () => _transfer(x),
                                icon: const Icon(Icons.swap_horiz),
                              )
                            : null,
                      ),
                    ),
                  SectionTitle(s.t('p2_grid')),
                  if (_grid.isEmpty) Text(s.t('p2_grid_empty')),
                  for (final g in _grid.map(jsonMap))
                    ListTile(
                      dense: true,
                      title: Text('${g['label']}'),
                      subtitle: Text('${g['code']} · ${g['unit']}${g['active'] == true ? '' : ' · ${s.t('p2_inactive')}'}'),
                      trailing: Text(fcfa(context, asInt(g['price_xof']))),
                    ),
                ],
              ),
            ),
    );
  }
}
