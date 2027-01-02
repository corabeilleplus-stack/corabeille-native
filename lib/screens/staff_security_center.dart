// Sécurité des comptes et des appareils : sessions ouvertes, clés d'accès et codes de secours du
// compte de gestion, registre des télévisions, ordinateurs où un logiciel est installé, noms à
// valider, fiche et historique d'un compte, accès prêtés pour une tâche.
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';
import 'staff_space.dart' show openOnSite;

const kSecurityRoles = {
  'admin', 'academic_manager', 'commercial_manager', 'shop_manager', 'field_technician',
  'marketing_manager', 'operations_manager', 'accountant',
};

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');
String _when(BuildContext c, Object? v) => dateTime(c, _date(v));

/// Nom lisible d'un appareil : type, marque, puis lieu.
String deviceLine(S s, Map<String, dynamic> d) {
  final kind = switch ('${d['kind']}') {
    'tv' => 'tvl_kindTv',
    'app' => 'tvl_kindApp',
    'phone' => 'tvl_kindPhone',
    'computer' => 'tvl_kindComputer',
    _ => 'tvl_kindOther',
  };
  final place = [d['city'], d['country']].where((v) => v is String && v.isNotEmpty).join(', ');
  return [
    [s.t(kind), if ('${d['brand'] ?? ''}'.isNotEmpty) '${d['brand']}'].join(' '),
    if (place.isNotEmpty) place,
  ].join(' · ');
}

Future<bool> _sure(BuildContext context, String title, {String? intro}) async {
  final s = S.of(context);
  return await askSheet(context, title: title, intro: intro, confirm: s.t('rs_confirm'), danger: true) != null;
}

// ───────────────────────────── Mon compte de gestion ─────────────────────────────

