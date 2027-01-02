// Gestion d'une formation : annuler une inscription, marquer une formation terminée, codes
// d'invitation et de bourse, attestations ; directs confiés au formateur.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart' show kServer;
import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';
import 'staff_security_center.dart' show copyText;
import 'staff_space.dart' show openOnSite;

const kTrainerRoles = {'trainer'};

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');

/// Actions d'une inscription : terminée (payée) ou annulée.
class RegistrationActions extends StatelessWidget {
  const RegistrationActions({super.key, required this.registration, required this.onChanged});
  final Map<String, dynamic> registration;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = registration;
    final id = '${r['id']}';
    if (r['status'] == 'cancelled' || r['completed_at'] != null) {
      return r['completed_at'] == null ? const SizedBox.shrink() : Text(s.t('fmg_completed'));
    }
    return Wrap(
      spacing: 8,
      children: [
        if (r['status'] == 'paid')
          ActionButton(
            key: Key('fmg-done-$id'),
            label: s.t('fmg_complete'),
            icon: Icons.school_outlined,
            onPressed: () async {
              if (await runAction(context, (api) => api.fn('formationMarkCompleted', {'registration_id': id}), done: s.t('fmg_completed'))) await onChanged();
            },
          ),
        ActionButton(
          key: Key('fmg-cancel-$id'),
          label: s.t('fmg_cancel'),
          style: ActionStyle.text,
          onPressed: () async {
            final v = await askSheet(context, title: s.t('fmg_cancel'), intro: s.t('fmg_cancelAsk'), confirm: s.t('rs_confirm'), danger: true);
            if (v == null || !context.mounted) return;
            final ok = await runAction(
              context,
              // Motif enregistré en français, langue de référence des dossiers.
              (api) => api.fn('formationCancel', {'registration_id': id, 'reason': "Annulée par l'équipe"}),
              done: s.t('fmg_cancelled'),
            );
            if (ok) await onChanged();
          },
        ),
      ],
    );
  }
}

class FormationCodesSection extends StatefulWidget {
  const FormationCodesSection({super.key, required this.formationId, required this.codes, required this.onChanged});
  final String formationId;
  final List<Map<String, dynamic>> codes;
  final Future<void> Function() onChanged;
  @override
  State<FormationCodesSection> createState() => _FormationCodesSectionState();
}

class _FormationCodesSectionState extends State<FormationCodesSection> {
  Map<String, dynamic>? _created;

  Future<void> _create() async {
    final s = S.of(context);
    final v = await askSheet(context, title: s.t('fmg_newCode'), fields: [
      AskField('kind', s.t('fmg_kind'), kind: AskKind.choice, initial: 'invite', options: [('invite', s.t('fmg_invite')), ('scholarship', s.t('fmg_scholarship'))]),
      AskField('label', s.t('fmg_for'), required: false, max: 120),
      AskField('max_uses', s.t('fmg_max'), kind: AskKind.number, required: false, min: 1, max: 10000),
    ]);
    if (v == null || !mounted) return;
    final ok = await runAction(context, (api) async {
      _created = jsonMap(await api.fn('formationCreateCode', {'formation_id': widget.formationId, ...v}));
    });
    if (ok) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = _created;
    final link = c?['kind'] == 'invite' ? '$kServer/formations/${widget.formationId}?code=${Uri.encodeComponent('${c!['code']}')}' : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(s.t('fmg_codes'), trailing: ActionButton(key: const Key('fmg-code'), label: s.t('fmg_newCode'), onPressed: _create)),
        if (c != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.t('fmg_codeOnce')),
                  SelectableText('${c['code']}', key: const Key('fmg-created'), style: Theme.of(context).textTheme.titleMedium),
                  if (link != null) SelectableText(link),
                  TextButton.icon(onPressed: () => copyText(context, link ?? '${c['code']}'), icon: const Icon(Icons.copy), label: Text(s.t('lgs_copy'))),
                ],
              ),
            ),
          ),
        if (widget.codes.isEmpty) Text(s.t('fmg_noCode')),
        for (final x in widget.codes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${s.t(x['kind'] == 'invite' ? 'fmg_invite' : 'fmg_scholarship')} · ${x['label'] ?? '—'}'),
            subtitle: Text(s.t('fmg_uses', {'n': x['max_uses'] == null ? '${asInt(x['uses'])}' : '${asInt(x['uses'])} / ${x['max_uses']}'})),
            trailing: x['revoked_at'] != null
                ? Text(s.t('fmg_off'))
                : ActionButton(
                    key: Key('fmg-off-${x['id']}'),
                    label: s.t('fmg_disable'),
                    style: ActionStyle.text,
                    onPressed: () async {
                      final v = await askSheet(context, title: s.t('fmg_disable'), confirm: s.t('rs_confirm'), danger: true);
                      if (v == null || !context.mounted) return;
                      if (await runAction(context, (api) => api.fn('formationRevokeCode', {'code_id': '${x['id']}'}), done: s.t('rs_done'))) await widget.onChanged();
                    },
                  ),
          ),
      ],
    );
  }
}

