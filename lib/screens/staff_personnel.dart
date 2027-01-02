// Personnel (0183/0184, 15/12/2026) — mêmes fonctions et mêmes règles que /admin/personnel :
//  • hrBoard selon le rôle : administrateur (tout), comptable (paie et cotisations, jamais la santé
//    ni les contrats) ;
//  • Équipe : fiches (hrProfileSave), fiche d'assurance et d'urgence (hrStaffFileView, hrFileReview),
//    contrats (hrContractIssue, ContractScreen pour contre-signer avec un code, hrContractClose) ;
//  • Feuilles : calcul, validation, paie (hrPayrollPropose, double signature dans Finances), payée ;
//  • Cotisations : catalogue (hrContributionSave), compte de l'organisme (code « treasury »),
//    relevés (hrContribPrepare, hrContribMarkPaid avec quittance) ;
//  • Contrats : modèles (hrTemplateApprove) ; Santé : certificats et arrêts (hrCertReview,
//    hrLeaveReview) ; Réglages (hrSettingsSave, hrTaskTypeSave).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/reason_dialog.dart';
import 'account_screen.dart' show askCode;
import 'my_work.dart';
import 'staff_treasury.dart' show ReceiverSheet;
import '../theme.dart';

const kPersonnelRoles = {'admin', 'accountant'};
const kHrKinds = ['salaried', 'task', 'commission', 'mixed'];

num? _num(String v) => v.trim().isEmpty ? null : num.tryParse(v.trim().replaceAll(',', '.'));

class PersonnelScreen extends StatefulWidget {
  const PersonnelScreen({super.key});
  @override
  State<PersonnelScreen> createState() => _PersonnelScreenState();
}

