// Studio des directs côté équipe dans l'application (propriétaire, 09/12/2026 : marketing et
// directs). Mêmes fonctions et mêmes règles que /admin/directs du site : studioBoard (directs,
// diffusions), studioSave (créer un direct, toujours en brouillon ou programmé), studioSync (état
// réel chez Cloudflare), studioEnd (terminer), studioCameraLink (diffuser avec la caméra d'un
// téléphone : la page caméra du site s'ouvre dans le navigateur, lien signé de courte durée),
// studioComments / studioCommentModerate (masquer, épingler). Équipe des directs (administration,
// responsables académique, commercial et marketing) ; le serveur refait le contrôle.
// Selon l'appareil (lib/core/capabilities.dart, propriétaire 10/12/2026) : téléphone et tablette
// diffusent avec leur caméra et leur micro ; l'ordinateur diffuse par OBS ou un autre logiciel ou
// appareil externe (clés de diffusion, profil OBS) ; la télévision et la montre n'ont pas de studio.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/capabilities.dart';
import '../core/json.dart';
import 'live_camera_screen.dart';
import '../ui/dashboard.dart';
import '../core/live_sync.dart';
import 'studio_more.dart';
import '../ui/text_prompt.dart';

const kStudioRoles = {'admin', 'academic_manager', 'commercial_manager', 'marketing_manager'};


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
      final d = jsonMap(await AppScope.of(context).api.fn('studioBoard'));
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
    final streams = jsonList(b?['streams']);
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
        AdaptiveListGroup(children: [for (final x in items)
          ListTile(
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
            )]),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('std_title')),
        actions: [
          TextButton.icon(
            key: const Key('std-programs'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const StudioProgramsScreen()),
            ),
            icon: const Icon(Icons.event_note),
            label: Text(s.t('sp_programs')),
          ),
        ],
      ),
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
  // Direct, formation (session, accès des inscrits) ou événement : comme le site.
  String _kind = 'direct';
  Map<String, dynamic>? _targets;
  String? _formation;
  String? _session;
  String? _event;
  List<Map<String, dynamic>> _sessions = const [];

  Future<void> _loadTargets() async {
    if (_targets != null) return;
    try {
      final t = jsonMap(await AppScope.of(context).api.fn('studioButtonTargets'));
      if (mounted) setState(() => _targets = t);
    } catch (_) {
      if (mounted) setState(() => _targets = {});
    }
  }

  Future<void> _loadSessions(String formation) async {
    try {
      final r = await AppScope.of(context).api.fn('trainingSessions', {'formation_id': formation});
      if (mounted) setState(() => _sessions = jsonList(r));
    } catch (_) {
      if (mounted) setState(() => _sessions = const []);
    }
  }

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
            SegmentedButton<String>(
              key: const Key('std-kind'),
              segments: [
                ButtonSegment(value: 'direct', label: Text(s.t('sp2_kind_direct'))),
                ButtonSegment(value: 'formation', label: Text(s.t('sp2_kind_formation'))),
                ButtonSegment(value: 'event', label: Text(s.t('sp2_kind_event'))),
              ],
              selected: {_kind},
              onSelectionChanged: (v) {
                setState(() {
                  _kind = v.first;
                  if (_kind != 'formation' && _visibility == 'registrants') _visibility = 'public';
                });
                if (_kind != 'direct') unawaited(_loadTargets());
              },
            ),
            if (_kind != 'direct') ...[
              const SizedBox(height: 8),
              if (_targets == null)
                const LinearProgressIndicator()
              else if (_kind == 'formation') ...[
                DropdownButtonFormField<String>(
                  key: const Key('std-formation'),
                  isExpanded: true,
                  initialValue: _formation,
                  decoration: InputDecoration(labelText: s.t('sp2_formation')),
                  items: [
                    for (final f in jsonList(_targets!['formations']))
                      DropdownMenuItem(value: '${f['id']}', child: Text('${f['label']}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _formation = v;
                      _session = null;
                      _sessions = const [];
                    });
                    if (v != null) unawaited(_loadSessions(v));
                  },
                ),
                if (_sessions.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _session,
                    decoration: InputDecoration(labelText: s.t('sp2_session')),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(s.t('sp2_allSessions'))),
                      for (final x in _sessions)
                        DropdownMenuItem<String?>(
                          value: '${x['id']}',
                          child: Text(
                            '${x['title'] ?? ''} ${dateTime(context, DateTime.tryParse('${x['starts_at'] ?? ''}'), time: false)}'.trim(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _session = v),
                  ),
              ] else
                DropdownButtonFormField<String>(
                  key: const Key('std-event'),
                  isExpanded: true,
                  initialValue: _event,
                  decoration: InputDecoration(labelText: s.t('sp2_event')),
                  items: [
                    for (final e in jsonList(_targets!['evenements']))
                      DropdownMenuItem(value: '${e['id']}', child: Text('${e['label']}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _event = v),
                ),
            ],
            const SizedBox(height: 8),
            Text(s.t('std_who')),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'public', label: Text(s.t('std_vis_public'))),
                ButtonSegment(value: 'members', label: Text(s.t('std_vis_members'))),
                if (_kind == 'formation' && _formation != null)
                  ButtonSegment(value: 'registrants', label: Text(s.t('std_vis_registrants'))),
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
                if ((_kind == 'formation' && _formation == null) || (_kind == 'event' && _event == null)) {
                  setState(() => _error = s.t('sp2_pickLinked'));
                  return;
                }
                Navigator.pop(context, {
                  'title': _title.text.trim(),
                  if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
                  'kind': _kind,
                  if (_kind == 'formation') 'formation_id': _formation,
                  if (_kind == 'formation' && _session != null) 'session_id': _session,
                  if (_kind == 'event') 'evenement_id': _event,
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
        if (!appInForeground()) return;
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
      final r = jsonMap(await AppScope.of(context).api.fn('studioSync', {'id': widget.streamId}));
      if (mounted) setState(() => _s = {..._s, ...r});
    } catch (_) {}
  }

  Future<void> _loadComments() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('studioComments', {'id': widget.streamId}));
      if (mounted) setState(() => _comments = jsonList(r['comments']));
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
    // Caméra de cet appareil, dans l'application (lib/screens/live_camera_screen.dart).
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LiveCameraScreen(streamId: widget.streamId, profile: '${_s['obs_profile'] ?? 'mobile'}'),
    ));
    if (mounted) await _sync();
  }

  Future<void> _edit() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StreamEditSheet(stream: {'id': widget.streamId, ..._s}),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('studioSave', v);
      if (!mounted) return;
      setState(() => _s = {..._s, ...v});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t('sp_saved'))));
      await _sync();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  Future<void> _publish() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('studioPublish', {'id': widget.streamId}));
      if (mounted) setState(() => _s = {..._s, 'status': r['status'] ?? 'scheduled'});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  Future<void> _replay(bool on) async {
    try {
      await AppScope.of(context).api.fn('studioReplay', {'id': widget.streamId, 'enabled': on});
      if (mounted) setState(() => _s = {..._s, 'replay_enabled': on});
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
      appBar: AppBar(
        title: Text('${_s['title'] ?? s.t('std_title')}'),
        actions: [
          if (!ended)
            IconButton(
              key: const Key('std-edit'),
              tooltip: s.t('sp_editStream'),
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _sync();
          await _loadComments();
        },
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final caps = DeviceCaps.of(context);
          final main = <Widget>[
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
            if (!ended && caps.liveCamera) ...[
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
            ],
            if (!ended) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const Key('std-stage'),
                onPressed: () => context.push('/plateau/${widget.streamId}'),
                icon: const Icon(Icons.groups_2_outlined),
                label: Text(s.t('stg_open')),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(s.t('stg_openHint'), style: t.bodySmall),
              ),
            ],
            if (!ended && caps.liveStudio) ...[
              const SizedBox(height: 8),
              BroadcastSection(streamId: widget.streamId, caps: caps),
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
            if (status == 'draft') ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const Key('std-publish'),
                onPressed: _publish,
                icon: const Icon(Icons.campaign_outlined),
                label: Text(s.t('sp_publishStream')),
              ),
            ],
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
            if (ended)
              SwitchListTile(
                key: const Key('std-replay'),
                contentPadding: EdgeInsets.zero,
                value: _s['replay_enabled'] != false,
                onChanged: _replay,
                title: Text(s.t('sp_replay')),
              ),
          ];
          final side = <Widget>[
            if (ended && _s['replay_enabled'] != false) ReplaySection(streamId: widget.streamId),
            StudioButtonsSection(streamId: widget.streamId),
            StudioParticipantsSection(streamId: widget.streamId),
            if ('${_s['formation_id'] ?? ''}'.isNotEmpty) AttendanceSection(streamId: widget.streamId),
            const SizedBox(height: 12),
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
          ];
          if (wide) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: main)),
                  const SizedBox(width: 20),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: side)),
                ]),
              ],
            );
          }
          return ListView(padding: const EdgeInsets.all(16), children: [...main, const SizedBox(height: 12), ...side]);
        }),
      ),
    );
  }
}

