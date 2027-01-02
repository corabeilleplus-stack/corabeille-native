// Espace du technicien terrain dans l'application (propriétaire, 09/12/2026 : dernier profil sans
// renvoi vers le site). Mêmes fonctions que /terrain du site : fieldHome (missions, alertes,
// messages, horaires, numéro d'urgence), fieldConsent (note d'information sur la localisation,
// version 2026-11-08), fieldMissionAct (démarrer / terminer avec compte rendu), fieldRaiseAlert
// (SOS et autres alertes, avec la position si le téléphone la donne), fieldSendMessage (à
// l'équipe). Chaque action porte un identifiant unique (client_id) : renvoyée deux fois, elle
// n'est comptée qu'une fois par le serveur. Relecture toutes les 30 s et au retour.
// Photos de mission (0121) : MissionPhotos (lib/ui/mission_photos.dart).
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/phone_call.dart';
import '../core/device.dart';
import '../core/haptics.dart';
import '../ui/mission_photos.dart';
import '../core/tracking.dart';
import 'route_map.dart';
import 'software_pending.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../core/ids.dart';
import '../ui/dashboard.dart';
import '../core/live_sync.dart';
import 'call_screen.dart' show TeamCallButton;
import 'notifications_screen.dart' show NotificationBell;
import 'field_tracking.dart' show FieldTrackingCard;
import 'staff_producer_dossier.dart' show ProducerVisitsSection;
import 'guide_screen.dart' show HelpButton;

const kFieldNoticeVersion = '2026-11-08';
const kFieldAlertKinds = [
  'sos',
  'piqures',
  'blessure',
  'agression',
  'panne',
  'incendie',
  'autre',
];



class FieldSpace extends StatefulWidget {
  const FieldSpace({super.key, this.poll = true, this.locate = true});
  final bool poll;

  /// Position jointe aux alertes (désactivée dans les essais).
  final bool locate;
  @override
  State<FieldSpace> createState() => _FieldSpaceState();
}