class AttestationsScreen extends StatelessWidget {
  const AttestationsScreen({super.key, required this.formationId});
  final String formationId;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('fat_title'))),
      body: RemotePage<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('formationAttestations', {'formation_id': formationId})),
        isEmpty: (d) => d['ready'] != true,
        emptyText: 'fat_notReady',
        emptyIcon: Icons.workspace_premium_outlined,
        builder: (context, d, reload) {
          final people = jsonList(d['people']);
          final sessions = jsonList(d['sessions']);
          return [
            Card(
              child: ListTile(
                key: const Key('fat-settings'),
                leading: const Icon(Icons.tune),
                title: Text(s.t(d['enabled'] == true ? 'fat_on' : 'fat_off')),
                subtitle: Text(s.t('fat_rule', {'n': '${asInt(d['required_pct'])}'})),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () async {
                  final v = await askSheet(context, title: s.t('fat_settings'), fields: [
                    AskField('enabled', s.t('fat_give'), kind: AskKind.flag, initial: d['enabled'] == true),
                    AskField('presence_pct', s.t('fat_pct'), kind: AskKind.number, initial: asInt(d['required_pct']), min: 1, max: 100),
                  ]);
                  if (v == null || !context.mounted) return;
                  if (await runAction(context, (api) => api.fn('attestationSettingsSave', {'formation_id': formationId, ...v}), done: s.t('rs_done'))) await reload();
                },
              ),
            ),
            if (people.isEmpty) EmptyState(s.t('fat_nobody'), icon: Icons.people_outline),
            for (final p in people) _person(context, d['enabled'] == true, p, sessions, reload),
          ];
        },
      ),
    );
  }

  Widget _person(BuildContext context, bool enabled, Map<String, dynamic> p, List<Map<String, dynamic>> sessions, Future<void> Function() reload) {
    final s = S.of(context);
    final id = '${p['registration_id']}';
    final a = jsonMap(p['attestation']);
    final at = jsonMap(p['presence']);
    final session = sessions.where((x) => x['id'] == p['session_id']).firstOrNull;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${p['full_name'] ?? '—'}', style: Theme.of(context).textTheme.titleSmall),
            if ('${session?['title'] ?? ''}'.isNotEmpty) Text('${session!['title']}'),
            Text(s.t('fat_presence', {'a': '${asInt(at['present'])}', 'b': '${asInt(at['total'])}', 'c': '${asInt(at['pct'])}'})),
            if (a.isNotEmpty) ...[
              Text(s.t('fat_issued', {'d': dateTime(context, _date(a['issued_at']), time: false)})),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(onPressed: () => openOnSite('/attestation/${a['code']}'), child: Text(s.t('fat_view'))),
                  ActionButton(
                    key: Key('fat-revoke-$id'),
                    label: s.t('fat_revoke'),
                    style: ActionStyle.text,
                    onPressed: () async {
                      final v = await askSheet(context, title: s.t('fat_revoke'), danger: true, confirm: s.t('fat_revoke'), fields: [AskField('reason', s.t('qt_reason'), min: 3, max: 300)]);
                      if (v == null || !context.mounted) return;
                      if (await runAction(context, (api) => api.fn('attestationRevoke', {'id': '${a['id']}', ...v}), done: s.t('rs_done'))) await reload();
                    },
                  ),
                ],
              ),
            ] else if (p['eligible'] == true)
              ActionButton(
                key: Key('fat-issue-$id'),
                label: s.t('fat_issue'),
                style: ActionStyle.filled,
                onPressed: () async {
                  if (await runAction(context, (api) => api.fn('attestationIssue', {'registration_id': id}), done: s.t('fat_issuedOk'))) await reload();
                },
              )
            else if (enabled)
              Text(s.t(p['registration_status'] == 'paid' ? 'fat_lowPresence' : 'fat_notPaid')),
          ],
        ),
      ),
    );
  }
}

/// Directs de formation où la personne est co-animatrice acceptée.
class TrainerLivesScreen extends StatelessWidget {
  const TrainerLivesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('trl_title'))),
      body: RemotePage<List<Map<String, dynamic>>>(
        load: (api) async => jsonList(jsonMap(await api.fn('trainerStreams', {}))['items']),
        isEmpty: (d) => d.isEmpty,
        emptyText: 'trl_empty',
        emptyIcon: Icons.sensors,
        every: (_) => const Duration(minutes: 1),
        builder: (context, list, _) => [
          Text(s.t('trl_help')),
          for (final x in list)
            Card(
              child: ListTile(
                key: Key('trl-${x['id']}'),
                title: Text('${x['title'] ?? ''}'),
                subtitle: Text([
                  '${x['formation_title'] ?? ''}',
                  if (x['scheduled_at'] != null) dateTime(context, _date(x['scheduled_at'])),
                ].join('\n')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/directs/${x['id']}'),
              ),
            ),
        ],
      ),
    );
  }
}