/// Diffusion d'un direct dans l'application (10/12/2026, auparavant sur le site) :
/// clés OBS / Larix (studioIngest, montrées à la demande, masquées par défaut, copiables) et
/// relais vers les réseaux (studioOutputAdd, studioOutputToggle, studioOutputRemove). Équipe des
/// directs seulement (le serveur vérifie). Une clé collée part au serveur et n'est jamais réaffichée.
class BroadcastSection extends StatefulWidget {
  const BroadcastSection({super.key, required this.streamId, required this.caps});
  final String streamId;

  /// Les clés de diffusion et le profil OBS ne servent que sur un ordinateur.
  final DeviceCaps caps;
  @override
  State<BroadcastSection> createState() => _BroadcastSectionState();
}

const kOutputNetworks = ['youtube', 'facebook', 'instagram', 'tiktok', 'x', 'linkedin', 'twitch', 'kick', 'dailymotion', 'rumble', 'other'];

class _BroadcastSectionState extends State<BroadcastSection> {
  List<Map<String, dynamic>> _outputs = const [];
  String _obs = '';
  Map<String, dynamic> _board = const {};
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
      final b = jsonMap(await AppScope.of(context).api.fn('studioBoard'));
      final st = jsonList(b['streams']).where((x) => x['id'] == widget.streamId).firstOrNull;
      if (mounted) {
        setState(() {
          _board = b;
          _outputs = jsonList(st?['outputs']);
          _obs = '${b['obs_profile'] ?? ''}';
        });
      }
    } catch (_) {}
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _run(String fn, Map<String, dynamic> body, String done) async {
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _say(done);
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Future<void> _keys() async {
    try {
      final k = jsonMap(await AppScope.of(context).api.fn('studioIngest', {'id': widget.streamId}));
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (_) => _KeysDialog(keys: k));
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Future<void> _add() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _OutputSheet(),
    );
    if (v == null || !mounted) return;
    await _run('studioOutputAdd', {'stream_id': widget.streamId, ...v}, S.of(context).t('std_outAdded'));
  }

  /// Clé d'un relais enregistré à renouveler : collée ici, envoyée au serveur, jamais réaffichée.
  Future<void> _renewKey(Map<String, dynamic> d) async {
    final s = S.of(context);
    final key = await promptText(
      context,
      title: s.t('sp2_renewKey', {'name': '${d['label'] ?? ''}'}),
      label: s.t('sp2_pasteKey'),
      obscure: true,
      keyPrefix: 'std-dest-key',
    );
    if (key == null || key.length < 4 || !mounted) return;
    await _run('destinationKey', {'id': d['id'], 'key': key, 'attach_stream_id': widget.streamId}, s.t('std_outAdded'));
  }

  Future<void> _announce() async {
    final s = S.of(context);
    final ids = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AnnounceSheet(channels: jsonList(_board['channels'])),
    );
    if (ids == null || ids.isEmpty || !mounted) return;
    await _run('studioAnnounce', {'id': widget.streamId, 'what': 'live', 'channel_ids': ids}, s.t('sp2_announced'));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final attached = {for (final o in _outputs) '${o['destination_id'] ?? ''}'};
    final dests = jsonList(_board['destinations']).where((d) => !attached.contains('${d['id']}')).toList();
    final pages = jsonList(_board['facebook_pages']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_board['can_announce'] == true && jsonList(_board['channels']).isNotEmpty) ...[
          FilledButton.tonalIcon(
            key: const Key('std-announce'),
            onPressed: _announce,
            icon: const Icon(Icons.campaign_outlined),
            label: Text(s.t('sp2_announce')),
          ),
          const SizedBox(height: 8),
        ],
        if (widget.caps.liveEncoder) ...[
          OutlinedButton.icon(
            key: const Key('std-keys'),
            onPressed: _keys,
            icon: const Icon(Icons.key),
            label: Text(s.t('std_keys')),
          ),
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('std_keysHint'), style: t.bodySmall)),
          ObsProfileCard(profile: _obs),
          const SizedBox(height: 12),
        ],
        // Revue des écrans (29/12/2026) : avec un texte agrandi, le bouton passe sous le titre au
        // lieu d'écraser le titre en une colonne d'une lettre.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(s.t('std_outputs'), style: t.titleSmall),
            TextButton.icon(
              key: const Key('std-out-add'),
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: Text(s.t('std_outAdd')),
            ),
          ],
        ),
        if (dests.isNotEmpty || pages.isNotEmpty) ...[
          Text(s.t('sp2_quickRelays'), style: t.bodySmall),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in dests)
              ActionChip(
                key: Key('std-dest-${d['id']}'),
                avatar: Icon(
                  d['key_status'] == 'ok' || d['key_status'] == 'auto' ? Icons.add_link : Icons.key_off_outlined,
                  size: 18,
                ),
                label: Text('${d['label'] ?? d['network']}'),
                onPressed: () => d['key_status'] == 'ok' || d['key_status'] == 'auto'
                    ? _run('studioAttachDestination', {'stream_id': widget.streamId, 'destination_id': d['id']},
                        s.t('std_outAdded'))
                    : _renewKey(d),
              ),
            for (final p in pages)
              ActionChip(
                key: Key('std-fb-${p['id']}'),
                avatar: const Icon(Icons.facebook, size: 18),
                label: Text('${p['account_name'] ?? 'Facebook'}'),
                onPressed: () => _run('studioOutputFacebook', {'stream_id': widget.streamId, 'channel_id': p['id']},
                    s.t('std_outAdded')),
              ),
          ]),
          const SizedBox(height: 8),
        ],
        if (_outputs.isEmpty)
          Text(s.t('std_noOutputs'), style: t.bodySmall)
        else
          for (final o in _outputs)
            SwitchListTile(
              key: Key('std-out-${o['id']}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: o['enabled'] == true,
              title: Text('${o['label'] ?? o['network']}'),
              subtitle: Text([
                '${o['network'] ?? ''}',
                if ('${o['status'] ?? ''}'.isNotEmpty) '${o['status']}',
                if ('${o['last_error'] ?? ''}'.isNotEmpty) '${o['last_error']}',
              ].join(', ')),
              secondary: IconButton(
                tooltip: s.t('std_outRemove'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(s.t('std_outRemove')),
                      content: Text('${o['label'] ?? o['network']}'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.t('std_outRemove'))),
                      ],
                    ),
                  );
                  if (ok == true) await _run('studioOutputRemove', {'id': o['id']}, s.t('std_outRemoved'));
                },
              ),
              onChanged: (v) => _run('studioOutputToggle', {'id': o['id'], 'enabled': v}, s.t('set_saved')),
            ),
      ],
    );
  }
}