class _FieldSpaceState extends State<FieldSpace> with WidgetsBindingObserver {
  Map<String, dynamic>? _d;
  Object? _error;
  Timer? _timer;
  bool _busy = false;
  bool _software = false;
  final _msg = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_load());
      unawaited(_loadSoftware());
      if (widget.poll) {
        _timer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (appInForeground()) _load();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _msg.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('fieldHome'));
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && _d == null) setState(() => _error = e);
    }
  }

  /// Tuile « Logiciels » : cachée sans autorisation, ou si le serveur ne répond pas.
  Future<void> _loadSoftware() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('softwareVisible'));
      if (mounted) setState(() => _software = d['visible'] == true);
    } catch (_) {}
  }

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<bool> _act(
    String fn,
    Map<String, dynamic> body, {
    String? done,
  }) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) Haptics.success(context);
      if (done != null && mounted) _say(done);
      unawaited(_load());
      return true;
    } catch (e) {
      if (mounted) {
        Haptics.error(context);
        _say(errorText(context, e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _alert() async {
    Haptics.alert();
    final s = S.of(context);
    final v = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AlertSheet(),
    );
    if (v == null || !mounted) return;
    final pos = widget.locate ? await CourierTracker.currentPosition() : null;
    if (!mounted) return;
    await _act('fieldRaiseAlert', {
      'kind': v.$1,
      if (v.$2.isNotEmpty) 'body': v.$2,
      'lat': pos?.latitude,
      'lng': pos?.longitude,
      'client_id': newUuid(),
      'at': DateTime.now().toUtc().toIso8601String(),
    }, done: s.t('fs_alertSent'));
  }

  Future<void> _mission(Map<String, dynamic> m, String action) async {
    final s = S.of(context);
    String? report;
    if (action == 'end') {
      report = await showDialog<String>(
        context: context,
        builder: (_) => const _ReportDialog(),
      );
      if (report == null) return;
    }
    if (!mounted) return;
    await _act('fieldMissionAct', {
      'mission_id': m['id'],
      'action': action,
      if (report != null && report.isNotEmpty) 'report': report,
      'client_id': newUuid(),
      'at': DateTime.now().toUtc().toIso8601String(),
    }, done: action == 'start' ? s.t('fs_started') : s.t('fs_ended'));
  }

  Future<void> _send() async {
    final text = _msg.text.trim();
    if (text.isEmpty) return;
    final ok = await _act('fieldSendMessage', {
      'body': text,
      'client_id': newUuid(),
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    if (ok) _msg.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('space_terrain')),
        actions: const [
          HelpButton(),
          NotificationBell(),
          TeamCallButton(callContext: 'field'),
        ],
      ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : _d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body(context, _d!)),
    );
  }

  Widget _body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    if (d['is_agent'] != true) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.t('fieldNotAgent'), key: const Key('field-not-agent')),
        ],
      );
    }
    final missions = jsonList(d['missions']);
    final open = missions
        .where((m) => m['status'] == 'planned' || m['status'] == 'in_progress')
        .toList();
    final past = missions
        .where((m) => m['status'] != 'planned' && m['status'] != 'in_progress')
        .toList();
    final alerts = jsonList(d['alerts']);
    final messages = jsonList(d['messages']);
    final sos = '${d['sos_phone'] ?? ''}';
    final openAlerts = alerts.where((a) => a['resolved_at'] == null).length;
    // Mise en page (10/12/2026) : chiffres en petites cartes, puis blocs ; sur grand écran, les
    // missions à gauche, alertes et messages à droite.
    final kpis = KpiGrid(
      items: [
        Kpi(id: 'planned', label: s.t('fs_kPlanned'), value: '${open.where((m) => m['status'] == 'planned').length}', icon: Icons.event),
        Kpi(id: 'running', label: s.t('fs_kRunning'), value: '${open.where((m) => m['status'] == 'in_progress').length}', icon: Icons.play_circle_outline, urgent: open.any((m) => m['status'] == 'in_progress')),
        Kpi(id: 'alerts', label: s.t('fs_kAlerts'), value: '$openAlerts', icon: Icons.warning_amber_rounded, urgent: openAlerts > 0),
        Kpi(id: 'done', label: s.t('fs_kDone'), value: '${past.length}', icon: Icons.check_circle_outline),
      ],
    );
    final top = <Widget>[
        FilledButton.icon(
          key: const Key('fs-sos'),
          style: FilledButton.styleFrom(
            backgroundColor: Status.dangerFill,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(64),
            textStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
            ),
          ),
          onPressed: _busy ? null : _alert,
          icon: const Icon(Icons.warning_rounded, size: 30),
          label: Text(s.t('fs_alertButton')),
        ),
        if (sos.isNotEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => callNumber(context, sos),
            icon: const Icon(Icons.phone),
            label: Text(s.t('fs_callTeam')),
          ),
        ],
        const SizedBox(height: 12),
        const SoftwarePendingCard(),
        kpis,
    ];
    final follow = <Widget>[
        const SizedBox(height: 16),
        if (d['consented'] != true)
          Card(
            key: const Key('fs-notice'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('fs_noticeTitle'), style: t.titleMedium),
                  for (var i = 1; i <= 6; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(s.t('fs_notice$i')),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    s.t('fs_noticeVersion', {'v': kFieldNoticeVersion}),
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    key: const Key('fs-consent'),
                    onPressed: _busy
                        ? null
                        : () => _act('fieldConsent', {
                            'version': kFieldNoticeVersion,
                          }, done: s.t('fs_consented')),
                    child: Text(s.t('fs_accept')),
                  ),
                ],
              ),
            ),
          )
        else
          FieldTrackingCard(key: const Key('field-tracking'), home: d),
        const SizedBox(height: 12),
        // Diagnostics des ruchers, dans l'application (demandes libres et les siennes).
        Card(
          child: ListTile(
            key: const Key('field-diagnostics'),
            leading: Icon(Icons.biotech_outlined, color: goldText(context)),
            title: Text(s.t('dg_title')),
            subtitle: Text(s.t('dg_fieldHint')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/equipe/diagnostics'),
          ),
        ),
        // Logiciels installés sur place : seulement pour un compte autorisé (serveur 0248).
        if (_software)
        Card(
          child: ListTile(
            key: const Key('field-software'),
            leading: Icon(Icons.install_desktop, color: goldText(context)),
            title: Text(s.t('lgs_title')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/equipe/logiciels'),
          ),
        ),
    ];
    final missionsBlock = <Widget>[
        const ProducerVisitsSection(),
        SectionTitle(s.t('fieldMissions')),
        if (open.isEmpty) Text(s.t('fs_noMissions'), style: t.bodySmall),
        for (final m in open)
          Card(
            key: Key('mission-${m['id']}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        m['status'] == 'in_progress'
                            ? Icons.play_circle
                            : Icons.event,
                        color: Brand.gold,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${m['title'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if ('${m['site_label'] ?? ''}'.isNotEmpty)
                    Text('${m['site_label']}'),
                  if (m['due_at'] != null)
                    Text(
                      s.t('fs_due', {
                        'at': dateTime(
                          context,
                          DateTime.tryParse('${m['due_at']}'),
                        ),
                      }),
                      style: t.bodySmall,
                    ),
                  if ('${m['description'] ?? ''}'.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('${m['description']}'),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (m['site_lat'] != null && m['site_lng'] != null)
                        OutlinedButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(
                              'https://www.google.com/maps/dir/?api=1&destination=${m['site_lat']},${m['site_lng']}',
                            ),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.directions),
                          label: Text(s.t('fs_route')),
                        ),
                      if (m['site_lat'] != null && m['status'] != 'done' && m['status'] != 'cancelled')
                        RouteMapButton(lat: m['site_lat'], lng: m['site_lng'], label: '${m['site_label'] ?? m['title'] ?? ''}'),
                      if (m['status'] == 'planned' && canWorkOnThisDevice(context))
                        FilledButton(
                          key: Key('fs-start-${m['id']}'),
                          onPressed: _busy ? null : () => _mission(m, 'start'),
                          child: Text(s.t('fs_start')),
                        )
                      else if (m['status'] == 'planned')
                        Text(s.t('fs_phoneOnly'), key: Key('fs-phone-only-${m['id']}'))
                      else
                        FilledButton(
                          key: Key('fs-end-${m['id']}'),
                          onPressed: _busy ? null : () => _mission(m, 'end'),
                          child: Text(s.t('fs_end')),
                        ),
                    ],
                  ),
                  // Photos de la mission (0121) : ajoutées sur place, vues par l'équipe.
                  MissionPhotos(missionId: '${m['id']}', canAdd: m['status'] == 'in_progress'),
                ],
              ),
            ),
          ),
        if (past.isNotEmpty)
          ListGroup(
            title: s.t('fs_recent'),
            children: [
              for (final m in past.take(5))
                CompactTile(
                  icon: Icons.check_circle_outline,
                  title: '${m['title'] ?? ''}',
                  subtitle: s.has('fld_ms_${m['status']}') ? s.t('fld_ms_${m['status']}') : '${m['status']}',
                ),
            ],
          ),
    ];
    final side = <Widget>[
        if (alerts.isNotEmpty) ...[
          SectionTitle(s.t('fieldAlerts')),
          for (final a in alerts.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.warning_amber,
                color: a['resolved_at'] == null
                    ? Status.danger(context)
                    : Colors.grey,
              ),
              title: Text(
                s.has('fld_k_${a['kind']}')
                    ? s.t('fld_k_${a['kind']}')
                    : '${a['kind']}',
              ),
              subtitle: Text(
                [
                  dateTime(
                    context,
                    DateTime.tryParse('${a['created_at'] ?? ''}'),
                  ),
                  if (a['resolved_at'] != null)
                    s.t('fld_resolvedAt')
                  else if (a['acknowledged_at'] != null)
                    s.t('fld_seen')
                  else
                    s.t('fs_sent'),
                ].join(' · '),
              ),
            ),
        ],
        SectionTitle(s.t('fs_messages')),
        for (final m in messages)
          Align(
            alignment: m['mine'] == true
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: Card(
              color: m['mine'] == true
                  ? Brand.gold.withValues(alpha: 0.2)
                  : null,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m['body'] ?? ''}'),
                    Text(
                      dateTime(
                        context,
                        DateTime.tryParse('${m['created_at'] ?? ''}'),
                      ),
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('fs-msg-input'),
                controller: _msg,
                maxLength: 2000,
                decoration: InputDecoration(
                  hintText: s.t('fs_write'),
                  counterText: '',
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            IconButton(
              key: const Key('fs-msg-send'),
              tooltip: S.of(context).t('ms_send'),
              onPressed: _busy ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 900) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...top, ...missionsBlock]),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 2,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...follow, ...side]),
                  ),
                ],
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [...top, ...follow, ...missionsBlock, ...side],
        );
      },
    );
  }
}

