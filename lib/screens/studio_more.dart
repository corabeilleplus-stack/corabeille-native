// Studio des directs, suite (propriétaire, 10/12/2026 : « tout ce qui est sur le site doit être
// dans l'application native, sans redirection »). Mêmes fonctions et mêmes règles que le site
// (/admin/studio) ; le serveur refait chaque contrôle (équipe des directs, ls_can_manage) :
// - Programmes de directs par catégorie de producteurs : programsBoard, programSave,
//   programPublish (invitations + annonce aux membres), programCancel, branchSave (filières),
//   programSlotsSave (ordre de passage), programSlotCurrent (producteur en cours).
// - Un direct : modification complète (studioSave avec id ; les liens formation, événement,
//   image et programme sont gardés), publication d'un brouillon (studioPublish), rediffusion
//   (studioReplay), boutons affichés aux spectateurs (studioButtons, studioButtonSave,
//   studioButtonAction, studioButtonTargets), participants et invitations (studioParticipants,
//   studioParticipantDecide, studioInvite, studioMemberSearch), présence aux formations
//   (liveAttendance, liveAttendanceMark avec motif).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/live_sync.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';

const kProgramCategories = ['ruche', 'agricole', 'transforme', 'intrants'];

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<bool> _confirm(BuildContext context, String title, String body, {bool danger = false}) async {
  final s = S.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('sp-confirm-ok'),
          style: danger ? FilledButton.styleFrom(backgroundColor: Status.dangerFill) : null,
          onPressed: () => Navigator.pop(d, true),
          child: Text(s.t('sp_confirm')),
        ),
      ],
    ),
  );
  return ok == true;
}

String _day(BuildContext context, String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  return d == null ? '' : dateTime(context, d, time: false);
}

String _isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Puce d'état (brouillon, publié, terminé, annulé…).
class _StateChip extends StatelessWidget {
  const _StateChip(this.label, {this.color});
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.outline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: c),
        borderRadius: BorderRadius.circular(Radii.xl),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, color: c)),
    );
  }
}

Color? _programColor(BuildContext context, String status) => switch (status) {
  'published' => Brand.gold,
  'cancelled' => Status.danger(context),
  _ => null,
};

// ── Programmes ─────────────────────────────────────────────────────────────────────────────

class StudioProgramsScreen extends StatefulWidget {
  const StudioProgramsScreen({super.key});
  @override
  State<StudioProgramsScreen> createState() => _StudioProgramsScreenState();
}