class _KeysDialog extends StatefulWidget {
  const _KeysDialog({required this.keys});
  final Map<String, dynamic> keys;
  @override
  State<_KeysDialog> createState() => _KeysDialogState();
}

class _KeysDialogState extends State<_KeysDialog> {
  bool _show = false;

  Widget _row(String label, String? value, {bool secret = false}) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(secret && !_show ? '•' * 12 : value, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: s.t('ta_copy'),
        icon: const Icon(Icons.copy),
        onPressed: () {
          Clipboard.setData(ClipboardData(text: value));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('std_copied'))));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final k = widget.keys;
    return AlertDialog(
      title: Text(s.t('std_keys')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _row(s.t('std_rtmpsUrl'), '${k['rtmps_url'] ?? ''}'),
            _row(s.t('std_rtmpsKey'), '${k['rtmps_key'] ?? ''}', secret: true),
            _row(s.t('std_srtUrl'), '${k['srt_url'] ?? ''}', secret: true),
            _row(s.t('std_srtPass'), '${k['srt_passphrase'] ?? ''}', secret: true),
            Text(s.t('std_keysSecret'), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('std-keys-show'),
          onPressed: () => setState(() => _show = !_show),
          child: Text(s.t(_show ? 'std_hide' : 'std_show')),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: Text(s.t('close'))),
      ],
    );
  }
}

