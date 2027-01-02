// Comptes de l'équipe dans l'application (propriétaire, 10/12/2026 : « tout doit être natif »).
// Administration seulement (vérifié par le serveur). Quatre onglets, mêmes fonctions que
// /admin/reglages (Comptes et Sécurité) :
// - Invitations : listInvitations, createInvitation (lien envoyé par e-mail et WhatsApp, et
//   partageable depuis le téléphone), revokeInvitation.
// - Mandats : staffPolicyBoard (mandats en cours et à venir), mandateExtend (nouvelle date de fin).
// - Demandes de tâches : taskRequestsPending, taskRequestReview (accepter ou refuser).
// - Membres : adminUsers (comptes, profils, activité), adminSetUserStatus (suspendre, réactiver),
//   adminRevokeRole (retirer le profil), adminCloseAccount (fermer, e-mail à recopier).
// - Sécurité : staffSecBoard, staffSecSaveRules (exigences par rôle, délais), staffPlaceSave
//   (lieux de travail, position du téléphone), staffPlaceDecide (demandes en attente).
// Chaque décision demande la confirmation d'identité (empreinte, visage ou confirmation).
import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/haptics.dart';
import '../core/identity.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../core/json.dart';
import '../ui/reason_dialog.dart';
import 'staff_security_watch.dart';
import 'staff_security_center.dart';
import 'package:go_router/go_router.dart';
import 'staff_tasks_admin.dart';

const kAccountTabs = ['membres', 'invitations', 'mandats', 'taches', 'lieux', 'surveillance'];
const kInvitableRoles = [
  'academic_manager',
  'commercial_manager',
  'shop_manager',
  'field_technician',
  'trainer',
  'marketing_manager',
  'operations_manager',
  'member',
  'partner',
  'ambassador',
  'courier',
  'producer',
  'accountant',
];

class TeamAccountsScreen extends StatefulWidget {
  const TeamAccountsScreen({super.key, this.tab});
  final String? tab;
  @override
  State<TeamAccountsScreen> createState() => _TeamAccountsScreenState();
}

class _TeamAccountsScreenState extends State<TeamAccountsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: kAccountTabs.length,
    vsync: this,
    initialIndex: kAccountTabs.contains(widget.tab) ? kAccountTabs.indexOf(widget.tab!) : 0,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('ta_title')),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final k in kAccountTabs) Tab(key: Key('ta-tab-$k'), text: s.t('ta_tab_$k'))],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_Members(), _Invitations(), _Mandates(), _TaskRequests(), _Security(), SecurityWatchView()],
      ),
    );
  }
}

/// Appelle une fonction après confirmation d'identité ; rend le résultat, ou null.
Future<dynamic> _confirmed(BuildContext context, String fn, Map<String, dynamic> body, String done) async {
  final s = S.of(context);
  final api = AppScope.of(context).api;
  final messenger = ScaffoldMessenger.of(context);
  if (!await confirmIdentity(context)) {
    messenger.showSnackBar(SnackBar(content: Text(s.t('id_refused'))));
    return null;
  }
  try {
    final r = await api.fn(fn, body);
    if (context.mounted) Haptics.success(context);
    messenger.showSnackBar(SnackBar(content: Text(done)));
    return r ?? true;
  } catch (e) {
    if (context.mounted) {
      Haptics.error(context);
      messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
    return null;
  }
}

/// Onglet qui charge une fonction et affiche une liste (rechargement en tirant vers le bas).
abstract class _Loader<T extends StatefulWidget> extends State<T> with AutomaticKeepAliveClientMixin {
  dynamic data;
  Object? error;
  bool started = false;
  String get fn;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      unawaited(load());
    }
  }

  Future<void> load() async {
    try {
      final r = await AppScope.of(context).api.fn(fn);
      if (mounted) {
        setState(() {
          data = r;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  List<Widget> content(BuildContext context);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: error != null && data == null
            ? [ErrorState(error!, onRetry: load)]
            : data == null
            ? [const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))]
            : content(context),
      ),
    );
  }
}

String _who(Map<String, dynamic> x) {
  final name = '${x['full_name'] ?? ''}'.trim();
  final email = '${x['email'] ?? ''}'.trim();
  return name.isNotEmpty ? name : email;
}

// ───────────────────────────── Invitations ─────────────────────────────