class _StudioProgramsScreenState extends State<StudioProgramsScreen> {
  Map<String, dynamic>? _board;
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
      final d = jsonMap(await AppScope.of(context).api.fn('programsBoard'));
      if (mounted) {
        setState(() {
          _board = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProgramSheet(initial: p, branches: jsonList(_board?['branches'])),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('programSave', v);
      if (!mounted) return;
      _snack(context, s.t('sp_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _branches() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BranchesSheet(branches: jsonList(_board?['branches'])),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    final programs = jsonList(b?['programs']);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('sp_programs')),
        actions: [
          TextButton.icon(
            key: const Key('sp-branches'),
            onPressed: b == null ? null : _branches,
            icon: const Icon(Icons.account_tree_outlined),
            label: Text(s.t('sp_branches')),
          ),
        ],
      ),
      floatingActionButton: b == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('sp-new-program'),
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: Text(s.t('sp_newProgram')),
            ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : b == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Text(s.t('sp_programsIntro')),
                  ),
                  if (programs.isEmpty)
                    EmptyState(s.t('sp_noPrograms'), icon: Icons.event_note)
                  else
                    AdaptiveCards(children: [
                      for (final p in programs)
                        _ProgramCard(
                          program: p,
                          onOpen: () async {
                            await Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => ProgramDetailScreen(programId: '${p['id']}'),
                            ));
                            if (mounted) unawaited(_load());
                          },
                        ),
                    ]),
                ],
              ),
            ),
    );
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({required this.program, required this.onOpen});
  final Map<String, dynamic> program;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = program;
    final producers = jsonList(p['producers']);
    final accepted = producers.where((x) => x['status'] == 'accepted').length;
    final status = '${p['status'] ?? 'draft'}';
    return Card(
      key: Key('sp-program-${p['id']}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.m),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text('${p['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                ),
                _StateChip(s.t('sp_p_$status'), color: _programColor(context, status)),
              ]),
              const SizedBox(height: 4),
              Text([
                s.t('sp_cat_${p['category']}'),
                if (p['branch_label'] != null) '${p['branch_label']}',
              ].join(' · ')),
              Text(s.t('sp_period', {'from': _day(context, '${p['starts_on']}'), 'to': _day(context, '${p['ends_on']}')})),
              const SizedBox(height: 6),
              Text(
                s.t('sp_programCounts', {
                  'acc': '$accepted',
                  'inv': '${producers.length}',
                  'streams': '${jsonList(p['streams']).length}',
                }),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProgramDetailScreen extends StatefulWidget {
  const ProgramDetailScreen({super.key, required this.programId});
  final String programId;
  @override
  State<ProgramDetailScreen> createState() => _ProgramDetailScreenState();
}

class _ProgramDetailScreenState extends State<ProgramDetailScreen> {
  Map<String, dynamic>? _board;
  Object? _error;
  bool _started = false;
  bool _busy = false;

  Map<String, dynamic>? get _p {
    for (final p in jsonList(_board?['programs'])) {
      if ('${p['id']}' == widget.programId) return p;
    }
    return null;
  }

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
      final d = jsonMap(await AppScope.of(context).api.fn('programsBoard'));
      if (mounted) {
        setState(() {
          _board = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> args, String done) async {
    setState(() => _busy = true);
    try {
      final r = await AppScope.of(context).api.fn(fn, args);
      if (!mounted) return;
      final m = r is Map ? jsonMap(r) : <String, dynamic>{};
      _snack(context, S.of(context).t(done, {'inv': '${m['invited'] ?? 0}', 'ann': '${m['announced'] ?? 0}'}));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final p = _p;
    if (p == null) return;
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProgramSheet(initial: p, branches: jsonList(_board?['branches'])),
    );
    if (v != null && mounted) await _run('programSave', v, 'sp_saved');
  }

  Future<void> _addStream() async {
    final p = _p;
    if (p == null) return;
    final s = S.of(context);
    final start = DateTime.tryParse('${p['starts_on']}') ?? DateTime.now();
    final end = DateTime.tryParse('${p['ends_on']}') ?? start;
    final title = TextEditingController(text: '${p['title'] ?? ''}');
    DateTime? when;
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.t('sp_addStream'), style: Theme.of(c).textTheme.titleMedium),
              TextField(
                key: const Key('sp-stream-title'),
                controller: title,
                maxLength: 200,
                decoration: InputDecoration(labelText: s.t('std_titleField')),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text(when == null ? s.t('sp_pickWhen') : dateTime(c, when)),
                trailing: TextButton(
                  key: const Key('sp-stream-when'),
                  onPressed: () async {
                    final now = DateTime.now();
                    final first = start.isAfter(now) ? start : now;
                    if (first.isAfter(end.add(const Duration(days: 1)))) return;
                    final d = await showDatePicker(
                      context: c,
                      firstDate: first,
                      lastDate: end.add(const Duration(hours: 23)),
                      initialDate: first,
                    );
                    if (d == null || !c.mounted) return;
                    final t = await showTimePicker(context: c, initialTime: const TimeOfDay(hour: 18, minute: 0));
                    if (t == null) return;
                    set(() => when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
                  },
                  child: Text(s.t('std_pickDate')),
                ),
              ),
              FilledButton(
                key: const Key('sp-stream-save'),
                onPressed: () {
                  if (title.text.trim().length < 2 || when == null) return;
                  Navigator.pop(c, {
                    'title': title.text.trim(),
                    'kind': 'direct',
                    'visibility': 'public',
                    'program_id': p['id'],
                    'status': p['status'] == 'draft' ? 'draft' : 'scheduled',
                    'scheduled_at': when!.toUtc().toIso8601String(),
                  });
                },
                child: Text(s.t('std_create')),
              ),
            ],
          ),
        ),
      ),
    );
    // Libéré après l'animation de fermeture de la feuille (jamais utilisé après libération).
    unawaited(Future<void>.delayed(const Duration(seconds: 1), title.dispose));
    if (v != null && mounted) await _run('studioSave', v, 'std_created');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = _p;
    final status = '${p?['status'] ?? ''}';
    final open = status == 'draft' || status == 'published';
    return Scaffold(
      appBar: AppBar(
        title: Text('${p?['title'] ?? s.t('sp_programs')}'),
        actions: [
          if (p != null && open)
            IconButton(
              key: const Key('sp-program-edit'),
              tooltip: s.t('sp_edit'),
              onPressed: _busy ? null : _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : _board == null
          ? const Center(child: CircularProgressIndicator())
          : p == null
          ? Center(child: Text(s.t('sp_notFound')))
          : RefreshIndicator(
              onRefresh: _load,
              child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth >= 900;
                final head = <Widget>[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Text(s.t('sp_cat_${p['category']}'))),
                            _StateChip(s.t('sp_p_$status'), color: _programColor(context, status)),
                          ]),
                          const SizedBox(height: 4),
                          Text(s.t('sp_period', {'from': _day(context, '${p['starts_on']}'), 'to': _day(context, '${p['ends_on']}')})),
                          Text(s.t('sp_slotMinutes', {'n': '${p['slot_minutes'] ?? ''}'})),
                          if ('${p['description'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('${p['description']}'),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (open) ...[
                    const SizedBox(height: 8),
                    ActionGrid(actions: [
                      QuickAction(
                        id: 'sp-publish',
                        icon: Icons.campaign_outlined,
                        label: status == 'draft' ? s.t('sp_publish') : s.t('sp_reinvite'),
                        onTap: _busy
                            ? null
                            : () async {
                                if (await _confirm(context, s.t('sp_publish'), s.t('sp_publishWarn'))) {
                                  await _run('programPublish', {'id': p['id']}, 'sp_published');
                                }
                              },
                      ),
                      QuickAction(
                        id: 'sp-add-stream',
                        icon: Icons.video_call_outlined,
                        label: s.t('sp_addStream'),
                        onTap: _busy ? null : _addStream,
                      ),
                      QuickAction(
                        id: 'sp-cancel',
                        icon: Icons.cancel_outlined,
                        label: s.t('sp_cancelProgram'),
                        onTap: _busy
                            ? null
                            : () async {
                                if (await _confirm(context, s.t('sp_cancelProgram'), s.t('sp_cancelWarn'), danger: true)) {
                                  await _run('programCancel', {'id': p['id']}, 'sp_cancelled');
                                }
                              },
                      ),
                    ]),
                  ],
                ];
                final producers = jsonList(p['producers']);
                final prodSection = ListGroup(
                  title: s.t('sp_producers', {'n': '${producers.length}'}),
                  children: producers.isEmpty
                      ? [Padding(padding: const EdgeInsets.all(12), child: Text(s.t('sp_noProducers')))]
                      : [
                          for (final x in producers)
                            CompactTile(
                              key: Key('sp-prod-${x['user_id']}'),
                              icon: x['status'] == 'accepted'
                                  ? Icons.check_circle_outline
                                  : x['status'] == 'declined'
                                  ? Icons.cancel_outlined
                                  : Icons.schedule,
                              title: '${x['name'] ?? ''}',
                              subtitle: [
                                s.t('sp_inv_${x['status'] ?? 'pending'}'),
                                if (x['farm'] != null) '${x['farm']}',
                                if (x['locality'] != null) '${x['locality']}',
                              ].join(' · '),
                            ),
                        ],
                );
                final streams = jsonList(p['streams']);
                final streamSection = ListGroup(
                  title: s.t('sp_streams', {'n': '${streams.length}'}),
                  children: streams.isEmpty
                      ? [Padding(padding: const EdgeInsets.all(12), child: Text(s.t('sp_noStreams')))]
                      : [
                          for (final st in streams)
                            CompactTile(
                              key: Key('sp-stream-${st['id']}'),
                              icon: st['status'] == 'live' ? Icons.sensors : Icons.videocam_outlined,
                              title: '${st['title'] ?? ''}',
                              subtitle: [
                                s.t('std_status_${st['status']}'),
                                if (st['scheduled_at'] != null) dateTime(context, DateTime.tryParse('${st['scheduled_at']}')),
                                s.t('sp_slotsCount', {'n': '${jsonList(st['slots']).length}'}),
                              ].join(' · '),
                              onTap: () async {
                                await Navigator.of(context).push(MaterialPageRoute<void>(
                                  builder: (_) => SlotsScreen(program: p, stream: st),
                                ));
                                if (mounted) unawaited(_load());
                              },
                            ),
                        ],
                );
                if (wide) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      ...head,
                      const SizedBox(height: 8),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: streamSection),
                        const SizedBox(width: 16),
                        Expanded(child: prodSection),
                      ]),
                    ],
                  );
                }
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [...head, const SizedBox(height: 8), streamSection, prodSection],
                );
              }),
            ),
    );
  }
}

