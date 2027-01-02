// Terrain côté responsable dans l'application (propriétaire, 09/12/2026 : espace équipe natif).
// Mêmes fonctions et mêmes règles que /admin/terrain du site : fieldBoard (alertes, équipe et
// positions dans le cadre accepté, missions), fieldHandleAlert (« vu » : l'agent est prévenu ;
// « résolue » avec note), fieldSaveMission (nouvelle mission : l'agent est prévenu ; annulation),
// fieldThread / fieldSendMessage (messages avec un agent). Réservé à l'équipe d'alerte choisie
// par l'administration (field_is_staff) ; le serveur refait le contrôle.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ui/mission_photos.dart';
import '../core/phone_call.dart';
import 'route_map.dart';
import 'staff_live_map.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../ui/dashboard.dart';
import '../core/live_sync.dart';

const kFieldManagerRoles = {'admin', 'operations_manager'};


Future<void> openMap(num lat, num lng) => launchUrl(
  Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
  mode: LaunchMode.externalApplication,
);

class FieldBoardScreen extends StatefulWidget {
  const FieldBoardScreen({super.key, this.poll = true, this.startNew = false});
  final bool poll;

  /// Ouvre directement « Nouvelle mission » (action rapide de l'accueil).
  final bool startNew;
  @override
  State<FieldBoardScreen> createState() => _FieldBoardScreenState();
}