class _AlertSheet extends StatefulWidget {
  const _AlertSheet();
  @override
  State<_AlertSheet> createState() => _AlertSheetState();
}

class _AlertSheetState extends State<_AlertSheet> {
  String _kind = 'sos';
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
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
              s.t('fs_alertWhat'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in kFieldAlertKinds)
                  ChoiceChip(
                    key: Key('fs-kind-$k'),
                    label: Text(s.t('fld_k_$k')),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            TextField(
              key: const Key('fs-alert-body'),
              controller: _c,
              maxLength: 1000,
              maxLines: 3,
              decoration: InputDecoration(labelText: s.t('fs_alertBody')),
            ),
            Text(
              s.t('fs_alertPosition'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('fs-alert-send'),
              style: FilledButton.styleFrom(
                backgroundColor: Status.dangerFill,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, (_kind, _c.text.trim())),
              child: Text(s.t('fs_alertSend')),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog();
  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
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
      title: Text(s.t('fs_end')),
      content: TextField(
        key: const Key('fs-report'),
        controller: _c,
        maxLines: 4,
        maxLength: 4000,
        decoration: InputDecoration(labelText: s.t('fs_report')),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('fs-report-ok'),
          onPressed: () => Navigator.pop(context, _c.text.trim()),
          child: Text(s.t('fs_end')),
        ),
      ],
    );
  }
}