/// Créer ou modifier un programme (période de 3 mois au plus, vérifiée aussi par le serveur).
class ProgramSheet extends StatefulWidget {
  const ProgramSheet({super.key, this.initial, required this.branches});
  final Map<String, dynamic>? initial;
  final List<Map<String, dynamic>> branches;
  @override
  State<ProgramSheet> createState() => _ProgramSheetState();
}

class _ProgramSheetState extends State<ProgramSheet> {
  late final _title = TextEditingController(text: '${widget.initial?['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${widget.initial?['description'] ?? ''}');
  late final _minutes = TextEditingController(text: '${widget.initial?['slot_minutes'] ?? 10}');
  late String _category = '${widget.initial?['category'] ?? 'ruche'}';
  late String? _branch = widget.initial?['branch_id'] as String?;
  late DateTime? _from = DateTime.tryParse('${widget.initial?['starts_on'] ?? ''}');
  late DateTime? _to = DateTime.tryParse('${widget.initial?['ends_on'] ?? ''}');
  late bool _announce = widget.initial?['announce_members'] != false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final base = (start ? _from : _to) ?? _from ?? now;
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      initialDate: base,
    );
    if (d == null) return;
    setState(() => start ? _from = d : _to = d);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final branches = widget.branches
        .where((b) => b['category'] == _category && (b['active'] != false || b['id'] == _branch))
        .toList();
    if (_branch != null && !branches.any((b) => b['id'] == _branch)) _branch = null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.initial == null ? s.t('sp_newProgram') : s.t('sp_editProgram'),
                style: Theme.of(context).textTheme.titleMedium),
            TextField(
              key: const Key('sp-p-title'),
              controller: _title,
              maxLength: 160,
              decoration: InputDecoration(labelText: s.t('sp_programTitle')),
            ),
            TextField(
              controller: _desc,
              maxLines: 3,
              maxLength: 3000,
              decoration: InputDecoration(labelText: s.t('std_desc')),
            ),
            DropdownButtonFormField<String>(
              key: const Key('sp-p-category'),
              isExpanded: true,
              initialValue: _category,
              decoration: InputDecoration(labelText: s.t('sp_category')),
              items: [
                for (final c in kProgramCategories) DropdownMenuItem(value: c, child: Text(s.t('sp_cat_$c'))),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _branch,
              decoration: InputDecoration(labelText: s.t('sp_branchOptional')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(s.t('sp_allBranches'))),
                for (final b in branches) DropdownMenuItem<String?>(value: '${b['id']}', child: Text('${b['label']}')),
              ],
              onChanged: (v) => setState(() => _branch = v),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('sp-p-from'),
                  onPressed: () => _pick(true),
                  icon: const Icon(Icons.event),
                  label: Text(_from == null ? s.t('sp_from') : dateTime(context, _from, time: false)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('sp-p-to'),
                  onPressed: () => _pick(false),
                  icon: const Icon(Icons.event_available),
                  label: Text(_to == null ? s.t('sp_to') : dateTime(context, _to, time: false)),
                ),
              ),
            ]),
            TextField(
              key: const Key('sp-p-minutes'),
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('sp_minutesField')),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _announce,
              onChanged: (v) => setState(() => _announce = v),
              title: Text(s.t('sp_announce')),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('sp-p-save'),
              onPressed: () {
                final minutes = int.tryParse(_minutes.text.trim());
                if (_title.text.trim().length < 2) return setState(() => _error = s.t('sp_titleRule'));
                if (_from == null || _to == null || _to!.isBefore(_from!) || _to!.difference(_from!).inDays > 92) {
                  return setState(() => _error = s.t('sp_periodRule'));
                }
                if (minutes == null || minutes < 3 || minutes > 120) return setState(() => _error = s.t('sp_minutesRule'));
                Navigator.pop(context, {
                  if (widget.initial?['id'] != null) 'id': widget.initial!['id'],
                  'title': _title.text.trim(),
                  'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
                  'category': _category,
                  'branch_id': _branch,
                  'starts_on': _isoDay(_from!),
                  'ends_on': _isoDay(_to!),
                  'slot_minutes': minutes,
                  'announce_members': _announce,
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

/// Filières de production (par catégorie) : ajouter, renommer, mettre en pause.
class BranchesSheet extends StatefulWidget {
  const BranchesSheet({super.key, required this.branches});
  final List<Map<String, dynamic>> branches;
  @override
  State<BranchesSheet> createState() => _BranchesSheetState();
}

class _BranchesSheetState extends State<BranchesSheet> {
  late List<Map<String, dynamic>> _list = [...widget.branches];
  final _label = TextEditingController();
  String _category = 'ruche';
  bool _busy = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save(Map<String, dynamic> v) async {
    setState(() => _busy = true);
    try {
      final api = AppScope.of(context).api;
      await api.fn('branchSave', v);
      final d = jsonMap(await api.fn('programsBoard'));
      if (mounted) setState(() => _list = jsonList(d['branches']));
      _label.clear();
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
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('sp_branches'), style: Theme.of(context).textTheme.titleMedium),
            Text(s.t('sp_branchesIntro')),
            for (final c in kProgramCategories) ...[
              if (_list.any((b) => b['category'] == c)) SectionTitle(s.t('sp_cat_$c')),
              for (final b in _list.where((b) => b['category'] == c))
                SwitchListTile(
                  key: Key('sp-branch-${b['id']}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('${b['label']}'),
                  subtitle: Text(b['active'] == false ? s.t('sp_branchPaused') : s.t('sp_branchActive')),
                  value: b['active'] != false,
                  onChanged: _busy
                      ? null
                      : (v) => _save({'id': b['id'], 'category': b['category'], 'label': b['label'], 'active': v}),
                ),
            ],
            const Divider(),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _category,
              decoration: InputDecoration(labelText: s.t('sp_category')),
              items: [
                for (final c in kProgramCategories) DropdownMenuItem(value: c, child: Text(s.t('sp_cat_$c'))),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            TextField(
              key: const Key('sp-branch-label'),
              controller: _label,
              maxLength: 60,
              decoration: InputDecoration(labelText: s.t('sp_branchName')),
            ),
            FilledButton.icon(
              key: const Key('sp-branch-add'),
              onPressed: _busy || _label.text.trim().length < 2
                  ? null
                  : () => _save({'category': _category, 'label': _label.text.trim()}),
              icon: const Icon(Icons.add),
              label: Text(s.t('sp_branchAdd')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ordre de passage des producteurs (ceux qui ont accepté) et producteur en cours pendant le direct.
class SlotsScreen extends StatefulWidget {
  const SlotsScreen({super.key, required this.program, required this.stream});
  final Map<String, dynamic> program;
  final Map<String, dynamic> stream;
  @override
  State<SlotsScreen> createState() => _SlotsScreenState();
}

class _SlotsScreenState extends State<SlotsScreen> {
  late List<Map<String, dynamic>> _slots = [
    for (final x in jsonList(widget.stream['slots'])) {'user_id': x['user_id'], 'minutes': asInt(x['minutes']), 'id': x['id']},
  ];
  late String? _current = widget.stream['current_slot_id'] as String?;
  bool _busy = false;
  bool _dirty = false;

  Map<String, Map<String, dynamic>> get _accepted => {
    for (final p in jsonList(widget.program['producers']))
      if (p['status'] == 'accepted') '${p['user_id']}': p,
  };

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('programSlotsSave', {
        'stream_id': widget.stream['id'],
        'slots': [for (final x in _slots) {'user_id': x['user_id'], 'minutes': x['minutes']}],
      });
      if (!mounted) return;
      final d = jsonMap(await AppScope.of(context).api.fn('programsBoard'));
      for (final p in jsonList(d['programs'])) {
        for (final st in jsonList(p['streams'])) {
          if (st['id'] == widget.stream['id']) {
            _slots = [
              for (final x in jsonList(st['slots'])) {'user_id': x['user_id'], 'minutes': asInt(x['minutes']), 'id': x['id']},
            ];
          }
        }
      }
      if (mounted) {
        setState(() {
          _dirty = false;
          _current = null;
        });
        _snack(context, S.of(context).t('sp_saved'));
      }
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setCurrent(String? slotId) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('programSlotCurrent', {'stream_id': widget.stream['id'], 'slot_id': slotId});
      if (mounted) setState(() => _current = slotId);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accepted = _accepted;
    final free = accepted.keys.where((id) => !_slots.any((x) => x['user_id'] == id)).toList();
    final live = widget.stream['status'] == 'live';
    final step = asIntOrNull(widget.program['slot_minutes']) ?? 10;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('sp_slotsTitle'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            key: const Key('sp-slots-save'),
            onPressed: _busy || !_dirty ? null : _save,
            child: Text(s.t('save')),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text('${widget.stream['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('sp_slotsIntro')),
          const SizedBox(height: 8),
          if (_slots.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(s.t('sp_noSlots'))),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (a, b) => setState(() {
              _slots.insert(b, _slots.removeAt(a));
              _dirty = true;
            }),
            children: [
              for (var i = 0; i < _slots.length; i++)
                Card(
                  key: Key('sp-slot-${_slots[i]['user_id']}'),
                  child: ListTile(
                    leading: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_indicator)),
                    title: Text('${i + 1}. ${accepted[_slots[i]['user_id']]?['name'] ?? s.t('sp_producer')}'),
                    subtitle: Row(children: [
                      IconButton(
                        tooltip: s.t('sp_less'),
                        onPressed: (_slots[i]['minutes'] as int) <= 3
                            ? null
                            : () => setState(() {
                                _slots[i]['minutes'] = (_slots[i]['minutes'] as int) - 1;
                                _dirty = true;
                              }),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text(s.t('sp_min', {'n': '${_slots[i]['minutes']}'})),
                      IconButton(
                        tooltip: s.t('sp_more'),
                        onPressed: (_slots[i]['minutes'] as int) >= 120
                            ? null
                            : () => setState(() {
                                _slots[i]['minutes'] = (_slots[i]['minutes'] as int) + 1;
                                _dirty = true;
                              }),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ]),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (live && !_dirty && _slots[i]['id'] != null)
                        _current == _slots[i]['id']
                            ? Icon(Icons.sensors, color: Status.danger(context))
                            : TextButton(
                                key: Key('sp-slot-now-${_slots[i]['user_id']}'),
                                onPressed: _busy ? null : () => _setCurrent('${_slots[i]['id']}'),
                                child: Text(s.t('sp_now')),
                              ),
                      IconButton(
                        tooltip: s.t('sp_remove'),
                        onPressed: () => setState(() {
                          _slots.removeAt(i);
                          _dirty = true;
                        }),
                        icon: const Icon(Icons.close),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
          if (live && _current != null)
            TextButton(onPressed: _busy ? null : () => _setCurrent(null), child: Text(s.t('sp_nobodyNow'))),
          if (free.isNotEmpty) ...[
            SectionTitle(s.t('sp_addToOrder')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final id in free)
                ActionChip(
                  key: Key('sp-slot-add-$id'),
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text('${accepted[id]?['name'] ?? ''}'),
                  onPressed: () => setState(() {
                    _slots.add({'user_id': id, 'minutes': step});
                    _dirty = true;
                  }),
                ),
            ]),
          ] else if (accepted.isEmpty)
            Padding(padding: const EdgeInsets.all(8), child: Text(s.t('sp_noAccepted'))),
        ],
      ),
    );
  }
}

// ── Un direct ──────────────────────────────────────────────────────────────────────────────

/// Modifier un direct : mêmes champs que le site. Les liens existants (formation, session,
/// événement, image, programme) sont renvoyés tels quels pour ne rien effacer.
class StreamEditSheet extends StatefulWidget {
  const StreamEditSheet({super.key, required this.stream});
  final Map<String, dynamic> stream;
  @override
  State<StreamEditSheet> createState() => _StreamEditSheetState();
}

class _StreamEditSheetState extends State<StreamEditSheet> {
  Map<String, dynamic> get _s => widget.stream;
  late final _title = TextEditingController(text: '${_s['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${_s['description'] ?? ''}');
  late final _tags = TextEditingController(text: _s['tags'] is List ? (_s['tags'] as List).join(', ') : '');
  late String _visibility = '${_s['visibility'] ?? 'public'}';
  late String _comments = '${_s['comments_mode'] ?? 'everyone'}';
  late String _join = '${_s['join_mode'] ?? 'off'}';
  late bool _replay = _s['replay_enabled'] != false;
  late DateTime? _when = DateTime.tryParse('${_s['scheduled_at'] ?? ''}')?.toLocal();
  late String? _access = _s['training_access'] as String?;
  late final _replayDays = TextEditingController(text: _s['replay_days'] == null ? '' : '${_s['replay_days']}');
  late double _presence = ((asIntOrNull(_s['presence_pct']) ?? 80).clamp(10, 100)).toDouble();
  String? _error;

  bool get _training => _s['formation_id'] != null && '${_s['formation_id']}'.isNotEmpty;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _tags.dispose();
    _replayDays.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _when ?? now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when ?? now));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final status = '${_s['status'] ?? ''}';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('sp_editStream'), style: Theme.of(context).textTheme.titleMedium),
            TextField(
              key: const Key('sp-e-title'),
              controller: _title,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.t('std_titleField')),
            ),
            TextField(
              controller: _desc,
              maxLines: 4,
              maxLength: 5000,
              decoration: InputDecoration(labelText: s.t('std_desc')),
            ),
            TextField(
              key: const Key('sp-e-tags'),
              controller: _tags,
              decoration: InputDecoration(labelText: s.t('sp_tags'), helperText: s.t('sp_tagsHint')),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _visibility,
              decoration: InputDecoration(labelText: s.t('std_who')),
              items: [
                DropdownMenuItem(value: 'public', child: Text(s.t('std_vis_public'))),
                DropdownMenuItem(value: 'members', child: Text(s.t('std_vis_members'))),
                if (_training) DropdownMenuItem(value: 'registrants', child: Text(s.t('std_vis_registrants'))),
              ],
              onChanged: (v) => setState(() => _visibility = v ?? _visibility),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _comments,
              decoration: InputDecoration(labelText: s.t('std_commentsField')),
              items: [
                DropdownMenuItem(value: 'everyone', child: Text(s.t('std_c_everyone'))),
                DropdownMenuItem(value: 'members', child: Text(s.t('std_c_members'))),
                DropdownMenuItem(value: 'off', child: Text(s.t('std_c_off'))),
              ],
              onChanged: (v) => setState(() => _comments = v ?? _comments),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const Key('sp-e-join'),
              isExpanded: true,
              initialValue: _join,
              decoration: InputDecoration(labelText: s.t('sp_join')),
              items: [
                DropdownMenuItem(value: 'request', child: Text(s.t('sp_join_request'))),
                DropdownMenuItem(value: 'invite', child: Text(s.t('sp_join_invite'))),
                DropdownMenuItem(value: 'off', child: Text(s.t('sp_join_off'))),
              ],
              onChanged: (v) => setState(() => _join = v ?? _join),
            ),
            if (status != 'live')
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text(_when == null ? s.t('std_noDate') : dateTime(context, _when)),
                trailing: TextButton(onPressed: _pickDate, child: Text(s.t('std_pickDate'))),
              ),
            SwitchListTile(
              key: const Key('sp-e-replay'),
              contentPadding: EdgeInsets.zero,
              value: _replay,
              onChanged: (v) => setState(() => _replay = v),
              title: Text(s.t('sp_replay')),
            ),
            if (_training) ...[
              SectionTitle(s.t('sp_training')),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _access,
                decoration: InputDecoration(labelText: s.t('sp_access')),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(s.t('sp_access_all'))),
                  DropdownMenuItem<String?>(value: 'confirmed', child: Text(s.t('sp_access_confirmed'))),
                  DropdownMenuItem<String?>(value: 'started', child: Text(s.t('sp_access_started'))),
                  DropdownMenuItem<String?>(value: 'paid', child: Text(s.t('sp_access_paid'))),
                ],
                onChanged: (v) => setState(() => _access = v),
              ),
              TextField(
                controller: _replayDays,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('sp_replayDays'), helperText: s.t('sp_replayDaysHint')),
              ),
              Text(s.t('sp_presence', {'n': '${_presence.round()}'})),
              Slider(
                value: _presence,
                min: 10,
                max: 100,
                divisions: 18,
                label: '${_presence.round()} %',
                onChanged: (v) => setState(() => _presence = v),
              ),
            ],
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('sp-e-save'),
              onPressed: () {
                if (_title.text.trim().length < 2) return setState(() => _error = s.t('std_titleRule'));
                final days = _replayDays.text.trim().isEmpty ? null : int.tryParse(_replayDays.text.trim());
                if (_replayDays.text.trim().isNotEmpty && (days == null || days < 1 || days > 365)) {
                  return setState(() => _error = s.t('sp_replayDaysRule'));
                }
                final tags = _tags.text
                    .split(RegExp(r'[,\n]'))
                    .map((x) => x.trim().replaceFirst('#', ''))
                    .where((x) => x.isNotEmpty)
                    .take(15)
                    .toList();
                Navigator.pop(context, {
                  'id': _s['id'],
                  'title': _title.text.trim(),
                  'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
                  'kind': '${_s['kind'] ?? 'direct'}',
                  'evenement_id': _s['evenement_id'],
                  'formation_id': _s['formation_id'],
                  'session_id': _s['session_id'],
                  'cover_url': _s['cover_url'],
                  'program_id': _s['program_id'],
                  'visibility': _visibility,
                  'scheduled_at': _when?.toUtc().toIso8601String(),
                  'tags': tags,
                  'comments_mode': _comments,
                  'join_mode': _join,
                  'replay_enabled': _replay,
                  if (_training) ...{
                    'training_access': _access,
                    'replay_days': days,
                    'presence_pct': _presence.round(),
                  },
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

/// Boutons montrés aux spectateurs pendant le direct (produit, formation, événement, page, lien).
class StudioButtonsSection extends StatefulWidget {
  const StudioButtonsSection({super.key, required this.streamId});
  final String streamId;
  @override
  State<StudioButtonsSection> createState() => _StudioButtonsSectionState();
}

class _StudioButtonsSectionState extends State<StudioButtonsSection> {
  Map<String, dynamic>? _data;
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
      final d = jsonMap(await AppScope.of(context).api.fn('studioButtons', {'id': widget.streamId}));
      if (mounted) setState(() => _data = d);
    } catch (_) {
      if (mounted) setState(() => _data = {'ready': false});
    }
  }

  Future<void> _act(Map<String, dynamic> b, String action) async {
    try {
      await AppScope.of(context).api.fn('studioButtonAction', {
        'id': widget.streamId,
        'button_id': b['id'],
        'action': action,
      });
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _add() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ButtonSheet(streamId: widget.streamId, position: jsonList(_data?['buttons']).length),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('studioButtonSave', v);
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _data;
    if (d == null) return const SizedBox.shrink();
    if (d['ready'] == false) return Text(s.t('sp_notReady'));
    final buttons = jsonList(d['buttons']);
    return ListGroup(
      title: s.t('sp_buttons'),
      footer: s.t('sp_buttonsHint'),
      children: [
        for (final b in buttons)
          CompactTile(
            key: Key('sp-btn-${b['id']}'),
            icon: b['visible'] == true ? Icons.visibility : Icons.visibility_off_outlined,
            title: '${b['label'] ?? ''}',
            subtitle: '${s.t('sp_kind_${b['kind']}')} · ${b['url'] ?? ''}',
            trailing: PopupMenuButton<String>(
              key: Key('sp-btn-menu-${b['id']}'),
              onSelected: (a) => _act(b, a),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: b['visible'] == true ? 'hide' : 'show',
                  child: Text(b['visible'] == true ? s.t('sp_hideBtn') : s.t('sp_showBtn')),
                ),
                PopupMenuItem(value: 'remove', child: Text(s.t('sp_remove'))),
              ],
            ),
          ),
        CompactTile(
          key: const Key('sp-btn-add'),
          icon: Icons.add,
          title: s.t('sp_addButton'),
          onTap: _add,
        ),
      ],
    );
  }
}

class _ButtonSheet extends StatefulWidget {
  const _ButtonSheet({required this.streamId, required this.position});
  final String streamId;
  final int position;
  @override
  State<_ButtonSheet> createState() => _ButtonSheetState();
}

class _ButtonSheetState extends State<_ButtonSheet> {
  static const _pages = ['/boutique', '/formations', '/evenements', '/panier', '/contact'];
  String _kind = 'product';
  Map<String, dynamic>? _targets;
  Map<String, dynamic>? _target;
  String _page = _pages.first;
  final _url = TextEditingController();
  final _label = TextEditingController();
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final t = jsonMap(await AppScope.of(context).api.fn('studioButtonTargets'));
          if (mounted) setState(() => _targets = t);
        } catch (_) {
          if (mounted) setState(() => _targets = {});
        }
      }());
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _label.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _list => jsonList(_targets?[switch (_kind) {
    'product' => 'products',
    'formation' => 'formations',
    _ => 'evenements',
  }]);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final picks = _kind == 'product' || _kind == 'formation' || _kind == 'evenement';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('sp_addButton'), style: Theme.of(context).textTheme.titleMedium),
            DropdownButtonFormField<String>(
              key: const Key('sp-b-kind'),
              isExpanded: true,
              initialValue: _kind,
              decoration: InputDecoration(labelText: s.t('sp_btnKind')),
              items: [
                for (final k in ['product', 'formation', 'evenement', 'page', 'link'])
                  DropdownMenuItem(value: k, child: Text(s.t('sp_kind_$k'))),
              ],
              onChanged: (v) => setState(() {
                _kind = v ?? _kind;
                _target = null;
              }),
            ),
            const SizedBox(height: 8),
            if (picks)
              _targets == null
                  ? const LinearProgressIndicator()
                  : DropdownButtonFormField<String>(
                      key: const Key('sp-b-target'),
                      isExpanded: true,
                      initialValue: _target?['id'] as String?,
                      decoration: InputDecoration(labelText: s.t('sp_btnTarget')),
                      items: [
                        for (final t in _list)
                          DropdownMenuItem(value: '${t['id']}', child: Text('${t['label']}', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setState(() {
                        _target = _list.firstWhere((t) => '${t['id']}' == v);
                        if (_label.text.trim().isEmpty) _label.text = '${_target!['label']}'.characters.take(40).toString();
                      }),
                    ),
            if (_kind == 'page')
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _page,
                decoration: InputDecoration(labelText: s.t('sp_btnPage')),
                items: [for (final p in _pages) DropdownMenuItem(value: p, child: Text(s.t('sp_page_${p.substring(1)}')))],
                onChanged: (v) => setState(() => _page = v ?? _page),
              ),
            if (_kind == 'link')
              TextField(
                key: const Key('sp-b-url'),
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'https://…'),
              ),
            TextField(
              key: const Key('sp-b-label'),
              controller: _label,
              maxLength: 40,
              decoration: InputDecoration(labelText: s.t('sp_btnLabel')),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('sp-b-save'),
              onPressed: () {
                final url = picks ? '${_target?['url'] ?? ''}' : _kind == 'page' ? _page : _url.text.trim();
                if (picks && _target == null) return setState(() => _error = s.t('sp_btnTargetRule'));
                if (_kind == 'link' && !url.startsWith('https://')) return setState(() => _error = s.t('sp_btnUrlRule'));
                if (_label.text.trim().isEmpty) return setState(() => _error = s.t('sp_btnLabelRule'));
                Navigator.pop(context, {
                  'id': widget.streamId,
                  'kind': _kind,
                  if (picks) 'ref_id': '${_target!['id']}',
                  'url': url,
                  'label': _label.text.trim(),
                  'visible': false,
                  'position': widget.position.clamp(0, 100),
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

/// Participants (co-animateurs, invités) : demandes, invitations, retrait.
class StudioParticipantsSection extends StatefulWidget {
  const StudioParticipantsSection({super.key, required this.streamId});
  final String streamId;
  @override
  State<StudioParticipantsSection> createState() => _StudioParticipantsSectionState();
}

class _StudioParticipantsSectionState extends State<StudioParticipantsSection> {
  Map<String, dynamic>? _data;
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
      final d = jsonMap(await AppScope.of(context).api.fn('studioParticipants', {'id': widget.streamId}));
      if (mounted) setState(() => _data = d);
    } catch (_) {
      if (mounted) setState(() => _data = {'ready': false});
    }
  }

  Future<void> _decide(Map<String, dynamic> p, String decision) async {
    try {
      await AppScope.of(context).api.fn('studioParticipantDecide', {'participant_id': p['id'], 'decision': decision});
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _invite() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _InviteSheet(streamId: widget.streamId),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('studioInvite', v);
      if (!mounted) return;
      _snack(context, S.of(context).t('sp_invited'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _data;
    if (d == null) return const SizedBox.shrink();
    if (d['ready'] == false) return Text(s.t('sp_notReady'));
    final list = jsonList(d['participants']).where((p) => p['status'] != 'removed' && p['status'] != 'declined').toList();
    return ListGroup(
      title: s.t('sp_participants', {'n': '${list.length}'}),
      children: [
        for (final p in list)
          CompactTile(
            key: Key('sp-part-${p['id']}'),
            icon: p['status'] == 'pending' ? Icons.front_hand_outlined : Icons.person_outline,
            title: '${p['full_name'] ?? ''}',
            subtitle: [
              s.t('sp_role_${p['role'] ?? 'guest'}'),
              s.t('sp_pstate_${p['status'] ?? 'pending'}'),
              if ('${p['message'] ?? ''}'.isNotEmpty) '« ${p['message']} »',
            ].join(' · '),
            trailing: p['status'] == 'pending' && p['origin'] == 'request'
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      key: Key('sp-part-ok-${p['id']}'),
                      tooltip: s.t('sp_accept'),
                      onPressed: () => _decide(p, 'accept'),
                      icon: Icon(Icons.check_circle_outline, color: Status.success(context)),
                    ),
                    IconButton(
                      tooltip: s.t('sp_decline'),
                      onPressed: () => _decide(p, 'decline'),
                      icon: const Icon(Icons.cancel_outlined),
                    ),
                  ])
                : IconButton(
                    key: Key('sp-part-rm-${p['id']}'),
                    tooltip: s.t('sp_remove'),
                    onPressed: () => _decide(p, 'remove'),
                    icon: const Icon(Icons.person_remove_outlined),
                  ),
          ),
        CompactTile(
          key: const Key('sp-invite'),
          icon: Icons.person_add_alt,
          title: s.t('sp_invite'),
          onTap: _invite,
        ),
      ],
    );
  }
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet({required this.streamId});
  final String streamId;
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _q = TextEditingController();
  final _msg = TextEditingController();
  List<Map<String, dynamic>> _found = const [];
  Map<String, dynamic>? _who;
  String _role = 'guest';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _msg.dispose();
    super.dispose();
  }

  void _search(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) return setState(() => _found = const []);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final r = await AppScope.of(context).api.fn('studioMemberSearch', {'q': q.trim()});
        if (mounted) setState(() => _found = jsonList(r));
      } catch (_) {}
    });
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
            Text(s.t('sp_invite'), style: Theme.of(context).textTheme.titleMedium),
            if (_who == null) ...[
              TextField(
                key: const Key('sp-inv-q'),
                controller: _q,
                autofocus: true,
                onChanged: _search,
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: s.t('sp_searchMember')),
              ),
              for (final m in _found)
                ListTile(
                  key: Key('sp-inv-${m['id']}'),
                  leading: const Icon(Icons.person_outline),
                  title: Text('${m['full_name'] ?? ''}'),
                  subtitle: m['email'] == null ? null : Text('${m['email']}'),
                  onTap: () => setState(() => _who = m),
                ),
            ] else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person),
                title: Text('${_who!['full_name']}'),
                trailing: TextButton(onPressed: () => setState(() => _who = null), child: Text(s.t('sp_change'))),
              ),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'cohost', label: Text(s.t('sp_role_cohost'))),
                  ButtonSegment(value: 'guest', label: Text(s.t('sp_role_guest'))),
                  ButtonSegment(value: 'viewer', label: Text(s.t('sp_role_viewer'))),
                ],
                selected: {_role},
                onSelectionChanged: (v) => setState(() => _role = v.first),
              ),
              TextField(
                controller: _msg,
                maxLength: 300,
                maxLines: 2,
                decoration: InputDecoration(labelText: s.t('sp_inviteMsg')),
              ),
              FilledButton(
                key: const Key('sp-inv-send'),
                onPressed: () => Navigator.pop(context, {
                  'id': widget.streamId,
                  'user_id': _who!['id'],
                  'role': _role,
                  if (_msg.text.trim().isNotEmpty) 'message': _msg.text.trim(),
                }),
                child: Text(s.t('sp_sendInvite')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Présence aux formations en direct : mesurée par le serveur, corrigible à la main avec un motif.
class AttendanceSection extends StatefulWidget {
  const AttendanceSection({super.key, required this.streamId});
  final String streamId;
  @override
  State<AttendanceSection> createState() => _AttendanceSectionState();
}

class _AttendanceSectionState extends State<AttendanceSection> {
  Map<String, dynamic>? _data;
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      _timer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (appInForeground()) unawaited(_load());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('liveAttendance', {'id': widget.streamId}));
      if (mounted) setState(() => _data = d);
    } catch (_) {
      if (mounted) setState(() => _data = {'ready': false});
    }
  }

  Future<void> _mark(Map<String, dynamic> p, bool present) async {
    final s = S.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: present ? s.t('sp_markPresent') : s.t('sp_markAbsent'),
        keyPrefix: 'sp-att',
      ),
    );
    if (reason == null || reason.trim().length < 3 || !mounted) return;
    try {
      await AppScope.of(context).api.fn('liveAttendanceMark', {
        'id': widget.streamId,
        'user_id': p['user_id'],
        'present': present,
        'reason': reason.trim(),
      });
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _data;
    if (d == null) return const SizedBox.shrink();
    if (d['ready'] != true) return Text(s.t('sp_attendanceLater'));
    final people = jsonList(d['people']);
    final present = people.where((p) => p['present'] == true).length;
    final minutes = ((asIntOrNull(d['duration']) ?? 0) / 60).round();
    return ListGroup(
      title: s.t('sp_attendance'),
      footer: s.t('sp_attendanceSummary', {
        'p': '$present',
        'n': '${people.length}',
        'min': '$minutes',
        'pct': '${d['presence_pct'] ?? ''}',
      }),
      children: [
        if (people.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(s.t('sp_noAttendance'))),
        for (final p in people)
          CompactTile(
            key: Key('sp-att-${p['user_id']}'),
            icon: p['present'] == true ? Icons.check_circle : Icons.radio_button_unchecked,
            title: '${p['full_name'] ?? ''}',
            subtitle: [
              s.t('sp_min', {'n': '${((asIntOrNull(p['seconds']) ?? 0) / 60).round()}'}),
              if (p['mark'] != null) s.t('sp_marked'),
            ].join(' · '),
            trailing: TextButton(
              key: Key('sp-att-mark-${p['user_id']}'),
              onPressed: () => _mark(p, p['present'] != true),
              child: Text(p['present'] == true ? s.t('sp_setAbsent') : s.t('sp_setPresent')),
            ),
          ),
      ],
    );
  }
}