class _FieldBoardScreenState extends State<FieldBoardScreen> {
  Map<String, dynamic>? _b;
  Object? _error;
  bool _started = false;
  Timer? _timer;
  bool _openedNew = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      if (widget.poll) {
        _timer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (appInForeground()) _load();
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('fieldBoard'));
      if (mounted) {
        setState(() {
          _b = d;
          _error = null;
        });
        if (widget.startNew && !_openedNew) {
          _openedNew = true;
          unawaited(_newMission());
        }
      }
    } catch (e) {
      if (mounted && _b == null) setState(() => _error = e);
    }
  }

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _alert(Map<String, dynamic> a, String action) async {
    final s = S.of(context);
    String? note;
    if (action == 'resolve') {
      note = await showDialog<String>(
        context: context,
        builder: (_) => _TextDialog(
          title: s.t('fld_resolve'),
          label: s.t('fld_resolveNote'),
          max: 1000,
        ),
      );
      if (note == null) return;
    }
    if (!mounted) return;
    try {
      await AppScope.of(context).api.fn('fieldHandleAlert', {
        'alert_id': a['id'],
        'action': action,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      _say(action == 'ack' ? s.t('fld_acked') : s.t('fld_resolved'));
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Future<void> _newMission() async {
    final s = S.of(context);
    final agents = jsonList(_b?['agents']);
    if (agents.isEmpty) {
      _say(s.t('fld_noAgents'));
      return;
    }
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MissionSheet(agents: agents),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('fieldSaveMission', v);
      _say(s.t('fld_missionSent'));
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Future<void> _cancelMission(Map<String, dynamic> m) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn('fieldSaveMission', {
        'id': m['id'],
        'title': m['title'],
        'assignee_id': m['assignee_id'],
        'status': 'cancelled',
      });
      _say(s.t('fld_missionCancelled'));
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final open = jsonList(
      _b?['alerts'],
    ).where((a) => a['resolved_at'] == null).length;
    final admin = _b?['can_edit_settings'] == true;
    return DefaultTabController(
      length: admin ? 4 : 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('fld_title')),
          bottom: TabBar(
            tabs: [
              Tab(
                child: open == 0
                    ? Text(s.t('fld_alerts'))
                    : Badge(
                        label: Text('$open'),
                        child: Text(s.t('fld_alerts')),
                      ),
              ),
              Tab(text: s.t('fld_team')),
              Tab(text: s.t('fld_missions')),
              if (admin) Tab(key: const Key('fld-tab-livemap'), text: s.t('lm_tab')),
            ],
          ),
        ),
        body: _error != null
            ? Center(child: ErrorState(_error!, onRetry: _load))
            : _b == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  RefreshIndicator(onRefresh: _load, child: _alerts(context)),
                  RefreshIndicator(onRefresh: _load, child: _team(context)),
                  RefreshIndicator(onRefresh: _load, child: _missions(context)),
                  if (admin) const LiveMapView(),
                ],
              ),
      ),
    );
  }

  String _agentName(String? id) =>
      '${jsonList(_b?['agents']).where((a) => a['user_id'] == id).firstOrNull?['name'] ?? ''}';

  Widget _alerts(BuildContext context) {
    final s = S.of(context);
    final items = jsonList(_b?['alerts']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (items.isEmpty)
          EmptyState(s.t('fld_noAlerts'), icon: Icons.verified_user_outlined),
        for (final a in items)
          Card(
            color: a['resolved_at'] == null ? toneColor(context, Tone.bad) : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.has('fld_k_${a['kind']}') ? s.t('fld_k_${a['kind']}') : a['kind']} · ${_agentName('${a['user_id']}')}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: a['resolved_at'] == null
                          ? Status.danger(context)
                          : null,
                    ),
                  ),
                  if ('${a['body'] ?? ''}'.isNotEmpty) Text('${a['body']}'),
                  Text(
                    [
                      dateTime(
                        context,
                        DateTime.tryParse('${a['created_at'] ?? ''}'),
                      ),
                      if (a['acknowledged_at'] != null &&
                          a['resolved_at'] == null)
                        s.t('fld_seen'),
                      if (a['resolved_at'] != null) s.t('fld_resolvedAt'),
                      if ('${a['resolution'] ?? ''}'.isNotEmpty)
                        '${a['resolution']}',
                    ].join(' · '),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Colors.black87),
                  ),
                  if (a['resolved_at'] == null)
                    Wrap(
                      spacing: 8,
                      children: [
                        if (a['lat'] != null && a['lng'] != null)
                          TextButton.icon(
                            onPressed: () =>
                                openMap(a['lat'] as num, a['lng'] as num),
                            icon: const Icon(Icons.map),
                            label: Text(s.t('fld_map')),
                          ),
                        if (a['lat'] != null && a['lng'] != null)
                          RouteMapButton(lat: a['lat'], lng: a['lng'], label: _agentName('${a['user_id']}')),
                        if (a['acknowledged_at'] == null)
                          FilledButton(
                            key: Key('fld-ack-${a['id']}'),
                            onPressed: () => _alert(a, 'ack'),
                            child: Text(s.t('fld_ack')),
                          ),
                        OutlinedButton(
                          key: Key('fld-resolve-${a['id']}'),
                          onPressed: () => _alert(a, 'resolve'),
                          child: Text(s.t('fld_resolve')),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _team(BuildContext context) {
    final s = S.of(context);
    final agents = jsonList(_b?['agents']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          _b?['in_work_hours'] == true
              ? s.t('fld_inHours')
              : s.t('fld_outHours'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (agents.isEmpty)
          EmptyState(s.t('fld_noAgents'), icon: Icons.groups_outlined),
        AdaptiveListGroup(children: [for (final a in agents)
          ListTile(
              key: Key('fld-agent-${a['user_id']}'),
              leading: Icon(
                Icons.circle,
                size: 14,
                color: a['fresh'] == true
                    ? Status.success(context)
                    : Colors.grey,
              ),
              title: Text('${a['name'] ?? ''}'),
              subtitle: Text(
                [
                  if (a['consented'] != true) s.t('fld_noConsent'),
                  if (a['seen_at'] != null)
                    s.t('fld_seenAt', {
                      'at': dateTime(
                        context,
                        DateTime.tryParse('${a['seen_at']}'),
                      ),
                    }),
                  if ((a['unread'] is num) && (a['unread'] as num) > 0)
                    s.t('fld_unread', {'n': '${a['unread']}'}),
                ].join(' · '),
              ),
              trailing: Wrap(
                children: [
                  if (a['lat'] != null && a['lng'] != null)
                    IconButton(
                      tooltip: s.t('fld_map'),
                      onPressed: () =>
                          openMap(a['lat'] as num, a['lng'] as num),
                      icon: const Icon(Icons.map_outlined),
                    ),
                  if ('${a['phone'] ?? ''}'.isNotEmpty)
                    IconButton(
                      tooltip: s.t('fld_call'),
                      onPressed: () =>
                          callNumber(context, '${a['phone']}'),
                      icon: const Icon(Icons.phone),
                    ),
                  IconButton(
                    key: Key('fld-msg-${a['user_id']}'),
                    tooltip: s.t('fld_messages'),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => FieldThreadScreen(
                            agentId: '${a['user_id']}',
                            name: '${a['name'] ?? ''}',
                          ),
                        ),
                      );
                      unawaited(_load());
                    },
                    icon: const Icon(Icons.chat_bubble_outline),
                  ),
                ],
              ),
            )]),
      ],
    );
  }

  Widget _missions(BuildContext context) {
    final s = S.of(context);
    final items = jsonList(_b?['missions']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        FilledButton.icon(
          key: const Key('fld-new'),
          onPressed: _newMission,
          icon: const Icon(Icons.add_task),
          label: Text(s.t('fld_newMission')),
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          EmptyState(s.t('fld_noMissions'), icon: Icons.assignment_outlined),
        AdaptiveListGroup(children: [for (final m in items)
          ListTile(
              key: Key('fld-m-${m['id']}'),
              leading: Icon(
                m['status'] == 'in_progress'
                    ? Icons.directions_run
                    : Icons.assignment_outlined,
                color: Brand.gold,
              ),
              title: Text('${m['title'] ?? ''}'),
              subtitle: Text(
                [
                  _agentName('${m['assignee_id']}'),
                  s.has('fld_ms_${m['status']}')
                      ? s.t('fld_ms_${m['status']}')
                      : '${m['status']}',
                  if ('${m['site_label'] ?? ''}'.isNotEmpty)
                    '${m['site_label']}',
                  if (m['due_at'] != null)
                    dateTime(context, DateTime.tryParse('${m['due_at']}')),
                ].join(' · '),
              ),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${m['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                        if ('${m['report'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${m['report']}')),
                        MissionPhotos(missionId: '${m['id']}'),
                      ],
                    ),
                  ),
                ),
              ),
              trailing: m['status'] == 'planned'
                  ? IconButton(
                      key: Key('fld-cancel-${m['id']}'),
                      tooltip: s.t('fld_cancelMission'),
                      onPressed: () => _cancelMission(m),
                      icon: const Icon(Icons.cancel_outlined),
                    )
                  : null,
            )]),
      ],
    );
  }
}