class _Invitations extends StatefulWidget {
  const _Invitations();
  @override
  State<_Invitations> createState() => _InvitationsState();
}

class _InvitationsState extends _Loader<_Invitations> {
  @override
  String get fn => 'listInvitations';
  bool _all = false;

  Future<void> _invite() async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _InviteSheet(),
    );
    if (r == null || !mounted) return;
    final s = S.of(context);
    final res = await _confirmed(context, 'createInvitation', r, s.t('ta_invited'));
    if (res == null || !mounted) return;
    final url = '${jsonMap(res)['invite_url'] ?? ''}';
    await load();
    if (url.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('ta_linkTitle')),
        content: SelectableText(url),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: url)),
            child: Text(s.t('ta_copy')),
          ),
          FilledButton.icon(
            onPressed: () => SharePlus.instance.share(ShareParams(text: url)),
            icon: const Icon(Icons.share),
            label: Text(s.t('ta_share')),
          ),
        ],
      ),
    );
  }

  @override
  List<Widget> content(BuildContext context) {
    final s = S.of(context);
    final rows = [for (final x in jsonList(data)) x];
    final list = [
      for (final x in rows)
        if (_all || jsonMap(x['value'])['status'] == 'pending') x,
    ];
    return [
      Row(
        children: [
          Expanded(
            child: FilterChip(
              key: const Key('ta-inv-all'),
              label: Text(s.t('ta_showAll')),
              selected: _all,
              onSelected: (v) => setState(() => _all = v),
            ),
          ),
          FilledButton.icon(
            key: const Key('ta-invite'),
            onPressed: _invite,
            icon: const Icon(Icons.person_add_alt),
            label: Text(s.t('ta_invite')),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (list.isEmpty)
        EmptyState(s.t('ta_noInvites'), icon: Icons.mail_outline)
      else
        ListGroup(
          children: [
            for (final x in list)
              Builder(
                builder: (context) {
                  final v = jsonMap(x['value']);
                  final name = '${v['first_name'] ?? ''} ${v['last_name'] ?? ''}'.trim();
                  final pending = v['status'] == 'pending';
                  return CompactTile(
                    key: Key('ta-inv-${x['id']}'),
                    icon: pending ? Icons.mail_outline : Icons.drafts_outlined,
                    title: name.isEmpty ? '${v['email']}' : '$name (${v['email']})',
                    subtitle: [
                      s.t('role_${v['role']}'),
                      s.t('ta_inv_${v['status']}'),
                      if (pending)
                        s.t('ta_until', {
                          'date': dateTime(context, DateTime.tryParse('${v['expires_at'] ?? ''}'), time: false),
                        }),
                    ].join(', '),
                    trailing: pending
                        ? IconButton(
                            key: Key('ta-revoke-${x['id']}'),
                            tooltip: s.t('ta_revoke'),
                            icon: const Icon(Icons.block),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: Text(s.t('ta_revokeTitle')),
                                  content: Text('${v['email']}'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
                                    FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.t('ta_revoke'))),
                                  ],
                                ),
                              );
                              if (ok != true || !context.mounted) return;
                              final r = await _confirmed(context, 'revokeInvitation', {'id': x['id']}, s.t('ta_revoked'));
                              if (r != null) await load();
                            },
                          )
                        : const SizedBox.shrink(),
                  );
                },
              ),
          ],
        ),
    ];
  }
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet();
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _email = TextEditingController();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  String _role = 'shop_manager';
  bool _mandate = false;
  DateTime? _start;
  DateTime? _end;

  @override
  void dispose() {
    for (final c in [_email, _first, _last, _phone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial) => showDatePicker(
    context: context,
    initialDate: initial ?? DateTime.now(),
    firstDate: DateTime.now().subtract(const Duration(days: 1)),
    lastDate: DateTime.now().add(const Duration(days: 3650)),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim()) &&
        (!_mandate || (_start != null && _end != null && _end!.isAfter(_start!)));
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('ta_invite'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ta-f-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: s.t('ta_fEmail')),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('ta-f-role'),
              initialValue: _role,
              decoration: InputDecoration(labelText: s.t('ta_fRole')),
              items: [for (final r in kInvitableRoles) DropdownMenuItem(value: r, child: Text(s.t('role_$r')))],
              onChanged: (v) => setState(() => _role = v ?? _role),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: TextField(controller: _first, decoration: InputDecoration(labelText: s.t('ta_fFirst')))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _last, decoration: InputDecoration(labelText: s.t('ta_fLast')))),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: s.t('ta_fPhone')),
            ),
            const SizedBox(height: 8),
            TextField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: s.t('ta_fNote'))),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _mandate,
              title: Text(s.t('ta_fMandate')),
              subtitle: Text(s.t('ta_fMandateHelp')),
              onChanged: (v) => setState(() => _mandate = v),
            ),
            if (_mandate)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await _pick(_start);
                        if (d != null) setState(() => _start = d);
                      },
                      child: Text(_start == null ? s.t('ta_fStart') : dateTime(context, _start, time: false)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await _pick(_end ?? _start);
                        if (d != null) setState(() => _end = d);
                      },
                      child: Text(_end == null ? s.t('ta_fEnd') : dateTime(context, _end, time: false)),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('ta-f-send'),
              onPressed: !valid
                  ? null
                  : () => Navigator.pop(context, {
                      'email': _email.text.trim(),
                      'role': _role,
                      if (_first.text.trim().isNotEmpty) 'first_name': _first.text.trim(),
                      if (_last.text.trim().isNotEmpty) 'last_name': _last.text.trim(),
                      if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
                      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                      'term_kind': _mandate ? 'mandate' : 'permanent',
                      if (_mandate) 'starts_at': _start!.toUtc().toIso8601String(),
                      if (_mandate) 'ends_at': _end!.toUtc().toIso8601String(),
                    }),
              child: Text(s.t('ta_send')),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── Mandats ─────────────────────────────