class _PersonnelScreenState extends State<PersonnelScreen> {
  Map<String, dynamic>? _b;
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
      final b = jsonMap(await AppScope.of(context).api.fn('hrBoard', {}));
      if (mounted) {
        setState(() {
          _b = b;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String name, Map<String, dynamic> body, String done) async {
    if (await hrCall(context, name, body, done)) await _load();
  }

  Future<String?> _reason(String title, String label) => showDialog<String>(
    context: context,
    builder: (_) => ReasonDialog(title: title, label: label, okLabel: title, keyPrefix: 'hr-reason'),
  );

  String _name(Object? id) {
    final k = '${id ?? ''}';
    return '${jsonMap(_b?['names'])[k] ?? (k.length > 8 ? k.substring(0, 8) : k)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _b;
    final admin = b?['is_admin'] == true;
    final tabs = ['team', 'sheets', 'contributions', if (admin) 'contracts', if (admin) 'health', 'settings'];
    if (b == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('hr_personnel'))),
        body: _error != null
            ? ListView(children: [ErrorState(_error!, onRetry: _load)])
            : const Center(child: CircularProgressIndicator()),
      );
    }
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('hr_personnel')),
          bottom: TabBar(isScrollable: true, tabs: [for (final k in tabs) Tab(text: s.t('hr_tab_$k'))]),
        ),
        body: TabBarView(
          children: [
            for (final k in tabs)
              RefreshIndicator(
                onRefresh: _load,
                child: switch (k) {
                  'team' => _team(context, b),
                  'sheets' => _sheets(context, b),
                  'contributions' => _contributions(context, b),
                  'contracts' => _templates(context, b),
                  'health' => _health(context, b),
                  _ => _settings(context, b),
                },
              ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── Équipe ───────────────────────────
  Widget _team(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    final admin = b['is_admin'] == true;
    final files = {for (final f in jsonList(b['files'])) '${f['user_id']}': f};
    final profiles = jsonList(b['profiles']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (admin)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('hr-profile-add'),
              onPressed: () => _editProfile(b, null),
              icon: const Icon(Icons.person_add_alt),
              label: Text(s.t('hr_addProfile')),
            ),
          ),
        if (profiles.isEmpty) EmptyState(s.t('hr_noProfiles'), icon: Icons.badge_outlined),
        for (final p in profiles)
          Card(
            key: Key('hr-profile-${p['user_id']}'),
            child: ListTile(
              title: Text(_name(p['user_id'])),
              subtitle: Text(
                [
                  s.t('hr_kind_${p['kind']}'),
                  if ('${p['job_title'] ?? ''}'.isNotEmpty) '${p['job_title']}',
                  if (p['base_monthly_xof'] != null) fcfa(context, asInt(p['base_monthly_xof'])),
                  if (p['commission_pct'] != null) '${p['commission_pct']} %',
                  if (admin)
                    '${s.t('hr_fileTitle')} : ${files['${p['user_id']}'] == null ? s.t('hr_fileMissing') : s.t('hr_fst_${files['${p['user_id']}']!['status']}')}',
                ].join(' · '),
              ),
              trailing: admin ? const Icon(Icons.chevron_right) : null,
              onTap: admin ? () => _member(b, p) : null,
            ),
          ),
      ],
    );
  }

  Future<void> _editProfile(Map<String, dynamic> b, Map<String, dynamic>? p) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProfileSheet(board: b, initial: p),
    );
    if (v == null || !mounted) return;
    await _act('hrProfileSave', v, s.t('hr_profileSaved'));
  }

  Future<void> _member(Map<String, dynamic> b, Map<String, dynamic> p) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberScreen(board: b, profile: p, onEdit: () => _editProfile(b, p)),
      ),
    );
    await _load();
  }

  // ─────────────────────────── Feuilles et paie ───────────────────────────
  final Set<String> _sel = {};
  Widget _sheets(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    final me = '${b['me']}';
    final sheets = jsonList(b['timesheets']);
    final ready = sheets.where((x) => x['status'] == 'manager_validated' && '${x['user_id']}' != me).toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        OutlinedButton(
          key: const Key('hr-compute-admin'),
          onPressed: () async {
            final v = await showModalBottomSheet<Map<String, dynamic>>(
              context: context,
              isScrollControlled: true,
              builder: (_) => ComputeSheet(board: b),
            );
            if (v != null && context.mounted) await _act('hrTimesheetCompute', v, s.t('hr_computed'));
          },
          child: Text(s.t('hr_compute')),
        ),
        if (ready.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('hr_toPropose'), style: Theme.of(context).textTheme.titleSmall),
                  for (final x in ready)
                    CheckboxListTile(
                      key: Key('hr-sel-${x['id']}'),
                      contentPadding: EdgeInsets.zero,
                      value: _sel.contains('${x['id']}'),
                      title: Text(
                        '${_name(x['user_id'])} · ${hrDate(x['period_start'])} → ${hrDate(x['period_end'])} · ${fcfa(context, asInt(x['net_xof']))}',
                      ),
                      onChanged: (v) => setState(() => v == true ? _sel.add('${x['id']}') : _sel.remove('${x['id']}')),
                    ),
                  FilledButton(
                    key: const Key('hr-propose'),
                    onPressed: _sel.isEmpty
                        ? null
                        : () async {
                            final ids = _sel.toList();
                            _sel.clear();
                            await _act('hrPayrollPropose', {'sheet_ids': ids}, s.t('hr_proposed'));
                          },
                    child: Text(s.t('hr_propose')),
                  ),
                  Text(s.t('hr_proposeHelp'), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
        if (sheets.isEmpty) EmptyState(s.t('hr_noSheets'), icon: Icons.receipt_long_outlined),
        for (final x in sheets)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SheetTile(sheet: x, name: _name(x['user_id'])),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (x['status'] == 'draft' && b['is_admin'] == true && '${x['user_id']}' != me)
                        TextButton(
                          onPressed: () => _act('hrTimesheetValidate', {'sheet_id': x['id']}, s.t('hr_validated')),
                          child: Text(s.t('hr_validateSheet')),
                        ),
                      if (x['status'] == 'approved' && '${x['user_id']}' != me)
                        TextButton(
                          key: Key('hr-paid-${x['id']}'),
                          onPressed: () async {
                            final r = await showDialog<(String, String)>(
                              context: context,
                              builder: (_) => PaidViaDialog(title: s.t('hr_markPaid')),
                            );
                            if (r != null) {
                              await _act('hrTimesheetMarkPaid', {
                                'sheet_id': x['id'],
                                'reference': r.$2,
                                'via': r.$1,
                              }, s.t('hr_paidDone'));
                            }
                          },
                          child: Text(s.t('hr_markPaid')),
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

  // ─────────────────────────── Cotisations ───────────────────────────
  Widget _contributions(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    final admin = b['is_admin'] == true;
    final list = jsonList(b['contributions']);
    final label = {for (final c in list) '${c['code']}': '${c['label']}'};
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('hr_contribHelp'), style: Theme.of(context).textTheme.bodySmall),
        if (admin)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('hr-contrib-add'),
              onPressed: () => _editContribution(null),
              icon: const Icon(Icons.add),
              label: Text(s.t('hr_contribAdd')),
            ),
          ),
        if (list.isEmpty) EmptyState(s.t('hr_contribNone'), icon: Icons.account_balance_outlined),
        for (final c in list)
          Card(
            child: ListTile(
              title: Text('${c['label']}'),
              subtitle: Text(
                [
                  s.t('hr_ck_${c['kind']}'),
                  '${c['organism']}',
                  contributionRule(s, c),
                  '${s.t('hr_orgAccount')} : ${_recv(s, jsonMap(c['receiver']))}',
                ].join('\n'),
              ),
              isThreeLine: true,
              trailing: admin
                  ? PopupMenuButton<String>(
                      onSelected: (k) => k == 'edit' ? _editContribution(c) : _orgReceiver('${c['code']}'),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'edit', child: Text(s.t('hr_edit'))),
                        PopupMenuItem(value: 'receiver', child: Text(s.t('hr_orgAccount'))),
                      ],
                    )
                  : null,
            ),
          ),
        const SizedBox(height: 12),
        Text(s.t('hr_statements'), style: Theme.of(context).textTheme.titleSmall),
        if (list.isNotEmpty)
          OutlinedButton(
            key: const Key('hr-contrib-prepare'),
            onPressed: () async {
              final v = await showModalBottomSheet<Map<String, dynamic>>(
                context: context,
                builder: (_) => _PrepareSheet(contributions: list),
              );
              if (v != null && context.mounted) await _act('hrContribPrepare', v, s.t('hr_prepared'));
            },
            child: Text(s.t('hr_prepare')),
          ),
        for (final st in jsonList(b['statements']))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${label['${st['contribution']}'] ?? st['contribution']} · ${hrDate(st['month'])} · ${fcfa(context, asInt(st['total_xof']))}',
            ),
            subtitle: Text(s.t('hr_stt_${st['status']}')),
            trailing: st['status'] == 'approved'
                ? TextButton(
                    key: Key('hr-contrib-paid-${st['id']}'),
                    onPressed: () async {
                      final uri = await pickHrDoc(context, 'receipt');
                      if (uri == null || !context.mounted) return;
                      final r = await showDialog<(String, String)>(
                        context: context,
                        builder: (_) => PaidViaDialog(title: s.t('hr_markPaid')),
                      );
                      if (r != null) {
                        await _act('hrContribMarkPaid', {
                          'statement_id': st['id'],
                          'reference': r.$2,
                          'receipt': uri,
                          'via': r.$1,
                        }, s.t('hr_paidDone'));
                      }
                    },
                    child: Text(s.t('hr_markPaidReceipt')),
                  )
                : (st['receipt'] != null
                      ? IconButton(
                          tooltip: S.of(context).t('a11y_openDoc'),
                          icon: const Icon(Icons.receipt_outlined),
                          onPressed: () => openHrDoc(context, '${st['receipt']}'),
                        )
                      : null),
          ),
      ],
    );
  }

  String _recv(S s, Map<String, dynamic> r) => r.isEmpty
      ? s.t('hr_payNone')
      : (r['channel'] == 'momo' ? '${r['number'] ?? ''}' : '${r['bank_name'] ?? ''} ${r['account'] ?? ''}');

  Future<void> _editContribution(Map<String, dynamic>? c) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ContributionSheet(initial: c),
    );
    if (v == null || !mounted) return;
    await _act('hrContributionSave', v, s.t('hr_contribSaved'));
  }

  Future<void> _orgReceiver(String code) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ReceiverSheet(),
    );
    if (v == null || !mounted) return;
    final ticket = await askCode(context, purpose: 'treasury', intro: s.t('trs_codeHint'));
    if (ticket == null || !mounted) return;
    await _act('hrContributionReceiverSave', {'code': code, 'receiver': v, 'ticket': ticket}, s.t('hr_orgSaved'));
  }

  // ─────────────────────────── Modèles de contrat ───────────────────────────
  Widget _templates(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('hr_templateHelp'), style: Theme.of(context).textTheme.bodySmall),
        for (final x in jsonList(b['templates']))
          Card(
            child: ExpansionTile(
              key: Key('hr-template-${x['id']}'),
              title: Text('${x['title']}'),
              subtitle: Text('${s.t('hr_kind_${x['kind']}')} · v${x['version']} · ${s.t('hr_tst_${x['status']}')}'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                SelectableText('${x['body']}'),
                if (x['status'] == 'draft')
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: Key('hr-approve-${x['id']}'),
                      onPressed: () => _act('hrTemplateApprove', {'id': x['id']}, s.t('hr_templateApproved')),
                      child: Text(s.t('hr_templateApprove')),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ─────────────────────────── Santé ───────────────────────────
  Widget _health(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    final certs = jsonList(b['certs']).where((c) => c['status'] == 'submitted').toList();
    final leaves = jsonList(b['leaves']).where((c) => c['status'] == 'submitted').toList();
    Future<void> decide(String fn, Object? id, bool approve) async {
      if (approve) return _act(fn, {'id': id, 'approve': true}, s.t('hr_reviewDone'));
      final why = await _reason(s.t('hr_reject'), s.t('hr_why'));
      if (why != null && why.trim().isNotEmpty) {
        await _act(fn, {'id': id, 'approve': false, 'note': why.trim()}, s.t('hr_reviewDone'));
      }
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('hr_healthHelp'), style: Theme.of(context).textTheme.bodySmall),
        Text(s.t('hr_certTitle'), style: Theme.of(context).textTheme.titleSmall),
        if (certs.isEmpty) Text(s.t('hr_nothing')),
        for (final c in certs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${_name(c['user_id'])} · ${s.t('hr_cert_${c['result']}')} · ${hrDate(c['issued_on'])}'),
            subtitle: Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: () => openHrDoc(context, '${c['document']}'), child: Text(s.t('hr_openDoc'))),
                TextButton(
                  key: Key('hr-cert-ok-${c['id']}'),
                  onPressed: () => decide('hrCertReview', c['id'], true),
                  child: Text(s.t('hr_approve')),
                ),
                TextButton(onPressed: () => decide('hrCertReview', c['id'], false), child: Text(s.t('hr_reject'))),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Text(s.t('hr_leaveTitle'), style: Theme.of(context).textTheme.titleSmall),
        if (leaves.isEmpty) Text(s.t('hr_nothing')),
        for (final l in leaves)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${_name(l['user_id'])} · ${hrDate(l['start_on'])} → ${hrDate(l['end_on'])}'),
            subtitle: Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: () => openHrDoc(context, '${l['document']}'), child: Text(s.t('hr_openDoc'))),
                TextButton(onPressed: () => decide('hrLeaveReview', l['id'], true), child: Text(s.t('hr_accept'))),
                TextButton(onPressed: () => decide('hrLeaveReview', l['id'], false), child: Text(s.t('hr_refuse'))),
              ],
            ),
          ),
      ],
    );
  }

  // ─────────────────────────── Réglages ───────────────────────────
  Widget _settings(BuildContext context, Map<String, dynamic> b) {
    final s = S.of(context);
    final admin = b['is_admin'] == true;
    final st = jsonMap(b['settings']);
    String v(String k) => st[k] == null ? s.t('hr_notSet') : '${st[k]}';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('hr_settingsHelp'), style: Theme.of(context).textTheme.bodySmall),
        for (final k in const [
          'smig_monthly_xof',
          'overtime_multiplier',
          'bonus_per_point_xof',
          'bonus_cap_xof',
          'inactivity_minutes',
        ])
          ListTile(
            key: Key('hr-set-$k'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(s.t('hr_set_$k')),
            trailing: Text(v(k)),
          ),
        if (admin)
          OutlinedButton(
            key: const Key('hr-settings-edit'),
            onPressed: () async {
              final r = await showModalBottomSheet<Map<String, dynamic>>(
                context: context,
                isScrollControlled: true,
                builder: (_) => SettingsSheet(settings: st),
              );
              if (r != null && context.mounted) await _act('hrSettingsSave', r, s.t('hr_settingsSaved'));
            },
            child: Text(s.t('hr_edit')),
          ),
        const SizedBox(height: 12),
        Text(s.t('hr_taskTypes'), style: Theme.of(context).textTheme.titleSmall),
        if (jsonList(b['task_types']).isEmpty) Text(s.t('hr_noTypes')),
        for (final x in jsonList(b['task_types']))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('${x['label']}'),
            subtitle: Text(
              '${x['standard_minutes']} min · ${fcfa(context, asInt(x['hourly_rate_xof']))} / h${x['quality_required'] == true ? ' · ${s.t('hr_quality')}' : ''}',
            ),
            onTap: admin ? () => _editType(b, x) : null,
          ),
        if (admin)
          TextButton.icon(
            key: const Key('hr-type-add'),
            onPressed: () => _editType(b, null),
            icon: const Icon(Icons.add),
            label: Text(s.t('hr_addType')),
          ),
      ],
    );
  }

  Future<void> _editType(Map<String, dynamic> b, Map<String, dynamic>? x) async {
    final s = S.of(context);
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TaskTypeSheet(initial: x, activities: jsonList(b['activities'])),
    );
    if (r != null && mounted) await _act('hrTaskTypeSave', r, s.t('hr_typeSaved'));
  }
}

