// Studio des directs côté équipe dans l'application (propriétaire, 09/12/2026 : marketing et
// directs). Mêmes fonctions et mêmes règles que /admin/directs du site : studioBoard (directs,
// diffusions), studioSave (créer un direct, toujours en brouillon ou programmé), studioSync (état
// réel chez Cloudflare), studioEnd (terminer), studioCameraLink (diffuser avec la caméra d'un
// téléphone : la page caméra du site s'ouvre dans le navigateur, lien signé de courte durée),
// studioComments / studioCommentModerate (masquer, épingler). Équipe des directs (administration,
// responsables académique, commercial et marketing) ; le serveur refait le contrôle. Les clés de
// diffusion (OBS, Larix) restent sur le site.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'staff_space.dart' show AdminOnly, openOnSite;

const kStudioRoles = {'admin', 'academic_manager', 'commercial_manager', 'marketing_manager'};

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});
  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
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
      final d = _map(await AppScope.of(context).api.fn('studioBoard'));
      if (mounted) setState(() => _board = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _create() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _NewStreamSheet(),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('studioSave', v);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('std_created'))));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    final streams = _list(b?['streams']);
    final live = streams.where((x) => x['status'] == 'live').toList();
    final coming = streams.where((x) => x['status'] == 'scheduled' || x['status'] == 'draft').toList();
    final ended = streams.where((x) => x['status'] == 'ended').take(20).toList();
    Widget group(String title, List<Map<String, dynamic>> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final x in items)
          Card(
            child: ListTile(
              key: Key('std-${x['id']}'),
              leading: Icon(
                x['status'] == 'live' ? Icons.sensors : Icons.videocam_outlined,
                color: x['status'] == 'live' ? const Color(0xFFC62828) : Brand.gold,
              ),
              title: Text('${x['title'] ?? ''}'),
              subtitle: Text([
                s.t('std_status_${x['status']}'),
                s.t('std_vis_${x['visibility']}'),
                if (x['scheduled_at'] != null) dateTime(context, DateTime.tryParse('${x['scheduled_at']}')),
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await context.push('/equipe/studio/${x['id']}', extra: x);
                if (mounted) unawaited(_load());
              },
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('std_title'))),
      floatingActionButton: b == null || b['configured'] == false
          ? null
          : FloatingActionButton.extended(
              key: const Key('std-new'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: Text(s.t('std_new')),
            ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : b == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                children: [
                  if (b['configured'] == false)
                    Padding(padding: const EdgeInsets.all(16), child: Text(s.t('std_notConfigured'))),
                  if (live.isNotEmpty) group(s.t('std_live'), live),
                  group(s.t('std_coming'), coming),
                  if (coming.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(s.t('std_noneComing'))),
                  if (ended.isNotEmpty) group(s.t('std_ended'), ended),
                ],
              ),
            ),
    );
  }
}

class _NewStreamSheet extends StatefulWidget {
  const _NewStreamSheet();
  @override
  State<_NewStreamSheet> createState() => _NewStreamSheetState();
}

class _NewStreamSheetState extends State<_NewStreamSheet> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  String _visibility = 'public';
  String _comments = 'everyone';
  DateTime? _when;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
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
            Text(s.t('std_new'), style: Theme.of(context).textTheme.titleMedium),
            TextField(
              key: const Key('std-title'),
              controller: _title,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.t('std_titleField')),
            ),
            TextField(
              controller: _desc,
              maxLines: 3,
              maxLength: 5000,
              decoration: InputDecoration(labelText: s.t('std_desc')),
            ),
            const SizedBox(height: 8),
            Text(s.t('std_who')),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'public', label: Text(s.t('std_vis_public'))),
                ButtonSegment(value: 'members', label: Text(s.t('std_vis_members'))),
              ],
              selected: {_visibility},
              onSelectionChanged: (v) => setState(() => _visibility = v.first),
            ),
            const SizedBox(height: 8),
            Text(s.t('std_commentsField')),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'everyone', label: Text(s.t('std_c_everyone'))),
                ButtonSegment(value: 'members', label: Text(s.t('std_c_members'))),
                ButtonSegment(value: 'off', label: Text(s.t('std_c_off'))),
              ],
              selected: {_comments},
              onSelectionChanged: (v) => setState(() => _comments = v.first),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(_when == null ? s.t('std_noDate') : dateTime(context, _when)),
              trailing: TextButton(onPressed: _pickDate, child: Text(s.t('std_pickDate'))),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('std-save'),
              onPressed: () {
                if (_title.text.trim().length < 2) {
                  setState(() => _error = s.t('std_titleRule'));
                  return;
                }
                Navigator.pop(context, {
                  'title': _title.text.trim(),
                  if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
                  'kind': 'direct',
                  'visibility': _visibility,
                  'comments_mode': _comments,
                  'status': _when == null ? 'draft' : 'scheduled',
                  if (_when != null) 'scheduled_at': _when!.toUtc().toIso8601String(),
                });
              },
              child: Text(s.t('std_create')),
            ),
          ],
        ),
      ),
    );
  }
}