class _MissionSheet extends StatefulWidget {
  const _MissionSheet({required this.agents});
  final List<Map<String, dynamic>> agents;
  @override
  State<_MissionSheet> createState() => _MissionSheetState();
}

class _MissionSheetState extends State<_MissionSheet> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _site = TextEditingController();
  String? _agent;
  DateTime? _due;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _site.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (t == null) return;
    setState(() => _due = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.t('fld_newMission'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            TextField(
              key: const Key('fld-m-title'),
              controller: _title,
              maxLength: 160,
              decoration: InputDecoration(labelText: s.t('fld_mTitle')),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('fld-m-agent'),
              initialValue: _agent,
              decoration: InputDecoration(labelText: s.t('fld_mAgent')),
              items: [
                for (final a in widget.agents)
                  DropdownMenuItem(
                    value: '${a['user_id']}',
                    child: Text('${a['name'] ?? ''}'),
                  ),
              ],
              onChanged: (v) => setState(() => _agent = v),
            ),
            TextField(
              controller: _site,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.t('fld_mSite')),
            ),
            TextField(
              controller: _desc,
              maxLines: 3,
              maxLength: 4000,
              decoration: InputDecoration(labelText: s.t('fld_mDesc')),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(
                _due == null ? s.t('fld_mNoDue') : dateTime(context, _due),
              ),
              trailing: TextButton(
                onPressed: _pick,
                child: Text(s.t('std_pickDate')),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              key: const Key('fld-m-save'),
              onPressed: () {
                if (_title.text.trim().length < 2 || _agent == null) {
                  setState(() => _error = s.t('fld_mRule'));
                  return;
                }
                Navigator.pop(context, {
                  'title': _title.text.trim(),
                  'assignee_id': _agent,
                  if (_desc.text.trim().isNotEmpty)
                    'description': _desc.text.trim(),
                  if (_site.text.trim().isNotEmpty)
                    'site_label': _site.text.trim(),
                  if (_due != null) 'due_at': _due!.toUtc().toIso8601String(),
                });
              },
              child: Text(s.t('fld_mSend')),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.max,
  });
  final String title;
  final String label;
  final int max;
  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('fld-text'),
        controller: _c,
        maxLines: 3,
        maxLength: widget.max,
        decoration: InputDecoration(labelText: widget.label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('fld-text-ok'),
          onPressed: () => Navigator.pop(context, _c.text.trim()),
          child: Text(s.t('confirm')),
        ),
      ],
    );
  }
}

class FieldThreadScreen extends StatefulWidget {
  const FieldThreadScreen({
    super.key,
    required this.agentId,
    required this.name,
  });
  final String agentId;
  final String name;
  @override
  State<FieldThreadScreen> createState() => _FieldThreadScreenState();
}

class _FieldThreadScreenState extends State<FieldThreadScreen> {
  List<Map<String, dynamic>>? _msgs;
  final _c = TextEditingController();
  bool _started = false;
  bool _sending = false;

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
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await AppScope.of(
        context,
      ).api.fn('fieldThread', {'agent_id': widget.agentId});
      if (mounted) setState(() => _msgs = jsonList(d));
    } catch (_) {
      if (mounted) setState(() => _msgs = const []);
    }
  }

  Future<void> _send() async {
    final text = _c.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await AppScope.of(
        context,
      ).api.fn('fieldSendMessage', {'agent_id': widget.agentId, 'body': text});
      _c.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final msgs = _msgs;
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: Column(
        children: [
          Expanded(
            child: msgs == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final m in msgs)
                        Align(
                          alignment: m['from_agent'] == true
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: Card(
                            color: m['from_agent'] == true
                                ? null
                                : Brand.gold.withValues(alpha: 0.2),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${m['body'] ?? ''}'),
                                  Text(
                                    dateTime(
                                      context,
                                      DateTime.tryParse(
                                        '${m['created_at'] ?? ''}',
                                      ),
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('fld-msg-input'),
                      controller: _c,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        hintText: s.t('fld_write'),
                        counterText: '',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    key: const Key('fld-msg-send'),
                    tooltip: S.of(context).t('ms_send'),
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
