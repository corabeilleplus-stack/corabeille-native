// Vérifications de la vente directe côté équipe (14/12/2026, plan unifié lot 3) : mêmes
// fonctions que l'onglet Vérifications de /admin/producteurs (directBoard) — preuves de mise en
// vente à valider (directProofReview), rapports d'analyse à valider (directAnalysisReview),
// échantillon analysé par CORABEILLE (directAnalysisAdd avec producer_id), notes des clients,
// visites surprises (directSpotPlan, directSpotRecord). Les droits viennent du serveur
// (can_review_proofs, can_review_analyses, can_plan, technicien de la visite ou administration).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/doc_view.dart';
import '../ui/reason_dialog.dart';
import '../theme.dart';

String _day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class DirectChecksTab extends StatefulWidget {
  const DirectChecksTab({super.key, required this.board});
  final Map<String, dynamic> board;
  @override
  State<DirectChecksTab> createState() => _DirectChecksTabState();
}

class _DirectChecksTabState extends State<DirectChecksTab> {
  Map<String, dynamic>? _b;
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
      final r = jsonMap(await AppScope.of(context).api.fn('directBoard', {}));
      if (mounted) setState(() => _b = r);
    } catch (_) {
      if (mounted) setState(() => _b = const {'ready': false});
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String fn, String id, bool approve) async {
    final s = S.of(context);
    if (approve) {
      await _run(fn, {'id': id, 'decision': 'approved'}, s.t('pdc_decided'));
      return;
    }
    final note = await showDialog<String>(context: context, builder: (_) => ReasonDialog(title: s.t('pdc_reject'), keyPrefix: 'pdc-reject'));
    if (note == null || note.trim().isEmpty || !mounted) return;
    await _run(fn, {'id': id, 'decision': 'rejected', 'note': note.trim()}, s.t('pdc_decided'));
  }

  Widget _decideRow(S s, String fn, String id) => Wrap(spacing: 8, children: [
    FilledButton(key: Key('pdc-ok-$id'), onPressed: _busy ? null : () => _decide(fn, id, true), child: Text(s.t('pdc_approve'))),
    OutlinedButton(key: Key('pdc-no-$id'), onPressed: _busy ? null : () => _decide(fn, id, false), child: Text(s.t('pdc_reject'))),
  ]);

  Future<void> _sample(List<Map<String, dynamic>> producers) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PickSheet(title: s.t('pdc_sampleTitle'), producers: producers, results: const ['conforme', 'non_conforme'], resultPrefix: 'pdc_r_'),
    );
    if (v == null || !mounted) return;
    await _run('directAnalysisAdd', {'producer_id': v['producer_id'], 'analysed_at': v['date'], 'result': v['result']}, s.t('pdc_sampleSaved'));
  }

  Future<void> _plan(List<Map<String, dynamic>> producers) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PickSheet(title: s.t('pdc_spotPlan'), producers: producers, techs: jsonList(widget.board['technicians']), future: true),
    );
    if (v == null || !mounted) return;
    await _run('directSpotPlan', {'producer_id': v['producer_id'], 'technician': v['technician'], 'date': v['date']}, s.t('pdc_spotPlanned'));
  }

  Future<void> _record(Map<String, dynamic> spot) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => const _SpotSheet());
    if (v == null || !mounted) return;
    await _run('directSpotRecord', {'id': spot['id'], ...v}, s.t('pdc_spotSaved'));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _b;
    if (b == null) return const Center(child: CircularProgressIndicator());
    if (b['ready'] != true) return ListView(children: [EmptyState(s.t('pdc_notReady'))]);
    final profiles = jsonList(widget.board['profiles']);
    final nameOf = {for (final p in profiles) '${p['user_id']}': '${p['display_name'] ?? '—'}'};
    final productOf = {for (final p in jsonList(widget.board['products'])) '${p['id']}': '${p['name'] ?? ''}'};
    final verified = profiles.where((p) => p['status'] == 'verified' || p['status'] == 'suspended').toList();
    final ratings = jsonMap(b['ratings']);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
        children: [
          if (b['can_review_proofs'] == true) ...[
            SectionTitle(s.t('pdc_proofs')),
            if (jsonList(b['proofs']).isEmpty) Text(s.t('pdc_none')),
            for (final p in jsonList(b['proofs']))
              Card(
                key: Key('pdc-proof-${p['id']}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${productOf['${p['product_id']}'] ?? p['product_id']} · ${nameOf['${p['producer_id']}'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final u in [...(p['photo_urls'] as List? ?? const []), ?p['lot_url']])
                        InkWell(
                          onTap: () => openDoc(context, '$u'),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(Radii.s),
                            child: Image.network('$u', width: 72, height: 72, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 72, height: 72, child: Icon(Icons.broken_image_outlined))),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 6),
                    _decideRow(s, 'directProofReview', '${p['id']}'),
                  ]),
                ),
              ),
          ],
          SectionTitle(s.t('pdc_analyses')),
          for (final a in jsonList(b['analyses']))
            Card(
              key: Key('pdc-analysis-${a['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    '${nameOf['${a['producer_id']}'] ?? ''} · ${s.t('pdc_r_${a['result'] ?? 'conforme'}')} · ${dateTime(context, DateTime.tryParse('${a['analysed_at'] ?? ''}'), time: false)}',
                  ),
                  if ('${a['url'] ?? ''}'.startsWith('https://'))
                    TextButton.icon(onPressed: () => openDoc(context, '${a['url']}'), icon: const Icon(Icons.description_outlined), label: Text(s.t('pdc_view'))),
                  if (b['can_review_analyses'] == true && a['status'] == 'pending') _decideRow(s, 'directAnalysisReview', '${a['id']}'),
                ]),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('pdc-sample'),
              onPressed: _busy || verified.isEmpty ? null : () => _sample(verified),
              icon: const Icon(Icons.science_outlined),
              label: Text(s.t('pdc_sampleTitle')),
            ),
          ),
          SectionTitle(s.t('pdc_ratings')),
          ListGroup(children: [
            for (final p in verified)
              CompactTile(
                icon: Icons.star_outline,
                title: nameOf['${p['user_id']}'] ?? '—',
                subtitle: ratings['${p['user_id']}'] is Map
                    ? s.t('pdc_rating', {'a': '${jsonMap(ratings['${p['user_id']}'])['average']}', 'n': '${jsonMap(ratings['${p['user_id']}'])['count']}'})
                    : s.t('pdc_noRating'),
              ),
          ]),
          SectionTitle(s.t('pdc_spots')),
          if (b['can_plan'] == true)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('pdc-plan'),
                onPressed: _busy || verified.isEmpty ? null : () => _plan(verified),
                icon: const Icon(Icons.event_available_outlined),
                label: Text(s.t('pdc_spotPlan')),
              ),
            ),
          for (final sp in jsonList(b['spots']))
            CompactTile(
              key: Key('pdc-spot-${sp['id']}'),
              icon: sp['done_at'] != null ? Icons.task_alt : Icons.schedule,
              title: '${nameOf['${sp['producer_id']}'] ?? ''} · ${dateTime(context, DateTime.tryParse('${sp['planned_for'] ?? ''}'), time: false)}',
              subtitle: sp['done_at'] != null ? s.t('pv_${sp['result'] == 'favorable' ? 'favorable' : 'unfavorable'}') : s.t('pdc_spotTodo'),
              trailing: sp['done_at'] == null && (sp['technician'] == b['me'] || b['is_admin'] == true)
                  ? TextButton(key: Key('pdc-record-${sp['id']}'), onPressed: _busy ? null : () => _record(sp), child: Text(s.t('pdc_spotRecord')))
                  : null,
            ),
        ],
      ),
    );
  }
}