/// Règle d'une cotisation en clair (testée).
String contributionRule(S s, Map<String, dynamic> c) {
  String pct(Object? v) => '$v';
  final parts = <String>[
    if (c['employee_pct'] != null) s.t('hr_rEmployeePct', {'pct': pct(c['employee_pct'])}),
    if (c['employer_pct'] != null) s.t('hr_rEmployerPct', {'pct': pct(c['employer_pct'])}),
    if (c['employee_fixed_xof'] != null) s.t('hr_rEmployeeFixed', {'amount': '${c['employee_fixed_xof']} F CFA'}),
    if (c['employer_fixed_xof'] != null) s.t('hr_rEmployerFixed', {'amount': '${c['employer_fixed_xof']} F CFA'}),
    if (c['cap_monthly_xof'] != null) s.t('hr_rCap', {'amount': '${c['cap_monthly_xof']} F CFA'}),
    if (jsonList(c['brackets']).isNotEmpty)
      s.t('hr_rBrackets', {
        'list': jsonList(c['brackets'])
            .map(
              (x) => x['upto'] == null ? '${s.t('hr_above')} : ${x['pct']} %' : '≤ ${x['upto']} F CFA : ${x['pct']} %',
            )
            .join(', '),
      }),
  ];
  return parts.join(' · ');
}