class StudioStreamScreen extends StatefulWidget {
  const StudioStreamScreen({super.key, required this.streamId, this.stream});
  final String streamId;
  final Map<String, dynamic>? stream;
  @override
  State<StudioStreamScreen> createState() => _StudioStreamScreenState();
}

class _StudioStreamScreenState extends State<StudioStreamScreen> {
  Map<String, dynamic> _s = {};
  List<Map<String, dynamic>> _comments = const [];
  bool _started = false;
  Timer? _poll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _s = {...?widget.stream};
      unawaited(_sync());
      unawaited(_loadComments());
      _poll = Timer.periodic(const Duration(seconds: 10), (_) {
        unawaited(_sync());
        unawaited(_loadComments());
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _sync() async {
    try {
      final r = _map(await AppScope.of(context).api.fn('studioSync', {'id': widget.streamId}));
      if (mounted) setState(() => _s = {..._s, ...r});
    } catch (_) {}
  }

  Future<void> _loadComments() async {
    try {
      final r = _map(await AppScope.of(context).api.fn('studioComments', {'id': widget.streamId}));
      if (mounted) setState(() => _comments = _list(r['comments']));
    } catch (_) {}
  }

  Future<void> _moderate(Map<String, dynamic> c, String action) async {
    try {
      await AppScope.of(context).api.fn('studioCommentModerate', {
        'id': widget.streamId,
        'comment_id': c['id'],
        'action': action,
      });
      await _loadComments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  Future<void> _camera() async {
    try {
      final r = _map(await AppScope.of(context).api.fn('studioCameraLink', {'id': widget.streamId}));
      final url = '${r['url'] ?? ''}';
      if (url.startsWith('https://')) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  Future<void> _end() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.t('std_endTitle')),
        content: Text(s.t('std_endWarn')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
          FilledButton(
            key: const Key('std-end-ok'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828)),
            onPressed: () => Navigator.pop(d, true),
            child: Text(s.t('std_end')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.fn('studioEnd', {'id': widget.streamId});
      await _sync();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final status = '${_s['status'] ?? ''}';
    final ended = status == 'ended';
    final watch = '${_s['watch_url'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: Text('${_s['title'] ?? s.t('std_title')}')),
      body: RefreshIndicator(
        onRefresh: () async {
          await _sync();
          await _loadComments();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                key: const Key('std-status'),
                leading: Icon(
                  status == 'live' ? Icons.sensors : Icons.videocam_outlined,
                  color: status == 'live' ? const Color(0xFFC62828) : Brand.gold,
                ),
                title: Text(s.has('std_status_$status') ? s.t('std_status_$status') : status),
                subtitle: _s['replay_status'] == null
                    ? null
                    : Text(s.t('std_replay', {'state': '${_s['replay_status']}'})),
              ),
            ),
            if (!ended) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('std-camera'),
                onPressed: _camera,
                icon: const Icon(Icons.videocam),
                label: Text(s.t('std_camera')),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(s.t('std_cameraHint'), style: t.bodySmall),
              ),
              const SizedBox(height: 8),
              AdminOnly(
                child: OutlinedButton.icon(
                  onPressed: () => openOnSite('/admin/directs'),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(s.t('std_obs')),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/direct/${widget.streamId}'),
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(s.t('std_watch')),
                  ),
                ),
                const SizedBox(width: 8),
                if (watch.startsWith('https://'))
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => SharePlus.instance.share(ShareParams(text: '${_s['title'] ?? ''}\n$watch')),
                      icon: const Icon(Icons.share),
                      label: Text(s.t('std_share')),
                    ),
                  ),
              ],
            ),
            if (status == 'live') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('std-end'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
                onPressed: _end,
                icon: const Icon(Icons.stop_circle_outlined),
                label: Text(s.t('std_end')),
              ),
            ],
            const SizedBox(height: 20),
            Text(s.t('std_comments', {'n': '${_comments.length}'}), style: t.titleMedium),
            if (_comments.isEmpty) Text(s.t('liveNoComments')),
            for (final c in _comments)
              ListTile(
                key: Key('std-c-${c['id']}'),
                contentPadding: EdgeInsets.zero,
                leading: c['pinned'] == true ? const Icon(Icons.push_pin, color: Brand.gold) : null,
                title: Text(
                  '${c['author_name'] ?? ''}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration: c['hidden'] == true ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text('${c['body'] ?? ''}'),
                trailing: PopupMenuButton<String>(
                  key: Key('std-c-menu-${c['id']}'),
                  onSelected: (a) => _moderate(c, a),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: c['hidden'] == true ? 'unhide' : 'hide',
                      child: Text(c['hidden'] == true ? s.t('std_unhide') : s.t('std_hide')),
                    ),
                    PopupMenuItem(
                      value: c['pinned'] == true ? 'unpin' : 'pin',
                      child: Text(c['pinned'] == true ? s.t('std_unpin') : s.t('std_pin')),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
