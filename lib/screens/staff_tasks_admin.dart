// Tâches confiées à l'équipe (administrateur) : créer une tâche et prêter un accès le temps qu'elle
// dure ; demandes de changement d'avancement activées ou non.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';
import 'staff_security_center.dart' show TaskAccessSection;
import 'staff_space.dart' show openOnSite;

const _assignees = {
  'academic_manager', 'commercial_manager', 'shop_manager', 'field_technician',
  'marketing_manager', 'operations_manager', 'accountant',
};
const _lentRoles = [
  'academic_manager', 'commercial_manager', 'shop_manager', 'field_technician',
  'trainer', 'marketing_manager', 'operations_manager', 'accountant',
];

List<String> _roles(Map<String, dynamic> u) => [for (final r in (u['roles'] as List? ?? const [])) '$r'];
String _name(Map<String, dynamic> u) => '${u['full_name'] ?? ''}'.isEmpty ? '${u['email'] ?? ''}' : '${u['full_name']}';

class DelegateTaskSection extends StatefulWidget {
  const DelegateTaskSection({super.key});
  @override
  State<DelegateTaskSection> createState() => _DelegateTaskSectionState();
}

class _DelegateTaskSectionState extends State<DelegateTaskSection> {
  Map<String, dynamic>? _created;
  List<Map<String, dynamic>> _people = const [];
  int _access = 0;

  Future<bool> _loadPeople() async {
    if (_people.isNotEmpty) return true;
    return runAction(context, (api) async {
      _people = [for (final u in jsonList(jsonMap(await api.fn('adminUsers'))['users'])) if (u['status'] != 'suspended' && u['status'] != 'closed') u];
    });
  }

  Future<void> _create() async {
    final s = S.of(context);
    if (!await _loadPeople() || !mounted) return;
    final staff = [for (final u in _people) if (_roles(u).any(_assignees.contains)) u];
    final v = await askSheet(context, title: s.t('dt_new'), fields: [
      AskField('title', s.t('dt_name'), max: 200),
      AskField('description', s.t('dt_details'), kind: AskKind.lines, required: false, max: 2000),
      AskField('assigned_to_email', s.t('dt_to'), kind: AskKind.choice, options: [for (final u in staff) ('${u['email']}', _name(u))]),
      AskField('priority', s.t('dt_priority'), kind: AskKind.choice, initial: 'medium', options: [for (final p in const ['low', 'medium', 'high', 'urgent']) (p, s.t('dt_p_$p'))]),
      AskField('due_date', s.t('dt_due'), kind: AskKind.date, required: false),
    ]);
    if (v == null || !mounted) return;
    final who = staff.firstWhere((u) => u['email'] == v['assigned_to_email']);
    Map<String, dynamic>? made;
    final ok = await runAction(context, (api) async {
      made = jsonMap(await api.fn('businessCommand', {
        'entity': 'DelegatedTask',
        'action': 'create',
        'values': {...v, 'assigned_to_name': _name(who), 'assigned_to_role': _roles(who).firstWhere(_assignees.contains)},
      }));
    }, done: s.t('dt_created'));
    if (ok && mounted) setState(() => _created = made);
  }

  Future<void> _lend(Map<String, dynamic> task) async {
    final s = S.of(context);
    if (!await _loadPeople() || !mounted) return;
    final people = [for (final u in _people) if (!_roles(u).contains('admin')) u];
    final v = await askSheet(context, title: s.t('dt_lend'), intro: s.t('dt_lendHelp'), fields: [
      AskField('user_id', s.t('dt_person'), kind: AskKind.choice, options: [for (final u in people) ('${u['id']}', _name(u))]),
      AskField('role', s.t('dt_role'), kind: AskKind.choice, options: [for (final r in _lentRoles) (r, s.t('role_$r'))]),
      AskField('ends_at', s.t('dt_until'), kind: AskKind.date),
    ]);
    if (v == null || !mounted) return;
    final ok = await runAction(
      context,
      (api) => api.fn('taskAccessGrant', {...v, 'task_id': '${task['id']}', 'ends_at': '${v['ends_at']}T23:59:00+01:00'}),
      done: s.t('dt_lent'),
    );
    if (ok && mounted) setState(() => _access++);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = _created;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(s.t('dt_section'), trailing: ActionButton(key: const Key('dt-new'), label: s.t('dt_new'), icon: Icons.add_task, onPressed: _create)),
        if (c != null && c['id'] != null)
          Card(
            child: ListTile(
              title: Text('${c['title'] ?? ''}'),
              subtitle: Text('${c['assigned_to_name'] ?? c['assigned_to_email'] ?? ''}'),
              trailing: TextButton(key: const Key('dt-lend'), onPressed: () => _lend(c), child: Text(s.t('dt_lend'))),
            ),
          ),
        TextButton.icon(onPressed: () => openOnSite('/admin/reglages?s=comptes&onglet=taches'), icon: const Icon(Icons.open_in_new), label: Text(s.t('dt_all'))),
        RemoteSection<Map<String, dynamic>>(
          load: (api) async => jsonMap(await api.fn('taskRequestConfig')),
          isEmpty: (d) => d['ready'] != true || d['admin'] != true,
          builder: (context, d, reload) => [
            SwitchListTile(
              key: const Key('dt-requests'),
              contentPadding: EdgeInsets.zero,
              title: Text(s.t('dt_requests')),
              value: d['enabled'] == true,
              onChanged: (v) async {
                if (await runAction(context, (api) => api.fn('taskRequestToggle', {'enabled': v}), done: s.t('rs_done'))) await reload();
              },
            ),
          ],
        ),
        TaskAccessSection(key: ValueKey(_access)),
      ],
    );
  }
}

/// Demande d'une personne de l'équipe pour changer l'avancement d'une tâche (l'administration décide).
Future<bool> askTaskStatus(BuildContext context, Map<String, dynamic> task) async {
  final s = S.of(context);
  final v = await askSheet(context, title: s.t('dt_askTitle'), intro: s.t('dt_askHelp'), fields: [
    AskField('status', s.t('soc_status'), kind: AskKind.choice, options: [
      for (final x in const ['pending', 'in_progress', 'done']) if (x != task['status']) (x, s.t('task_st_$x')),
    ]),
    AskField('note', s.t('ot_note'), kind: AskKind.lines, required: false, max: 500),
  ]);
  if (v == null || !context.mounted) return false;
  return runAction(context, (api) => api.fn('taskRequestCreate', {'task_id': '${task['id']}', ...v}), done: s.t('dt_askSent'));
}

/// Correction des points de fidélité d'un membre : sens, nombre de points et motif écrit.
Future<void> adjustPoints(BuildContext context, String userId) async {
  final s = S.of(context);
  final v = await askSheet(context, title: s.t('loa_title'), intro: s.t('loa_help'), fields: [
    AskField('way', s.t('loa_way'), kind: AskKind.choice, initial: 'add', options: [('add', s.t('loa_add')), ('remove', s.t('loa_remove'))]),
    AskField('points', s.t('loa_points'), kind: AskKind.number, min: 1, max: 100000),
    AskField('note', s.t('loa_note'), min: 3, max: 300),
  ]);
  if (v == null || !context.mounted) return;
  final n = asInt(v['points']);
  await runAction(
    context,
    (api) => api.fn('loyaltyAdjust', {'user_id': userId, 'delta': v['way'] == 'remove' ? -n : n, 'note': v['note']}),
    done: s.t('rs_done'),
  );
}
