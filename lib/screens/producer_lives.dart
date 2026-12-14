// Directs de présentation des producteurs, côté producteur (14/12/2026, plan unifié lot 3) :
// mêmes fonctions que l'espace producteur du site (programme 0105) — invitations à présenter
// ses produits en direct (accepter, refuser), passages prévus avec leur heure, lien du direct à
// partager, et mes filières (dans mes catégories). Le serveur vérifie le dossier producteur.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

class ProducerLivesSection extends StatefulWidget {
  const ProducerLivesSection({super.key});
  @override
  State<ProducerLivesSection> createState() => _ProducerLivesSectionState();
}

class _ProducerLivesSectionState extends State<ProducerLivesSection> {
  List<Map<String, dynamic>>? _items;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('myPrograms', {}));
      if (mounted) setState(() => _items = d['ready'] == false ? const [] : jsonList(d['items']));
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  Future<void> _respond(String programId, bool accept) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('programRespond', {'program_id': programId, 'accept': accept});
      if (mounted) _snack(context, s.t(accept ? 'pl_acceptedMsg' : 'pl_declinedMsg'));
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
    final items = _items;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('pl_title')),
      ListGroup(
        footer: s.t('pl_footer'),
        children: [
          if (items == null)
            const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator())
          else if (items.isEmpty)
            CompactTile(key: const Key('pl-empty'), icon: Icons.videocam_outlined, title: s.t('pl_empty'))
          else
            for (final it in items) ..._entry(context, s, it),
          CompactTile(
            key: const Key('pl-branches'),
            icon: Icons.category_outlined,
            title: s.t('pl_branches'),
            subtitle: s.t('pl_branchesHint'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProducerBranchesScreen())),
          ),
        ],
      ),
    ]);
  }

  List<Widget> _entry(BuildContext context, S s, Map<String, dynamic> it) {
    final p = jsonMap(it['program']);
    final status = '${it['status'] ?? 'pending'}';
    final open = p['status'] == 'published';
    final dates = [
      if (p['starts_on'] != null) dateTime(context, DateTime.tryParse('${p['starts_on']}'), time: false),
      if (p['ends_on'] != null) dateTime(context, DateTime.tryParse('${p['ends_on']}'), time: false),
    ].join(' → ');
    return [
      CompactTile(
        key: Key('pl-program-${it['program_id']}'),
        icon: Icons.live_tv_outlined,
        title: '${p['title'] ?? ''}',
        subtitle: [
          if ('${p['category_label'] ?? ''}'.isNotEmpty) '${p['category_label']}',
          if (dates.isNotEmpty) dates,
          s.t('pl_st_$status'),
        ].join(' · '),
      ),
      if (status == 'pending' && open)
        Padding(
          padding: const EdgeInsets.fromLTRB(56, 0, 12, 8),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
              key: Key('pl-accept-${it['program_id']}'),
              onPressed: _busy ? null : () => _respond('${it['program_id']}', true),
              child: Text(s.t('pl_accept')),
            ),
            OutlinedButton(
              key: Key('pl-decline-${it['program_id']}'),
              onPressed: _busy ? null : () => _respond('${it['program_id']}', false),
              child: Text(s.t('pl_decline')),
            ),
          ]),
        ),
      for (final pass in jsonList(it['passes'])) ...[
        CompactTile(
          key: Key('pl-pass-${pass['stream_id']}'),
          icon: pass['status'] == 'live' ? Icons.sensors : Icons.schedule,
          title: pass['status'] == 'live'
              ? s.t('pl_liveNow')
              : s.t('pl_pass', {'d': dateTime(context, DateTime.tryParse('${pass['starts_at'] ?? ''}')), 'm': '${pass['minutes'] ?? ''}'}),
          subtitle: '${pass['title'] ?? ''}',
          onTap: () => context.push('/direct/${pass['stream_id']}'),
          trailing: IconButton(
            tooltip: s.t('pl_share'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () => SharePlus.instance.share(ShareParams(text: s.t('pl_shareText', {'t': '${pass['title'] ?? ''}', 'u': '${pass['share_url'] ?? ''}'}))),
          ),
        ),
        if (status == 'accepted' && pass['status'] != 'ended')
          CompactTile(
            key: Key('pl-stage-${pass['stream_id']}'),
            icon: Icons.groups_2_outlined,
            title: s.t('stg_join'),
            subtitle: s.t('pl_stageHint'),
            onTap: () => context.push('/plateau/${pass['stream_id']}'),
          ),
      ],
    ];
  }
}

class ProducerBranchesScreen extends StatefulWidget {
  const ProducerBranchesScreen({super.key});
  @override
  State<ProducerBranchesScreen> createState() => _ProducerBranchesScreenState();
}

class _ProducerBranchesScreenState extends State<ProducerBranchesScreen> {
  Map<String, dynamic>? _d;
  final _sel = <String>{};
  Object? _error;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('producerBranches', {}));
      if (!mounted) return;
      setState(() {
        _d = d;
        _sel
          ..clear()
          ..addAll([for (final b in (d['selected'] as List? ?? const [])) '$b']);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('producerBranchesSave', {'branches': _sel.toList()});
      if (mounted) _snack(context, s.t('bm_saved'));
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
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d['ready'] == false) {
      body = Center(child: EmptyState(s.t('sp_notReady')));
    } else {
      final cats = {for (final c in (d['categories'] as List? ?? const [])) '$c'};
      final branches = jsonList(d['branches']).where((b) => cats.contains('${b['category']}')).toList();
      body = branches.isEmpty
          ? Center(child: EmptyState(s.t('pl_noBranches'), icon: Icons.category_outlined))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.t('pl_branchesHelp')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final b in branches)
                    FilterChip(
                      key: Key('pl-branch-${b['id']}'),
                      selected: _sel.contains('${b['id']}'),
                      label: Text('${b['label'] ?? ''}'),
                      onSelected: (v) => setState(() {
                        if (!v) {
                          _sel.remove('${b['id']}');
                        } else if (_sel.length < 12) {
                          _sel.add('${b['id']}');
                        }
                      }),
                    ),
                ]),
                const SizedBox(height: 16),
                FilledButton(key: const Key('pl-branches-save'), onPressed: _busy ? null : _save, child: Text(s.t('save'))),
              ],
            );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('pl_branches'))), body: body);
  }
}