class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({super.key});
  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen> {
  List<String> _codes = const [];

  Future<String?> _code(String title) async {
    final s = S.of(context);
    final v = await askSheet(context, title: title, intro: s.t('scc_codeHelp'), confirm: s.t('rs_confirm'), fields: [AskField('code', s.t('scc_code'), min: 6, max: 6)]);
    return v == null ? null : '${v['code']}';
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('scc_title'))),
      body: RemotePage<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('gestionSecurity')),
        builder: (context, d, reload) {
          final sessions = jsonList(d['sessions']);
          final keys = jsonList(d['keys']);
          final others = sessions.where((x) => x['current'] != true).length;
          Future<void> end(Map<String, dynamic> body) async {
            if (await runAction(context, (api) => api.fn('gestionEndSessions', body), done: s.t('scc_ended'))) await reload();
          }

          return [
            if (d['enrolled'] != true)
              Card(
                child: ListTile(
                  key: const Key('scc-enroll'),
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(s.t('scc_enroll')),
                  subtitle: Text(s.t('scc_enrollHelp')),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => openOnSite('/admin/mon-profil'),
                ),
              ),
            if (sessions.isNotEmpty) ...[
              SectionTitle(s.t('scc_devices')),
              for (final x in sessions)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${x['device'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
                        if (x['current'] == true) Text(s.t('scc_this'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(s.t('scc_active', {'d': _when(context, x['last_active'])})),
                        if (x['current'] != true)
                          Align(
                            alignment: Alignment.centerRight,
                            child: ActionButton(
                              key: Key('scc-end-${x['id']}'),
                              label: s.t('scc_signOut'),
                              icon: Icons.logout,
                              onPressed: () async {
                                if (await _sure(context, s.t('scc_signOutAsk', {'d': '${x['device'] ?? ''}'}))) await end({'session_id': '${x['id']}'});
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (others > 1)
                ActionButton(
                  key: const Key('scc-end-all'),
                  label: s.t('scc_signOutAll'),
                  icon: Icons.logout,
                  onPressed: () async {
                    if (await _sure(context, s.t('scc_signOutAll'))) await end({'all_others': true});
                  },
                ),
              Text(s.t('scc_delay'), style: Theme.of(context).textTheme.bodySmall),
            ],
            if (d['enrolled'] == true) ...[
              SectionTitle(s.t('scc_keys')),
              for (final k in keys)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.fingerprint),
                    title: Text('${k['label'] ?? ''}'),
                    subtitle: Text([
                      s.t('scc_added', {'d': _when(context, k['created_at'])}),
                      if (k['last_used_at'] != null) s.t('scc_used', {'d': _when(context, k['last_used_at'])}),
                    ].join(' · ')),
                    trailing: keys.length < 2
                        ? null
                        : IconButton(
                            key: Key('scc-key-${k['id']}'),
                            tooltip: s.t('scc_removeKey', {'k': '${k['label'] ?? ''}'}),
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final c = await _code(s.t('scc_removeKey', {'k': '${k['label'] ?? ''}'}));
                              if (c == null || !context.mounted) return;
                              if (await runAction(context, (api) => api.fn('gestionRevokeKey', {'id': '${k['id']}', 'totp_code': c}), done: s.t('rs_done'))) await reload();
                            },
                          ),
                  ),
                ),
              if (keys.length < 2) Text(s.t('scc_oneKey')),
              TextButton.icon(onPressed: () => openOnSite('/admin/mon-profil'), icon: const Icon(Icons.open_in_new), label: Text(s.t('scc_addKey'))),
              SectionTitle(s.t('scc_recovery')),
              Text(s.t('scc_left', {'n': '${asInt(d['recovery_left'])}'})),
              if (_codes.isNotEmpty) ...[
                Text(s.t('scc_keepCodes'), style: const TextStyle(fontWeight: FontWeight.w600)),
                for (final c in _codes) SelectableText(c, style: const TextStyle(fontFamily: 'monospace')),
              ],
              ActionButton(
                key: const Key('scc-codes'),
                label: s.t('scc_newCodes'),
                icon: Icons.key_outlined,
                onPressed: () async {
                  final c = await _code(s.t('scc_newCodes'));
                  if (c == null || !context.mounted) return;
                  final ok = await runAction(context, (api) async {
                    final r = jsonMap(await api.fn('gestionNewRecoveryCodes', {'totp_code': c}));
                    _codes = [for (final x in (r['recovery_codes'] as List? ?? const [])) '$x'];
                  }, done: s.t('rs_done'));
                  if (ok) await reload();
                },
              ),
              SectionTitle(s.t('scc_activity')),
              for (final e in jsonList(d['events']))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.has('scc_e_${e['event']}') ? s.t('scc_e_${e['event']}') : '${e['event']}'.replaceAll('_', ' ')),
                  subtitle: Text(_when(context, e['created_at'])),
                ),
            ],
          ];
        },
      ),
    );
  }
}

// ───────────────────────────── Télévisions ─────────────────────────────

/// Appareils connectés avec mon compte (membre ou équipe), avec déconnexion à distance.
class MyDevicesSection extends StatelessWidget {
  const MyDevicesSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(jsonMap(await api.fn('tvDevices', {}))['devices']),
      isEmpty: (d) => d.isEmpty,
      builder: (context, list, reload) => [
        SectionTitle(s.t('scc_devices')),
        for (final d in list)
          Card(
            child: ListTile(
              title: Text(deviceLine(s, d)),
              subtitle: Text(d['current'] == true ? s.t('scc_this') : s.t('scc_active', {'d': _when(context, d['last_active'])})),
              trailing: d['current'] == true
                  ? null
                  : IconButton(
                      key: Key('mdv-end-${d['id']}'),
                      tooltip: s.t('scc_signOut'),
                      icon: const Icon(Icons.logout),
                      onPressed: () async {
                        if (!await _sure(context, s.t('scc_signOutAsk', {'d': deviceLine(s, d)})) || !context.mounted) return;
                        if (await runAction(context, (api) => api.fn('tvDeviceEnd', {'id': '${d['id']}'}), done: s.t('scc_ended'))) await reload();
                      },
                    ),
            ),
          ),
      ],
    );
  }
}