/// Choix des comptes de réseaux sociaux où annoncer (direct ou rediffusion).
class AnnounceSheet extends StatefulWidget {
  const AnnounceSheet({super.key, required this.channels});
  final List<Map<String, dynamic>> channels;
  @override
  State<AnnounceSheet> createState() => _AnnounceSheetState();
}

class _AnnounceSheetState extends State<AnnounceSheet> {
  final _picked = <String>{};
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('sp2_announce'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('sp2_announceHint')),
          for (final c in widget.channels)
            CheckboxListTile(
              key: Key('sp-ch-${c['id']}'),
              contentPadding: EdgeInsets.zero,
              value: _picked.contains('${c['id']}'),
              onChanged: (v) => setState(() => v == true ? _picked.add('${c['id']}') : _picked.remove('${c['id']}')),
              title: Text('${c['account_name'] ?? ''}'),
              subtitle: Text('${c['network'] ?? ''}'),
            ),
          FilledButton(
            key: const Key('sp-announce-go'),
            onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked.toList()),
            child: Text(s.t('sp2_publishNow')),
          ),
        ],
      ),
    );
  }
}

/// Après le direct : annoncer la rediffusion, l'envoyer sur une page Facebook.
class ReplaySection extends StatefulWidget {
  const ReplaySection({super.key, required this.streamId});
  final String streamId;
  @override
  State<ReplaySection> createState() => _ReplaySectionState();
}