class _Mandates extends StatefulWidget {
  const _Mandates();
  @override
  State<_Mandates> createState() => _MandatesState();
}

class _MandatesState extends _Loader<_Mandates> {
  @override
  String get fn => 'staffPolicyBoard';

  @override
  List<Widget> content(BuildContext context) {
    final s = S.of(context);
    final d = jsonMap(data);
    if (d['ready'] == false) return [EmptyState(s.t('ta_notReady'))];
    final soon = DateTime.now().add(const Duration(days: 14));
    final list = [
      for (final m in jsonList(d['mandates']))
        if (m['status'] == 'active' || m['status'] == 'scheduled') m,
    ];
    if (list.isEmpty) return [EmptyState(s.t('ta_noMandates'), icon: Icons.event_available)];
    return [
      ListGroup(
        footer: s.t('ta_mandatesHelp'),
        children: [
          for (final m in list)
            Builder(
              builder: (context) {
                final end = DateTime.tryParse('${m['ends_at'] ?? ''}');
                final ending = m['status'] == 'active' && end != null && end.isBefore(soon);
                return CompactTile(
                  key: Key('ta-mandate-${m['id']}'),
                  icon: ending ? Icons.event_busy : Icons.event_available,
                  title: _who(m),
                  subtitle: [
                    s.t('role_${m['role']}'),
                    s.t('ta_m_${m['status']}'),
                    s.t('ta_endsOn', {'date': dateTime(context, end, time: false)}),
                  ].join(', '),
                  trailing: TextButton(
                    key: Key('ta-extend-${m['id']}'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: (end ?? DateTime.now()).add(const Duration(days: 30)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 3650)),
                        helpText: s.t('ta_newEnd'),
                      );
                      if (picked == null || !context.mounted) return;
                      final r = await _confirmed(context, 'mandateExtend', {
                        'mandate_id': m['id'],
                        'ends_at': DateTime(picked.year, picked.month, picked.day, 23, 59).toUtc().toIso8601String(),
                      }, s.t('ta_extended'));
                      if (r != null) await load();
                    },
                    child: Text(s.t('ta_extend')),
                  ),
                );
              },
            ),
        ],
      ),
    ];
  }
}

// ───────────────────────────── Demandes de tâches ─────────────────────────────

class _TaskRequests extends StatefulWidget {
  const _TaskRequests();
  @override
  State<_TaskRequests> createState() => _TaskRequestsState();
}

class _TaskRequestsState extends _Loader<_TaskRequests> {
  @override
  String get fn => 'taskRequestsPending';