/// Fiche d'un membre (administrateur) : assurance et urgence, contrats.
class MemberScreen extends StatefulWidget {
  const MemberScreen({super.key, required this.board, required this.profile, required this.onEdit});
  final Map<String, dynamic> board;
  final Map<String, dynamic> profile;
  final Future<void> Function() onEdit;
  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> {
  Map<String, dynamic>? _file;
  bool _loaded = false;
  bool _started = false;
  late List<Map<String, dynamic>> _contracts = [
    for (final c in jsonList(widget.board['contracts']))
      if (c['user_id'] == widget.profile['user_id']) c,
  ];

  String get _uid => '${widget.profile['user_id']}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final f = await api.fn('hrStaffFileView', {'user_id': _uid});
      final b = jsonMap(await api.fn('hrBoard', {}));
      if (mounted) {
        setState(() {
          _file = f == null ? null : jsonMap(f);
          _loaded = true;
          _contracts = [
            for (final c in jsonList(b['contracts']))
              if (c['user_id'] == _uid) c,
          ];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _act(String name, Map<String, dynamic> body, String done) async {
    if (await hrCall(context, name, body, done)) await _load();
  }

  Future<String?> _reason(String title, String label) => showDialog<String>(
    context: context,
    builder: (_) => ReasonDialog(title: title, label: label, okLabel: title, keyPrefix: 'hr-reason'),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = _file;
    final h = jsonMap(f?['health']);
    final pending = _contracts.any((c) => c['status'] == 'issued' || c['status'] == 'employee_signed');
    return Scaffold(
      appBar: AppBar(
        title: Text('${jsonMap(widget.board['names'])[_uid] ?? ''}'),
        actions: [
          IconButton(tooltip: s.t('hr_edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => widget.onEdit()),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(s.t('hr_fileTitle'), style: Theme.of(context).textTheme.titleSmall),
                if (f == null)
                  Text(s.t('hr_fileMissing'))
                else ...[
                  Text(
                    '${s.t('hr_cnss')} : ${f['cnss_number'] ?? '—'} · ${s.t('hr_insurer')} : ${f['insurer_member_number'] ?? '—'}',
                  ),
                  for (final x in jsonList(f['beneficiaries']))
                    Text(
                      '${s.t('hr_rel_${x['relation']}')} : ${x['first_names']} ${x['last_name']} (${hrDate(x['birth_date'])})',
                    ),
                  if (h.isEmpty)
                    Text(s.t('hr_noHealth'))
                  else if (h['unreadable'] == true)
                    Text(s.t('hr_unreadable'), style: TextStyle(color: Status.danger(context)))
                  else
                    Text(
                      '${s.t('hr_blood')} : ${h['blood_group'] == 'unknown' ? s.t('hr_unknown') : h['blood_group']} · ${s.t('hr_sting')} : ${s.t('hr_sting_${h['sting_allergy']}')}'
                      '${'${h['allergies'] ?? ''}'.isEmpty ? '' : ' · ${h['allergies']}'}'
                      '${'${h['emergency_treatment'] ?? ''}'.isEmpty ? '' : ' · ${s.t('hr_treatment')} : ${h['emergency_treatment']}'}',
                      key: const Key('hr-health-view'),
                    ),
                  Text(s.t('hr_fst_${f['status']}')),
                  if (f['status'] == 'submitted')
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          key: const Key('hr-file-ok'),
                          onPressed: () =>
                              _act('hrFileReview', {'user_id': _uid, 'approve': true}, s.t('hr_reviewDone')),
                          child: Text(s.t('hr_approve')),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            final why = await _reason(s.t('hr_reject'), s.t('hr_why'));
                            if (why != null && why.trim().isNotEmpty) {
                              await _act('hrFileReview', {
                                'user_id': _uid,
                                'approve': false,
                                'note': why.trim(),
                              }, s.t('hr_reviewDone'));
                            }
                          },
                          child: Text(s.t('hr_reject')),
                        ),
                      ],
                    ),
                ],
                const SizedBox(height: 16),
                Text(s.t('hr_contract'), style: Theme.of(context).textTheme.titleSmall),
                for (final c in _contracts)
                  ListTile(
                    key: Key('hr-mcontract-${c['id']}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${hrDate(c['start_on'])}${c['end_on'] == null ? '' : ' → ${hrDate(c['end_on'])}'} · ${s.t('hr_cst_${c['status']}')}',
                    ),
                    trailing: ['issued', 'employee_signed', 'active'].contains(c['status'])
                        ? TextButton(
                            onPressed: () async {
                              final why = await _reason(s.t('hr_closeContract'), s.t('hr_closeWhy'));
                              if (why == null || why.trim().length < 5) return;
                              final end = c['status'] == 'active'
                                  ? hrDay(DateTime.now().toUtc().add(const Duration(hours: 1)))
                                  : null;
                              await _act('hrContractClose', {
                                'contract_id': c['id'],
                                'end_on': end,
                                'note': why.trim(),
                              }, s.t('hr_contractClosed'));
                            },
                            child: Text(c['status'] == 'active' ? s.t('hr_endContract') : s.t('hr_cancelContract')),
                          )
                        : null,
                    onTap: () => Navigator.of(context)
                        .push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ContractScreen(id: '${c['id']}', canCountersign: c['status'] == 'employee_signed'),
                          ),
                        )
                        .then((_) => _load()),
                  ),
                if (!pending)
                  OutlinedButton(
                    key: const Key('hr-issue'),
                    onPressed: () async {
                      final r = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2025),
                        lastDate: DateTime(2040),
                      );
                      if (!context.mounted) return;
                      final start =
                          r?.start ??
                          await showDatePicker(context: context, firstDate: DateTime(2025), lastDate: DateTime(2040));
                      if (start == null || !context.mounted) return;
                      final end = r != null && r.end != r.start ? hrDay(r.end) : null;
                      await _act('hrContractIssue', {
                        'user_id': _uid,
                        'start_on': hrDay(start),
                        'end_on': end,
                      }, s.t('hr_issued'));
                    },
                    child: Text(s.t('hr_issue')),
                  ),
                Text(s.t('hr_issueHelp'), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
    );
  }
}

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({super.key, required this.board, this.initial});
  final Map<String, dynamic> board;
  final Map<String, dynamic>? initial;
  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  late final Map<String, dynamic> _i = widget.initial ?? const {};
  late String? _user = _i['user_id'] as String?;
  late String _kind = '${_i['kind'] ?? 'salaried'}';
  late String _period = '${_i['pay_period'] ?? 'month'}';
  late String? _manager = _i['manager_id'] as String?;
  late bool _taskPay = _i['task_pay'] == true;
  late bool _active = _i['active'] != false;
  late final _base = TextEditingController(text: _i['base_monthly_xof'] == null ? '' : '${_i['base_monthly_xof']}');
  late final _hours = TextEditingController(text: _i['weekly_hours'] == null ? '' : '${_i['weekly_hours']}');
  late final _rate = TextEditingController(text: _i['hourly_rate_xof'] == null ? '' : '${_i['hourly_rate_xof']}');
  late final _comm = TextEditingController(text: _i['commission_pct'] == null ? '' : '${_i['commission_pct']}');
  late final _job = TextEditingController(text: '${_i['job_title'] ?? ''}');
  late final _place = TextEditingController(text: '${_i['work_place'] ?? ''}');