class TvRegistryScreen extends StatelessWidget {
  const TvRegistryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tvr_title'))),
      body: RemotePage<List<Map<String, dynamic>>>(
        load: (api) async => jsonList(jsonMap(await api.fn('tvRegistry', {}))['devices']),
        isEmpty: (d) => d.isEmpty,
        emptyText: 'tvr_empty',
        emptyIcon: Icons.tv_off_outlined,
        builder: (context, list, reload) => [
          Text(s.t('tvr_help')),
          const SizedBox(height: 12),
          for (final d in list)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(deviceLine(s, d), style: Theme.of(context).textTheme.titleSmall),
                    Text(d['guest'] == true ? s.t('tvr_guest') : '${d['person'] ?? ''}'),
                    Text(s.t('tvr_since', {'d': _when(context, d['connected_at'])})),
                    Text(s.t('scc_active', {'d': _when(context, d['last_seen_at'])})),
                    if (d['ended_at'] != null)
                      Text(s.t('tvr_ended'))
                    else
                      Align(
                        alignment: Alignment.centerRight,
                        child: ActionButton(
                          key: Key('tvr-end-${d['id']}'),
                          label: s.t('scc_signOut'),
                          icon: Icons.logout,
                          onPressed: () async {
                            if (!await _sure(context, s.t('scc_signOutAsk', {'d': deviceLine(s, d)})) || !context.mounted) return;
                            if (await runAction(context, (api) => api.fn('tvRegistryEnd', {'id': '${d['id']}'}), done: s.t('scc_ended'))) await reload();
                          },
                        ),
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

// ───────────────────────────── Ordinateurs des logiciels ─────────────────────────────

class SoftwareActivationsSection extends StatefulWidget {
  const SoftwareActivationsSection({super.key, required this.admin, this.code = ''});
  final bool admin;

  /// Code lu dans le QR affiché par l'ordinateur.
  final String code;
  @override
  State<SoftwareActivationsSection> createState() => _SoftwareActivationsSectionState();
}

class _SoftwareActivationsSectionState extends State<SoftwareActivationsSection> {
  late final _code = TextEditingController(text: widget.code);
  Map<String, dynamic>? _asked;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _decide(String fn, String done, Future<void> Function() reload) async {
    if (!await runAction(context, (api) => api.fn(fn, {'code': _code.text.trim()}), done: S.of(context).t(done))) return;
    _asked = null;
    _code.clear();
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async => jsonMap(await api.fn('softwareActivations')),
      isEmpty: (d) => d['ready'] != true,
      builder: (context, d, reload) => [
        SectionTitle(s.t('sac_title')),
        Text(s.t('sac_intro')),
        const SizedBox(height: 8),
        if (_asked case final a?) ...[
          Text('${s.t('lgs_name_${a['software']}')} ${a['version'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
          Text('${a['computer'] ?? ''} (${a['system'] == 'windows' ? 'Windows' : 'Ubuntu'})'),
          Text([a['city'], a['country']].where((v) => v is String && v.isNotEmpty).join(', ')),
          Text(s.t('sac_asked', {'d': _when(context, a['at'])})),
          if (a['far'] == true) Text(s.t('sac_far'), style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
          Text(s.t('sac_warning')),
          Wrap(
            spacing: 8,
            children: [
              ActionButton(key: const Key('sac-ok'), label: s.t('sac_approve'), style: ActionStyle.filled, onPressed: () => _decide('softwareActivationApprove', 'sac_approved', reload)),
              ActionButton(key: const Key('sac-no'), label: s.t('ta_refuse'), onPressed: () => _decide('softwareActivationRefuse', 'sac_refused', reload)),
            ],
          ),
        ] else ...[
          TextField(
            key: const Key('sac-code'),
            controller: _code,
            maxLength: 12,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            decoration: InputDecoration(labelText: s.t('sac_code'), hintText: 'K7Q2-M4XB'),
            onChanged: (_) => setState(() {}),
          ),
          ActionButton(
            key: const Key('sac-find'),
            label: s.t('sac_check'),
            onPressed: _code.text.trim().length < 8
                ? null
                : () async {
                    await runAction(context, (api) async {
                      final a = jsonMap(await api.fn('softwareActivationFind', {'code': _code.text.trim()}));
                      if (mounted) setState(() => _asked = a);
                    });
                  },
          ),
        ],
        for (final a in jsonList(d['activations']))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${a['computer'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
                  Text('${s.t('lgs_name_${a['software']}')} · ${s.has('sac_s_${a['status']}') ? s.t('sac_s_${a['status']}') : a['status']}'),
                  Text('${a['by'] ?? '—'} · ${_when(context, a['at'])}'),
                  if (a['status'] == 'approved') Text(a['seen_at'] == null ? s.t('sac_neverSeen') : s.t('scc_active', {'d': _when(context, a['seen_at'])})),
                  if (widget.admin && a['status'] == 'approved')
                    Align(
                      alignment: Alignment.centerRight,
                      child: ActionButton(
                        key: Key('sac-revoke-${a['id']}'),
                        label: s.t('sac_revoke'),
                        onPressed: () async {
                          if (!await _sure(context, s.t('sac_revoke'), intro: s.t('sac_revokeAsk')) || !context.mounted) return;
                          if (await runAction(context, (api) => api.fn('softwareActivationRevoke', {'id': '${a['id']}'}), done: s.t('sac_revoked'))) await reload();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ───────────────────────────── Comptes : noms, fiche, historique ─────────────────────────────

class NameRequestsSection extends StatelessWidget {
  const NameRequestsSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(jsonMap(await api.fn('accountNameRequests', {}))['items']),
      isEmpty: (d) => d.isEmpty,
      builder: (context, list, reload) {
        Future<void> decide(Map<String, dynamic> r, Map<String, dynamic> body) async {
          if (await runAction(context, (api) => api.fn('accountNameReview', {'id': '${r['id']}', ...body}), done: s.t('rs_done'))) await reload();
        }

        return [
          SectionTitle(s.t('anr_title')),
          for (final r in list)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(s.t('anr_old', {'n': '${r['old_name'] ?? '—'}'})),
                    Text(s.t('anr_new', {'n': '${r['new_name'] ?? ''}'}), style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(_when(context, r['created_at']), style: Theme.of(context).textTheme.bodySmall),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionButton(key: Key('anr-ok-${r['id']}'), label: s.t('ta_accept'), style: ActionStyle.filled, onPressed: () => decide(r, {'accept': true})),
                        ActionButton(
                          key: Key('anr-no-${r['id']}'),
                          label: s.t('ta_refuse'),
                          onPressed: () async {
                            final v = await askSheet(context, title: s.t('ta_refuse'), confirm: s.t('ta_refuse'), fields: [AskField('note', s.t('qt_reason'), min: 3, max: 300)]);
                            if (v != null) await decide(r, {'accept': false, ...v});
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ];
      },
    );
  }
}

const _privateFields = [
  'birth_date', 'gender', 'profession', 'address_detail', 'landmark',
  'emergency_name', 'emergency_phone', 'backup_email', 'id_type', 'id_number',
];

/// Activité, évènements et fiche confidentielle d'un compte. La fiche ne s'ouvre qu'à la demande :
/// chaque consultation est notée par le serveur.
class UserHistoryScreen extends StatefulWidget {
  const UserHistoryScreen({super.key, required this.userId, this.name = ''});
  final String userId;
  final String name;
  @override
  State<UserHistoryScreen> createState() => _UserHistoryScreenState();
}

class _UserHistoryScreenState extends State<UserHistoryScreen> {
  Map<String, dynamic>? _file;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = _file;
    final p = jsonMap(f?['private']);
    return Scaffold(
      appBar: AppBar(title: Text(widget.name.isEmpty ? s.t('uh_title') : widget.name)),
      body: RemotePage<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('adminUserHistory', {'user_id': widget.userId})),
        builder: (context, d, reload) {
          final days = jsonList(d['activity']);
          final minutes = days.fold<int>(0, (n, x) => n + asInt(x['seconds'])) ~/ 60;
          return [
            SectionTitle(s.t('uh_activity')),
            Text(days.isEmpty ? s.t('uh_noActivity') : s.t('uh_total', {'h': '${minutes ~/ 60}', 'm': '${minutes % 60}', 'n': '${days.length}'})),
            for (final x in days.take(14))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(dateTime(context, _date(x['day']), time: false)),
                trailing: Text(s.t('uh_minutes', {'n': '${(asInt(x['seconds']) / 60).ceil()}'})),
              ),
            SectionTitle(s.t('uh_events')),
            if (jsonList(d['events']).isEmpty) Text(s.t('uh_noEvents')),
            for (final e in jsonList(d['events']))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${e['label'] ?? ''}'),
                subtitle: Text([_when(context, e['at']), if ('${e['detail'] ?? ''}'.isNotEmpty) '${e['detail']}'].join(' · ')),
              ),
            SectionTitle(s.t('uh_file')),
            Text(s.t('uh_fileHelp')),
            if (f == null)
              ActionButton(
                key: const Key('uh-file'),
                label: s.t('uh_open'),
                icon: Icons.lock_open_outlined,
                onPressed: () => runAction(context, (api) async {
                  final r = jsonMap(await api.fn('accountAdminView', {'user_id': widget.userId}));
                  if (mounted) setState(() => _file = r);
                }),
              )
            else ...[
              if (p.isEmpty) Text(s.t('uh_noFile')),
              for (final k in _privateFields)
                if ('${p[k] ?? ''}'.isNotEmpty) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(s.t('uh_f_$k')), subtitle: Text('${p[k]}')),
              for (final h in jsonList(f['history']))
                Text([
                  _when(context, h['created_at']),
                  '${h['kind']}'.replaceAll('_', ' '),
                  if (jsonMap(h['detail'])['new'] != null) '${jsonMap(h['detail'])['new']}',
                  if (h['actor'] != null) '${h['actor']}',
                ].join(' · ')),
            ],
          ];
        },
      ),
    );
  }
}

// ───────────────────────────── Accès prêtés pour une tâche ─────────────────────────────

class TaskAccessSection extends StatelessWidget {
  const TaskAccessSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(jsonMap(await api.fn('taskAccessBoard'))['grants']),
      isEmpty: (d) => d.isEmpty,
      builder: (context, list, reload) => [
        SectionTitle(s.t('tag_title')),
        for (final g in list)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${g['full_name'] ?? g['email'] ?? '—'} · ${s.has('role_${g['role']}') ? s.t('role_${g['role']}') : g['role']}', style: Theme.of(context).textTheme.titleSmall),
                  Text(s.has('tag_s_${g['status']}') ? s.t('tag_s_${g['status']}') : '${g['status']}'),
                  Text(s.t('tag_line', {'t': '${g['task_title'] ?? '—'}', 'd': dateTime(context, _date(g['ends_at']), time: false)})),
                  if ('${g['end_reason'] ?? ''}'.isNotEmpty) Text('${g['end_reason']}'),
                  if (g['status'] == 'offered' || g['status'] == 'active')
                    Align(
                      alignment: Alignment.centerRight,
                      child: ActionButton(
                        key: Key('tag-end-${g['id']}'),
                        label: s.t('tag_stop'),
                        onPressed: () async {
                          if (!await _sure(context, s.t('tag_stop'), intro: s.t('tag_stopAsk')) || !context.mounted) return;
                          if (await runAction(context, (api) => api.fn('taskAccessEnd', {'grant_id': '${g['id']}'}), done: s.t('tag_stopped'))) await reload();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Copie un texte et le confirme à l'écran.
Future<void> copyText(BuildContext context, String text) async {
  final s = S.of(context);
  final m = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: text));
  m.showSnackBar(SnackBar(content: Text(s.t('lgs_copied'))));
}

/// Entrées de sécurité de l'onglet Comptes (administrateur).
class SecurityLinks extends StatelessWidget {
  const SecurityLinks({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListGroup(
      children: [
        CompactTile(key: const Key('sec-mine'), icon: Icons.shield_outlined, title: s.t('scc_title'), onTap: () => context.push('/equipe/securite')),
        CompactTile(key: const Key('sec-tv'), icon: Icons.tv, title: s.t('tvr_title'), onTap: () => context.push('/equipe/televisions')),
      ],
    );
  }
}