  Future<void> _decide(Map<String, dynamic> x, bool accept) async {
    final s = S.of(context);
    String? note;
    if (!accept) {
      note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(title: s.t('ta_refuse'), optional: true),
      );
      if (note == null) return;
    }
    if (!mounted) return;
    final r = await _confirmed(context, 'taskRequestReview', {
      'task_id': x['id'],
      'accept': accept,
      if (note != null && note.isNotEmpty) 'note': note,
    }, s.t(accept ? 'ta_accepted' : 'ta_refused'));
    if (r != null) await load();
  }

  @override
  List<Widget> content(BuildContext context) {
    final s = S.of(context);
    final list = jsonList(data);
    return [
      const DelegateTaskSection(),
      SectionTitle(s.t('ta_tab_tasks')),
      if (list.isEmpty) EmptyState(s.t('ta_noTaskRequests'), icon: Icons.assignment_turned_in_outlined),
      for (final x in list)
        Card(
          key: Key('ta-task-${x['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${x['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(s.t('ta_taskAsk', {
                  'who': '${x['requested_by_name'] ?? x['assigned_to_name'] ?? ''}',
                  'from': s.t('task_st_${x['status']}'),
                  'to': s.t('task_st_${x['requested_status']}'),
                })),
                if ('${x['request_note'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('« ${x['request_note']} »', style: Theme.of(context).textTheme.bodySmall),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(key: Key('ta-task-no-${x['id']}'), onPressed: () => _decide(x, false), child: Text(s.t('ta_refuse'))),
                    const SizedBox(width: 8),
                    FilledButton(key: Key('ta-task-ok-${x['id']}'), onPressed: () => _decide(x, true), child: Text(s.t('ta_accept'))),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

// ───────────────────────────── Membres ─────────────────────────────

class _Members extends StatefulWidget {
  const _Members();
  @override
  State<_Members> createState() => _MembersState();
}

class _MembersState extends _Loader<_Members> {
  @override
  String get fn => 'adminUsers';
  final _q = TextEditingController();
  bool _teamOnly = true;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  static const _memberRoles = {'member', 'user'};

  Future<String?> _reason(String title, {String? emailToCopy}) => showDialog<String>(
    context: context,
    builder: (_) => ReasonDialog(title: title, emailToCopy: emailToCopy),
  );

  Future<void> _actions(Map<String, dynamic> u) async {
    final s = S.of(context);
    final roles = [for (final r in (u['roles'] as List? ?? const [])) '$r'];
    final profile = roles.where((r) => !_memberRoles.contains(r)).toList();
    final suspended = u['status'] == 'suspended';
    final closed = u['status'] == 'closed';
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(_who(u)), subtitle: Text('${u['email'] ?? ''}')),
            ListTile(
              key: const Key('ta-u-history'),
              leading: const Icon(Icons.history),
              title: Text(s.t('uh_view')),
              onTap: () => Navigator.pop(c, 'history'),
            ),
            if (!closed)
              ListTile(
                key: const Key('ta-u-points'),
                leading: const Icon(Icons.stars_outlined),
                title: Text(s.t('loa_title')),
                onTap: () => Navigator.pop(c, 'points'),
              ),
            if (!closed)
              ListTile(
                key: const Key('ta-u-status'),
                leading: Icon(suspended ? Icons.play_circle_outline : Icons.pause_circle_outline),
                title: Text(s.t(suspended ? 'ta_reactivate' : 'ta_suspend')),
                onTap: () => Navigator.pop(c, 'status'),
              ),
            if (profile.isNotEmpty && !closed)
              ListTile(
                key: const Key('ta-u-revoke'),
                leading: const Icon(Icons.person_remove_outlined),
                title: Text(s.t('ta_revokeRole', {'role': s.t('role_${profile.first}')})),
                onTap: () => Navigator.pop(c, 'revoke'),
              ),
            if (!closed)
              ListTile(
                key: const Key('ta-u-close'),
                leading: const Icon(Icons.no_accounts_outlined),
                title: Text(s.t('ta_close')),
                onTap: () => Navigator.pop(c, 'close'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'history') {
      await context.push(Uri(path: '/equipe/comptes/${u['id']}', queryParameters: {'nom': _who(u)}).toString());
      return;
    }
    if (choice == 'points') {
      await adjustPoints(context, '${u['id']}');
      return;
    }
    dynamic r;
    switch (choice) {
      case 'status':
        final why = suspended ? '' : await _reason(s.t('ta_suspend'));
        if (why == null || !mounted) return;
        r = await _confirmed(context, 'adminSetUserStatus', {
          'user_id': u['id'],
          'status': suspended ? 'active' : 'suspended',
          if (why.isNotEmpty) 'reason': why,
        }, s.t('set_saved'));
      case 'revoke':
        final why = await _reason(s.t('ta_revokeRole', {'role': s.t('role_${profile.first}')}));
        if (why == null || !mounted) return;
        r = await _confirmed(context, 'adminRevokeRole', {'user_id': u['id'], 'reason': why}, s.t('set_saved'));
      case 'close':
        final why = await _reason(s.t('ta_close'), emailToCopy: '${u['email'] ?? ''}');
        if (why == null || !mounted) return;
        r = await _confirmed(context, 'adminCloseAccount', {
          'user_id': u['id'],
          'reason': why,
          'confirm_email': '${u['email'] ?? ''}',
        }, s.t('ta_closed'));
    }
    if (r != null) await load();
  }

  @override
  List<Widget> content(BuildContext context) {
    final s = S.of(context);
    final d = jsonMap(data);
    final q = _q.text.trim().toLowerCase();
    final users = [
      for (final u in jsonList(d['users']))
        if ((!_teamOnly || (u['roles'] as List? ?? const []).any((r) => !_memberRoles.contains('$r'))) &&
            (q.isEmpty ||
                '${u['full_name'] ?? ''} ${u['email'] ?? ''} ${u['phone'] ?? ''}'.toLowerCase().contains(q)))
          u,
    ];
    return [
      const NameRequestsSection(),
      KpiGrid(
        items: [
          Kpi(id: 'registered', label: s.t('ta_registered'), value: '${d['registered'] ?? 0}', icon: Icons.people_outline),
          Kpi(id: 'online', label: s.t('ta_online'), value: '${d['online_now'] ?? 0}', icon: Icons.wifi_tethering),
          Kpi(id: 'active7', label: s.t('ta_active7'), value: '${d['active_7d'] ?? 0}', icon: Icons.trending_up),
          Kpi(id: 'suspended', label: s.t('ta_suspended'), value: '${d['suspended'] ?? 0}', icon: Icons.pause_circle_outline),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('ta-u-search'),
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: s.t('ta_search')),
      ),
      const SizedBox(height: 6),
      FilterChip(
        key: const Key('ta-u-team'),
        label: Text(s.t('ta_teamOnly')),
        selected: _teamOnly,
        onSelected: (v) => setState(() => _teamOnly = v),
      ),
      const SizedBox(height: 6),
      if (users.isEmpty)
        EmptyState(s.t('ta_noUsers'), icon: Icons.person_search)
      else
        ListGroup(
          children: [
            for (final u in users.take(200))
              CompactTile(
                key: Key('ta-u-${u['id']}'),
                icon: u['status'] == 'active' ? Icons.person_outline : Icons.person_off_outlined,
                title: _who(u),
                subtitle: [
                  for (final r in (u['roles'] as List? ?? const []))
                    if (!_memberRoles.contains('$r')) s.t('role_$r'),
                  if (u['status'] != 'active') s.t('ta_st_${u['status']}'),
                  if (u['last_seen'] != null)
                    s.t('ta_seen', {'date': dateTime(context, DateTime.tryParse('${u['last_seen']}'))}),
                ].join(', '),
                onTap: () => _actions(u),
              ),
          ],
        ),
    ];
  }
}

// ───────────────────────────── Sécurité ─────────────────────────────

const kSecRoles = [
  'academic_manager',
  'commercial_manager',
  'shop_manager',
  'field_technician',
  'marketing_manager',
  'operations_manager',
  'accountant',
];

class _Security extends StatefulWidget {
  const _Security();
  @override
  State<_Security> createState() => _SecurityState();
}

class _SecurityState extends _Loader<_Security> {
  @override
  String get fn => 'staffSecBoard';
  Map<String, (bool, bool)>? _rules;
  int _grace = 7;
  int _hours = 12;
  bool _dirty = false;

  @override
  Future<void> load() async {
    await super.load();
    if (!mounted || _dirty) return;
    final d = jsonMap(data);
    final st = jsonMap(d['settings']);
    setState(() {
      _rules = {
        for (final r in kSecRoles) r: (false, false),
        for (final r in jsonList(d['rules'])) '${r['role']}': (r['require_secure'] == true, r['require_place'] == true),
      };
      _grace = asInt(st['grace_days']) == 0 ? 7 : asInt(st['grace_days']);
      _hours = asInt(st['place_valid_hours']) == 0 ? 12 : asInt(st['place_valid_hours']);
    });
  }

  Future<void> _saveRules() async {
    final s = S.of(context);
    final r = await _confirmed(context, 'staffSecSaveRules', {
      'rules': [
        for (final e in _rules!.entries)
          if (kSecRoles.contains(e.key)) {'role': e.key, 'require_secure': e.value.$1, 'require_place': e.value.$2},
      ],
      'grace_days': _grace,
      'place_valid_hours': _hours,
    }, s.t('set_saved'));
    if (r != null) {
      _dirty = false;
      await load();
    }
  }

  Future<void> _editPlace(Map<String, dynamic>? p) async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PlaceSheet(place: p),
    );
    if (v == null || !mounted) return;
    final r = await _confirmed(context, 'staffPlaceSave', v, S.of(context).t('set_saved'));
    if (r != null) await load();
  }

  @override
  List<Widget> content(BuildContext context) {
    final s = S.of(context);
    final d = jsonMap(data);
    if (d['ready'] == false) return [EmptyState(s.t('ta_notReady'))];
    final reqs = jsonList(d['requests']);
    final late = jsonList(d['not_enrolled']);
    final places = jsonList(d['places']);
    final rules = _rules ?? const <String, (bool, bool)>{};
    return [
      const SecurityLinks(),
      SectionTitle(s.t('ta_placeRequests')),
      if (reqs.isEmpty)
        Text(s.t('ta_noPlaceRequests'), key: const Key('ta-no-place'))
      else
        ListGroup(
          footer: s.t('ta_placeHelp'),
          children: [
            for (final q in reqs)
              CompactTile(
                key: Key('ta-place-${q['id']}'),
                icon: Icons.place_outlined,
                title: _who(q),
                subtitle: dateTime(context, DateTime.tryParse('${q['created_at'] ?? ''}')),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('ta-place-no-${q['id']}'),
                      tooltip: s.t('ta_refuse'),
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        final r = await _confirmed(context, 'staffPlaceDecide', {'request_id': q['id'], 'approve': false}, s.t('ta_refused'));
                        if (r != null) await load();
                      },
                    ),
                    IconButton(
                      key: Key('ta-place-ok-${q['id']}'),
                      tooltip: s.t('ta_accept'),
                      icon: const Icon(Icons.check),
                      onPressed: () async {
                        final r = await _confirmed(context, 'staffPlaceDecide', {'request_id': q['id'], 'approve': true}, s.t('ta_accepted'));
                        if (r != null) await load();
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      SectionTitle(
        s.t('ta_places'),
        trailing: TextButton.icon(
          key: const Key('ta-place-new'),
          onPressed: () => _editPlace(null),
          icon: const Icon(Icons.add_location_alt_outlined),
          label: Text(s.t('ta_placeAdd')),
        ),
      ),
      if (places.isEmpty)
        Text(s.t('ta_noPlaces'))
      else
        ListGroup(
          children: [
            for (final p in places)
              CompactTile(
                key: Key('ta-pl-${p['id']}'),
                icon: p['active'] == false ? Icons.location_off_outlined : Icons.location_on_outlined,
                title: '${p['name'] ?? ''}',
                subtitle: s.t('ta_radius', {'m': '${p['radius_m'] ?? ''}'}) +
                    (p['active'] == false ? ', ${s.t('set_off')}' : ''),
                onTap: () => _editPlace(p),
              ),
          ],
        ),
      SectionTitle(s.t('ta_rules')),
      ListGroup(
        footer: s.t('ta_rulesHelp'),
        children: [
          for (final r in kSecRoles)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(child: Text(s.t('role_$r'))),
                  FilterChip(
                    key: Key('ta-rule-secure-$r'),
                    label: Text(s.t('ta_ruleSecure')),
                    selected: rules[r]?.$1 ?? false,
                    onSelected: (v) => setState(() {
                      _rules![r] = (v, rules[r]?.$2 ?? false);
                      _dirty = true;
                    }),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    key: Key('ta-rule-place-$r'),
                    label: Text(s.t('ta_rulePlace')),
                    selected: rules[r]?.$2 ?? false,
                    onSelected: (v) => setState(() {
                      _rules![r] = (rules[r]?.$1 ?? false, v);
                      _dirty = true;
                    }),
                  ),
                ],
              ),
            ),
          ListTile(
            dense: true,
            title: Text(s.t('ta_grace', {'n': '$_grace'})),
            subtitle: Slider(
              value: _grace.toDouble(),
              min: 1,
              max: 60,
              divisions: 59,
              label: '$_grace',
              onChanged: (v) => setState(() {
                _grace = v.round();
                _dirty = true;
              }),
            ),
          ),
          ListTile(
            dense: true,
            title: Text(s.t('ta_placeHours', {'n': '$_hours'})),
            subtitle: Slider(
              value: _hours.toDouble(),
              min: 1,
              max: 72,
              divisions: 71,
              label: '$_hours',
              onChanged: (v) => setState(() {
                _hours = v.round();
                _dirty = true;
              }),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        key: const Key('ta-rules-save'),
        onPressed: _rules == null || !_dirty ? null : _saveRules,
        icon: const Icon(Icons.save_outlined),
        label: Text(s.t('save')),
      ),
      if (late.isNotEmpty) ...[
        SectionTitle(s.t('ta_notEnrolled')),
        ListGroup(
          children: [
            for (final p in late)
              CompactTile(
                icon: Icons.lock_clock_outlined,
                title: _who(p),
                subtitle: s.t('ta_dueOn', {'date': dateTime(context, DateTime.tryParse('${p['due_at'] ?? ''}'), time: false)}),
              ),
          ],
        ),
      ],
    ];
  }
}

/// Lieu de travail : nom, position (celle du téléphone, ou saisie), rayon, actif.
class _PlaceSheet extends StatefulWidget {
  const _PlaceSheet({this.place});
  final Map<String, dynamic>? place;
  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  late final _name = TextEditingController(text: '${widget.place?['name'] ?? ''}');
  late final _lat = TextEditingController(text: '${widget.place?['lat'] ?? ''}');
  late final _lng = TextEditingController(text: '${widget.place?['lng'] ?? ''}');
  late double _radius = ((widget.place?['radius_m'] as num?) ?? 150).toDouble().clamp(30, 5000);
  late bool _active = widget.place?['active'] != false;
  String? _msg;

  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lng.dispose();
    super.dispose();
  }

  Future<void> _here() async {
    final s = S.of(context);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _msg = s.t('sec_gpsOff'));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        setState(() => _msg = s.t('sec_gpsDenied'));
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 30)),
      );
      setState(() {
        _lat.text = p.latitude.toStringAsFixed(6);
        _lng.text = p.longitude.toStringAsFixed(6);
        _msg = s.t('ta_hereOk', {'m': '${p.accuracy.round()}'});
      });
    } catch (e) {
      if (mounted) setState(() => _msg = errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final lat = double.tryParse(_lat.text.replaceAll(',', '.'));
    final lng = double.tryParse(_lng.text.replaceAll(',', '.'));
    final ok = _name.text.trim().length >= 2 && lat != null && lng != null && lat.abs() <= 90 && lng.abs() <= 180;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.place == null ? s.t('ta_placeAdd') : s.t('ta_placeEdit'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ta-pl-name'),
              controller: _name,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('ta_placeName')),
            ),
            OutlinedButton.icon(
              key: const Key('ta-pl-here'),
              onPressed: _here,
              icon: const Icon(Icons.my_location),
              label: Text(s.t('ta_placeHere')),
            ),
            if (_msg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_msg!)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _lat,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Latitude'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _lng,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Longitude'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(s.t('ta_radius', {'m': '${_radius.round()}'})),
            Slider(
              value: _radius,
              min: 30,
              max: 1000,
              divisions: 97,
              label: '${_radius.round()} m',
              onChanged: (v) => setState(() => _radius = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              title: Text(s.t('ta_placeActive')),
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('ta-pl-save'),
              onPressed: !ok
                  ? null
                  : () => Navigator.pop(context, {
                      'id': widget.place?['id'],
                      'name': _name.text.trim(),
                      'lat': lat,
                      'lng': lng,
                      'radius_m': _radius.round(),
                      'active': _active,
                    }),
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