  @override
  void dispose() {
    for (final c in [_base, _hours, _rate, _comm, _job, _place]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _needBase => _kind == 'salaried' || _kind == 'mixed';
  bool get _needComm => _kind == 'commission' || _kind == 'mixed';
  bool get _ready =>
      _user != null &&
      (!_needBase || (_num(_base.text) != null && (_num(_hours.text) ?? 0) > 0)) &&
      (!_needComm || _num(_comm.text) != null);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final names = jsonMap(widget.board['names']);
    final staff = jsonList(widget.board['staff']);
    final has = {for (final p in jsonList(widget.board['profiles'])) '${p['user_id']}'};
    final people = widget.initial != null
        ? ['${widget.initial!['user_id']}']
        : [
            for (final x in staff)
              if (!has.contains('${x['user_id']}') && x['user_id'] != widget.board['me']) '${x['user_id']}',
          ];
    void re(_) => setState(() {});
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _user,
              decoration: InputDecoration(labelText: s.t('hr_member')),
              items: [for (final u in people) DropdownMenuItem(value: u, child: Text('${names[u] ?? u}'))],
              onChanged: widget.initial != null ? null : (v) => setState(() => _user = v),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _kind,
              decoration: InputDecoration(labelText: s.t('hr_kindLabel')),
              items: [for (final k in kHrKinds) DropdownMenuItem(value: k, child: Text(s.t('hr_kind_$k')))],
              onChanged: (v) => setState(() => _kind = v ?? 'salaried'),
            ),
            TextField(
              controller: _job,
              maxLength: 120,
              decoration: InputDecoration(labelText: s.t('hr_jobTitle')),
            ),
            TextField(
              controller: _place,
              maxLength: 160,
              decoration: InputDecoration(labelText: s.t('hr_workPlace')),
            ),
            if (_needBase) ...[
              TextField(
                key: const Key('hr-pf-base'),
                controller: _base,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('hr_base')),
                onChanged: re,
              ),
              TextField(
                key: const Key('hr-pf-hours'),
                controller: _hours,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('hr_hours')),
                onChanged: re,
              ),
              TextField(
                controller: _rate,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('hr_hourly')),
              ),
            ],
            if (_needComm)
              TextField(
                controller: _comm,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: s.t('hr_commission')),
                onChanged: re,
              ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _period,
              decoration: InputDecoration(labelText: s.t('hr_payPeriod')),
              items: [
                for (final k in const ['week', 'fortnight', 'month'])
                  DropdownMenuItem(value: k, child: Text(s.t('hr_per_$k'))),
              ],
              onChanged: (v) => setState(() => _period = v ?? 'month'),
            ),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _manager,
              decoration: InputDecoration(labelText: s.t('hr_manager')),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('—')),
                for (final x in staff)
                  if (x['user_id'] != _user)
                    DropdownMenuItem<String?>(
                      value: '${x['user_id']}',
                      child: Text('${names['${x['user_id']}'] ?? x['user_id']}'),
                    ),
              ],
              onChanged: (v) => setState(() => _manager = v),
            ),
            if (_kind != 'task')
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _taskPay,
                title: Text(s.t('hr_taskPay')),
                onChanged: (v) => setState(() => _taskPay = v),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              title: Text(s.t('hr_activeProfile')),
              onChanged: (v) => setState(() => _active = v),
            ),
            FilledButton(
              key: const Key('hr-pf-save'),
              onPressed: !_ready
                  ? null
                  : () => Navigator.pop(context, {
                      'user_id': _user,
                      'kind': _kind,
                      'base_monthly_xof': _needBase ? _num(_base.text)?.round() : null,
                      'weekly_hours': _needBase ? _num(_hours.text) : null,
                      'hourly_rate_xof': _needBase ? _num(_rate.text)?.round() : null,
                      'task_pay': _kind == 'task' ? true : _taskPay,
                      'commission_pct': _needComm ? _num(_comm.text) : null,
                      'pay_period': _period,
                      'manager_id': _manager,
                      'activities': [
                        for (final a
                            in (widget.initial?['activities'] is List
                                ? widget.initial!['activities'] as List
                                : const []))
                          '$a',
                      ],
                      'job_title': _job.text.trim(),
                      'work_place': _place.text.trim(),
                      'active': _active,
                    }),
              child: Text(s.t('hr_save')),
            ),
          ],
        ),
      ),
    );
  }
}