class _ReplaySectionState extends State<ReplaySection> {
  Map<String, dynamic>? _board;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final b = jsonMap(await AppScope.of(context).api.fn('studioBoard'));
          if (mounted) setState(() => _board = b);
        } catch (_) {}
      }());
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> args, String done) async {
    try {
      await AppScope.of(context).api.fn(fn, args);
      if (mounted) _snack(context, S.of(context).t(done));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    if (b == null) return const SizedBox.shrink();
    final channels = jsonList(b['channels']);
    final pages = jsonList(b['facebook_pages']);
    if ((b['can_announce'] != true || channels.isEmpty) && pages.isEmpty) return const SizedBox.shrink();
    return ListGroup(
      title: s.t('sp2_replayTitle'),
      children: [
        if (b['can_announce'] == true && channels.isNotEmpty)
          CompactTile(
            key: const Key('sp-replay-announce'),
            icon: Icons.campaign_outlined,
            title: s.t('sp2_announceReplay'),
            onTap: () async {
              final ids = await showModalBottomSheet<List<String>>(
                context: context,
                isScrollControlled: true,
                builder: (_) => AnnounceSheet(channels: channels),
              );
              if (ids == null || ids.isEmpty || !context.mounted) return;
              await _run('studioAnnounce', {'id': widget.streamId, 'what': 'replay', 'channel_ids': ids}, 'sp2_announced');
            },
          ),
        for (final p in pages)
          CompactTile(
            key: Key('sp-replay-fb-${p['id']}'),
            icon: Icons.facebook,
            title: s.t('sp2_replayFacebook', {'page': '${p['account_name'] ?? 'Facebook'}'}),
            onTap: () => _run('studioReplayFacebook', {'id': widget.streamId, 'channel_id': p['id']}, 'sp2_sentFacebook'),
          ),
      ],
    );
  }
}