class _PickSheet extends StatefulWidget {
  const _PickSheet({required this.title, required this.producers, this.techs = const [], this.results = const [], this.resultPrefix = '', this.future = false});
  final String title;
  final List<Map<String, dynamic>> producers;
  final List<Map<String, dynamic>> techs;
  final List<String> results;
  final String resultPrefix;
  final bool future;
  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  String? _producer;
  String? _tech;
  String? _result;
  DateTime? _date;

  @override
  void initState() {
    super.initState();
    _tech = widget.techs.isEmpty ? null : '${widget.techs.first['id']}';
    _result = widget.results.isEmpty ? null : widget.results.first;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = _producer != null && _date != null && (widget.techs.isEmpty || _tech != null);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
        DropdownButtonFormField<String>(
          key: const Key('pdc-pick-producer'),
          isExpanded: true,
          initialValue: _producer,
          decoration: InputDecoration(labelText: s.t('pst_producer')),
          items: [for (final p in widget.producers) DropdownMenuItem(value: '${p['user_id']}', child: Text('${p['display_name'] ?? '—'}'))],
          onChanged: (v) => setState(() => _producer = v),
        ),
        if (widget.techs.isNotEmpty)
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _tech,
            decoration: InputDecoration(labelText: s.t('pdo_tech')),
            items: [for (final t in widget.techs) DropdownMenuItem(value: '${t['id']}', child: Text('${t['full_name'] ?? t['email'] ?? ''}'))],
            onChanged: (v) => setState(() => _tech = v),
          ),
        if (widget.results.isNotEmpty)
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _result,
            decoration: InputDecoration(labelText: s.t('pdc_result')),
            items: [for (final r in widget.results) DropdownMenuItem(value: r, child: Text(s.t('${widget.resultPrefix}$r')))],
            onChanged: (v) => setState(() => _result = v),
          ),
        ListTile(
          key: const Key('pdc-pick-date'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(_date == null ? s.t('pdc_pickDate') : dateTime(context, _date, time: false)),
          onTap: () async {
            final now = DateTime.now();
            final d = await showDatePicker(
              context: context,
              firstDate: widget.future ? now : now.subtract(const Duration(days: 365 * 3)),
              lastDate: widget.future ? now.add(const Duration(days: 365)) : now,
              initialDate: now,
            );
            if (d != null) setState(() => _date = d);
          },
        ),
        FilledButton(
          key: const Key('pdc-pick-ok'),
          onPressed: ok ? () => Navigator.pop(context, {'producer_id': _producer, 'technician': ?_tech, 'result': ?_result, 'date': _day(_date!)}) : null,
          child: Text(s.t('save')),
        ),
      ]),
    );
  }
}

class _SpotSheet extends StatefulWidget {
  const _SpotSheet();
  @override
  State<_SpotSheet> createState() => _SpotSheetState();
}

class _SpotSheetState extends State<_SpotSheet> {
  String _result = 'favorable';
  final _note = TextEditingController();
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = _result == 'favorable' || _note.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('pdc_spotRecord'), style: Theme.of(context).textTheme.titleMedium),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'favorable', label: Text(s.t('pv_favorable'))),
            ButtonSegment(value: 'defavorable', label: Text(s.t('pv_unfavorable'))),
          ],
          selected: {_result},
          onSelectionChanged: (v) => setState(() => _result = v.first),
        ),
        TextField(key: const Key('pdc-spot-note'), controller: _note, maxLength: 2000, minLines: 2, maxLines: 6, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('pdc_spotNote'))),
        FilledButton(
          key: const Key('pdc-spot-ok'),
          onPressed: ok ? () => Navigator.pop(context, {'result': _result, if (_note.text.trim().isNotEmpty) 'note': _note.text.trim()}) : null,
          child: Text(s.t('save')),
        ),
      ]),
    );
  }
}