class ContributionSheet extends StatefulWidget {
  const ContributionSheet({super.key, this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<ContributionSheet> {
  late final Map<String, dynamic> _i = widget.initial ?? const {};
  late final _code = TextEditingController(text: '${_i['code'] ?? ''}');
  late final _label = TextEditingController(text: '${_i['label'] ?? ''}');
  late final _org = TextEditingController(text: '${_i['organism'] ?? ''}');
  late final _ep = TextEditingController(text: _i['employee_pct'] == null ? '' : '${_i['employee_pct']}');
  late final _rp = TextEditingController(text: _i['employer_pct'] == null ? '' : '${_i['employer_pct']}');
  late final _ef = TextEditingController(text: _i['employee_fixed_xof'] == null ? '' : '${_i['employee_fixed_xof']}');
  late final _rf = TextEditingController(text: _i['employer_fixed_xof'] == null ? '' : '${_i['employer_fixed_xof']}');
  late final _cap = TextEditingController(text: _i['cap_monthly_xof'] == null ? '' : '${_i['cap_monthly_xof']}');
  late final List<(TextEditingController, TextEditingController)> _brackets = [
    for (final b in jsonList(_i['brackets']))
      (
        TextEditingController(text: b['upto'] == null ? '' : '${b['upto']}'),
        TextEditingController(text: '${b['pct']}'),
      ),
  ];
  late String _kind = '${_i['kind'] ?? 'cnss'}';
  late String _base = '${_i['base'] ?? 'gross'}';
  late final Set<String> _applies = {
    for (final k in (_i['applies_to'] is List ? _i['applies_to'] as List : const ['salaried', 'mixed'])) '$k',
  };
  late bool _active = _i['active'] != false;

  @override
  void dispose() {
    for (final c in [
      _code,
      _label,
      _org,
      _ep,
      _rp,
      _ef,
      _rf,
      _cap,
      for (final b in _brackets) ...[b.$1, b.$2],
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void re(_) => setState(() {});
    final brackets = [
      for (final b in _brackets)
        if (_num(b.$2.text) != null) {'upto': _num(b.$1.text)?.round(), 'pct': _num(b.$2.text)},
    ];
    final hasAmount = [_ep, _rp, _ef, _rf].any((c) => _num(c.text) != null) || brackets.isNotEmpty;
    final ready =
        RegExp(r'^[a-z][a-z0-9_]{1,39}$').hasMatch(_code.text) &&
        _label.text.trim().length >= 2 &&
        _org.text.trim().length >= 2 &&
        hasAmount &&
        _applies.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('hr-cf-code'),
              controller: _code,
              enabled: widget.initial == null,
              decoration: InputDecoration(labelText: s.t('hr_code')),
              onChanged: re,
            ),
            TextField(
              key: const Key('hr-cf-label'),
              controller: _label,
              decoration: InputDecoration(labelText: s.t('hr_label')),
              onChanged: re,
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _kind,
              decoration: InputDecoration(labelText: s.t('hr_nature')),
              items: [
                for (final k in const ['cnss', 'health', 'accident', 'income_tax', 'other'])
                  DropdownMenuItem(value: k, child: Text(s.t('hr_ck_$k'))),
              ],
              onChanged: (v) => setState(() => _kind = v ?? 'cnss'),
            ),
            TextField(
              key: const Key('hr-cf-org'),
              controller: _org,
              decoration: InputDecoration(labelText: s.t('hr_organism')),
              onChanged: re,
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _base,
              decoration: InputDecoration(labelText: s.t('hr_baseOf')),
              items: [
                for (final k in const ['gross', 'base']) DropdownMenuItem(value: k, child: Text(s.t('hr_cb_$k'))),
              ],
              onChanged: (v) => setState(() => _base = v ?? 'gross'),
            ),
            TextField(
              key: const Key('hr-cf-ep'),
              controller: _ep,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('hr_employeePct')),
              onChanged: re,
            ),
            TextField(
              controller: _rp,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('hr_employerPct')),
              onChanged: re,
            ),
            TextField(
              controller: _ef,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('hr_employeeFixed')),
              onChanged: re,
            ),
            TextField(
              controller: _rf,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('hr_employerFixed')),
              onChanged: re,
            ),
            TextField(
              controller: _cap,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('hr_cap')),
            ),
            const SizedBox(height: 8),
            Text(s.t('hr_bracketsHelp'), style: Theme.of(context).textTheme.bodySmall),
            for (final b in _brackets)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: b.$1,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: s.t('hr_upto')),
                      onChanged: re,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: b.$2,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: s.t('hr_pct')),
                      onChanged: re,
                    ),
                  ),
                ],
              ),
            TextButton(
              onPressed: () => setState(() => _brackets.add((TextEditingController(), TextEditingController()))),
              child: Text(s.t('hr_addBracket')),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final k in kHrKinds)
                  FilterChip(
                    label: Text(s.t('hr_kind_$k')),
                    selected: _applies.contains(k),
                    onSelected: (v) => setState(() => v ? _applies.add(k) : _applies.remove(k)),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              title: Text(s.t('hr_active')),
              onChanged: (v) => setState(() => _active = v),
            ),
            FilledButton(
              key: const Key('hr-cf-save'),
              onPressed: !ready
                  ? null
                  : () => Navigator.pop(context, {
                      'code': _code.text.trim(),
                      'label': _label.text.trim(),
                      'kind': _kind,
                      'organism': _org.text.trim(),
                      'base': _base,
                      'employee_pct': _num(_ep.text),
                      'employer_pct': _num(_rp.text),
                      'employee_fixed_xof': _num(_ef.text)?.round(),
                      'employer_fixed_xof': _num(_rf.text)?.round(),
                      'cap_monthly_xof': _num(_cap.text)?.round(),
                      'brackets': brackets.isEmpty ? null : brackets,
                      'applies_to': [
                        for (final k in kHrKinds)
                          if (_applies.contains(k)) k,
                      ],
                      'active': _active,
                    }),
              child: Text(s.t('hr_save')),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrepareSheet extends StatefulWidget {
  const _PrepareSheet({required this.contributions});
  final List<Map<String, dynamic>> contributions;
  @override
  State<_PrepareSheet> createState() => _PrepareSheetState();
}

class _PrepareSheetState extends State<_PrepareSheet> {
  String? _code;
  DateTime? _month;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _code,
            decoration: InputDecoration(labelText: s.t('hr_contribution')),
            items: [
              for (final c in widget.contributions)
                DropdownMenuItem(value: '${c['code']}', child: Text('${c['label']}')),
            ],
            onChanged: (v) => setState(() => _code = v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              _month == null ? s.t('hr_month') : '${_month!.month.toString().padLeft(2, '0')}/${_month!.year}',
            ),
            onTap: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime(2026), lastDate: DateTime.now());
              if (d != null) setState(() => _month = DateTime(d.year, d.month));
            },
          ),
          Text(s.t('hr_prepareHelp'), style: Theme.of(context).textTheme.bodySmall),
          FilledButton(
            onPressed: _code == null || _month == null
                ? null
                : () => Navigator.pop(context, {'code': _code, 'month': hrDay(_month!)}),
            child: Text(s.t('hr_prepare')),
          ),
        ],
      ),
    );
  }
}

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({super.key, required this.settings});
  final Map<String, dynamic> settings;
  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  static const _keys = [
    'smig_monthly_xof',
    'overtime_multiplier',
    'bonus_per_point_xof',
    'bonus_cap_xof',
    'inactivity_minutes',
  ];
  late final Map<String, TextEditingController> _c = {
    for (final k in _keys) k: TextEditingController(text: widget.settings[k] == null ? '' : '${widget.settings[k]}'),
  };
  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final inact = int.tryParse(_c['inactivity_minutes']!.text.trim());
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final k in _keys)
              TextField(
                key: Key('hr-ss-$k'),
                controller: _c[k],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: s.t('hr_set_$k')),
                onChanged: (_) => setState(() {}),
              ),
            FilledButton(
              key: const Key('hr-ss-save'),
              onPressed: inact == null || inact < 1
                  ? null
                  : () => Navigator.pop(context, {
                      'smig_monthly_xof': _num(_c['smig_monthly_xof']!.text)?.round(),
                      'overtime_multiplier': _num(_c['overtime_multiplier']!.text),
                      'bonus_per_point_xof': _num(_c['bonus_per_point_xof']!.text)?.round(),
                      'bonus_cap_xof': _num(_c['bonus_cap_xof']!.text)?.round(),
                      'inactivity_minutes': inact,
                    }),
              child: Text(s.t('hr_save')),
            ),
          ],
        ),
      ),
    );
  }
}