class _OutputSheet extends StatefulWidget {
  const _OutputSheet();
  @override
  State<_OutputSheet> createState() => _OutputSheetState();
}

class _OutputSheetState extends State<_OutputSheet> {
  final _label = TextEditingController();
  final _url = TextEditingController();
  final _key = TextEditingController();
  String _network = 'youtube';

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = _label.text.trim().isNotEmpty &&
        RegExp(r'^rtmps?://\S+$').hasMatch(_url.text.trim()) &&
        _key.text.trim().length >= 4;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('std_outAdd'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _network,
              decoration: InputDecoration(labelText: s.t('std_network')),
              items: [for (final n in kOutputNetworks) DropdownMenuItem(value: n, child: Text(n == 'other' ? s.t('std_otherNet') : n))],
              onChanged: (v) => setState(() => _network = v ?? _network),
            ),
            TextField(
              key: const Key('std-out-label'),
              controller: _label,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('std_outLabel')),
            ),
            TextField(
              key: const Key('std-out-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('std_outUrl'), hintText: 'rtmps://…'),
            ),
            TextField(
              key: const Key('std-out-key'),
              controller: _key,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('std_outKey'), helperText: s.t('std_outKeyHelp')),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('std-out-save'),
              onPressed: ok
                  ? () => Navigator.pop(context, {
                      'network': _network,
                      'label': _label.text.trim(),
                      'url': _url.text.trim(),
                      'key': _key.text.trim(),
                    })
                  : null,
              child: Text(s.t('std_outAdd')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Réglages OBS conseillés (mêmes valeurs que le site, Réglages › Diffusion) : l'ordinateur
/// diffuse avec OBS ou un autre logiciel ; ces réglages se recopient tels quels.
const kObsProfiles = <String, (String, int, int, int)>{
  'economy': ('854 × 480', 30, 1000, 96),
  'mobile': ('1280 × 720', 30, 2500, 128),
  'standard': ('1920 × 1080', 30, 4500, 128),
  'hd': ('1920 × 1080', 60, 6000, 160),
};

class ObsProfileCard extends StatelessWidget {
  const ObsProfileCard({super.key, required this.profile});
  final String profile;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = kObsProfiles[profile] ?? kObsProfiles['mobile']!;
    final text = s.t('std_obsValues', {
      'res': p.$1,
      'fps': '${p.$2}',
      'video': '${p.$3}',
      'audio': '${p.$4}',
    });
    return Card(
      key: const Key('std-obs'),
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        leading: const Icon(Icons.tune),
        title: Text(s.t('std_obsTitle')),
        subtitle: Text(text),
        trailing: IconButton(
          tooltip: s.t('ta_copy'),
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('std_copied'))));
          },
        ),
      ),
    );
  }
}