class TaskTypeSheet extends StatefulWidget {
  const TaskTypeSheet({super.key, this.initial, required this.activities});
  final Map<String, dynamic>? initial;
  final List<Map<String, dynamic>> activities;
  @override
  State<TaskTypeSheet> createState() => _TaskTypeSheetState();
}

class _TaskTypeSheetState extends State<TaskTypeSheet> {
  late final Map<String, dynamic> _i = widget.initial ?? const {};
  late final _code = TextEditingController(text: '${_i['code'] ?? ''}');
  late final _label = TextEditingController(text: '${_i['label'] ?? ''}');
  late final _std = TextEditingController(text: _i['standard_minutes'] == null ? '' : '${_i['standard_minutes']}');
  late final _exp = TextEditingController(text: _i['expected_per_hour'] == null ? '' : '${_i['expected_per_hour']}');
  late final _rate = TextEditingController(text: _i['hourly_rate_xof'] == null ? '' : '${_i['hourly_rate_xof']}');
  late String? _activity = _i['activity'] as String?;
  late bool _quality = _i['quality_required'] == true;
  late bool _active = _i['active'] != false;

  @override
  void dispose() {
    for (final c in [_code, _label, _std, _exp, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void re(_) => setState(() {});
    final ready =
        RegExp(r'^[a-z][a-z0-9_]{1,39}$').hasMatch(_code.text) &&
        _label.text.trim().length >= 2 &&
        (int.tryParse(_std.text.trim()) ?? 0) >= 1 &&
        (int.tryParse(_rate.text.trim()) ?? 0) >= 1;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _code,
              enabled: widget.initial == null,
              decoration: InputDecoration(labelText: s.t('hr_code')),
              onChanged: re,
            ),
            TextField(
              controller: _label,
              decoration: InputDecoration(labelText: s.t('hr_label')),
              onChanged: re,
            ),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _activity,
              decoration: InputDecoration(labelText: s.t('hr_activity')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(s.t('hr_noActivity'))),
                for (final a in widget.activities)
                  DropdownMenuItem<String?>(value: '${a['code']}', child: Text('${a['label']}')),
              ],
              onChanged: (v) => setState(() => _activity = v),
            ),
            TextField(
              controller: _std,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('hr_standard')),
              onChanged: re,
            ),
            TextField(
              controller: _exp,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('hr_expected')),
            ),
            TextField(
              controller: _rate,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('hr_rate')),
              onChanged: re,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _quality,
              title: Text(s.t('hr_quality')),
              onChanged: (v) => setState(() => _quality = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              title: Text(s.t('hr_active')),
              onChanged: (v) => setState(() => _active = v),
            ),
            FilledButton(
              onPressed: !ready
                  ? null
                  : () => Navigator.pop(context, {
                      'code': _code.text.trim(),
                      'label': _label.text.trim(),
                      'activity': _activity,
                      'standard_minutes': int.parse(_std.text.trim()),
                      'expected_per_hour': _num(_exp.text),
                      'hourly_rate_xof': int.parse(_rate.text.trim()),
                      'quality_required': _quality,
                      'active': _active,
                    }),
              child: Text(s.t('hr_save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paiement d'une paie ou de cotisations (0191) : moyen (virement, Mobile Money, espèces) et
/// référence. Le moyen choisit le compte de trésorerie débité par le moteur financier.
class PaidViaDialog extends StatefulWidget {
  const PaidViaDialog({super.key, required this.title});
  final String title;
  @override
  State<PaidViaDialog> createState() => _PaidViaDialogState();
}

class _PaidViaDialogState extends State<PaidViaDialog> {
  String _via = 'bank';
  final _ref = TextEditingController();

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = _ref.text.trim().length >= 3;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('hr_via')),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const Key('hr-via'),
            segments: [
              ButtonSegment(value: 'bank', label: Text(s.t('hr_viaBank'))),
              ButtonSegment(value: 'momo', label: Text(s.t('hr_viaMomo'))),
              ButtonSegment(value: 'cash', label: Text(s.t('hr_viaCash'))),
            ],
            selected: {_via},
            onSelectionChanged: (v) => setState(() => _via = v.first),
          ),
          TextField(
            key: const Key('hr-paid-ref'),
            controller: _ref,
            maxLength: 120,
            decoration: InputDecoration(labelText: s.t('hr_reference')),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('hr-paid-ok'),
          onPressed: ok ? () => Navigator.pop(context, (_via, _ref.text.trim())) : null,
          child: Text(s.t('hr_markPaid')),
        ),
      ],
    );
  }
}
