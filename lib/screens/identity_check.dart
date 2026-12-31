// Vérification d'identité par API (Didit, serveur 0239, 30/12/2026), comme le site
// (src/views/account/IdentityVerification.jsx et src/components/admin/IdentityAdmin.jsx).
// - Toute personne connectée : types exigés, lancement de sa vérification dans le module natif Didit
//   (pièce officielle + selfie), suivi du résultat. Le serveur crée la session (identityStart) et relit
//   toujours la décision chez Didit (identityRefresh) : le résultat rendu par le module n'est qu'un signal.
// - Administrateur : réglages Didit, règle par type de dossier, examen des cas, détail chiffré.
import 'dart:async';

import 'package:didit_sdk_core/sdk_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

const kIdentityPurposes = ['producer', 'bourse', 'courier', 'field', 'ambassador', 'staff'];

/// Lance le module natif Didit avec le jeton de session du serveur. Remplaçable dans les tests.
typedef IdentityLauncher = Future<String> Function(String token, String lang);

Future<String> _diditLaunch(String token, String lang) async {
  final r = await DiditSdk.startVerification(token, config: DiditConfig(languageCode: lang));
  return switch (r) {
    VerificationCompleted() => 'completed',
    VerificationCancelled() => 'cancelled',
    VerificationFailed() => 'failed',
  };
}

IdentityLauncher identityLauncher = _diditLaunch;

/// État lisible d'une vérification (mêmes règles que le site).
String identityState(Map<String, dynamic>? c) {
  if (c == null) return 'none';
  final st = '${c['status'] ?? ''}';
  if (st == 'Approved') {
    if (c['review_status'] == 'rejected') return 'rejected';
    if (c['review_status'] == 'pending') return 'review';
    final until = DateTime.tryParse('${c['valid_until'] ?? ''}');
    if (until != null && !until.isAfter(DateTime.now())) return 'expired';
    return 'approved';
  }
  if (st == 'In Review') return 'review';
  if (const ['Not Started', 'In Progress', 'Resubmitted', 'Awaiting User'].contains(st)) return 'open';
  return 'failed';
}

class IdentityScreen extends StatefulWidget {
  const IdentityScreen({super.key, this.only});

  /// Un seul type de dossier (lien depuis un dossier) ; sinon les types exigés et ceux déjà lancés.
  final String? only;
  @override
  State<IdentityScreen> createState() => _IdentityScreenState();
}

class _IdentityScreenState extends State<IdentityScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;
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
      final d = jsonMap(await AppScope.of(context).api.fn('identityMyStatus', {}));
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _start(String purpose, {Map<String, dynamic>? business}) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await api.fn(
        business == null ? 'identityStart' : 'identityBusinessStart',
        {
          'purpose': purpose,
          'language': s.lang,
          'platform': 'native',
          if (business != null) 'subject_type': business['subject_type'],
          if (business != null) 'subject_id': business['subject_id'],
        },
      ));
      final token = '${r['session_token'] ?? ''}';
      if (token.isEmpty) throw StateError('no_token');
      final outcome = await identityLauncher(token, s.lang);
      // Le module ne fait que signaler la fin : l'état réel est relu par le serveur chez Didit.
      final st = jsonMap(await api.fn('identityMyStatus', {}));
      final checks = business == null
          ? jsonList(st['checks'])
          : [
              for (final b in jsonList(st['businesses']))
                if (b['subject_type'] == business['subject_type'] && b['subject_id'] == business['subject_id'])
                  ...jsonList(b['checks']),
            ];
      final open = checks.where((c) => c['purpose'] == purpose && identityState(c) == 'open').take(1);
      for (final c in open) {
        try {
          await api.fn(business == null ? 'identityRefresh' : 'identityBusinessRefresh', {'check_id': c['id']});
        } catch (_) {}
      }
      if (outcome == 'failed') messenger.showSnackBar(SnackBar(content: Text(s.t('idc_failed'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    Widget body;
    if (d == null) {
      body = _error != null ? ErrorState(_error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    } else {
      final checks = jsonList(d['checks']);
      final required = [for (final p in (d['required'] as List? ?? const [])) '$p'];
      final purposes = widget.only != null && kIdentityPurposes.contains(widget.only)
          ? [widget.only!]
          : {...required, ...checks.map((c) => '${c['purpose']}')}.toList();
      final open = d['open'] == true;
      Map<String, dynamic>? latest(String p) {
        for (final c in checks) {
          if (c['purpose'] == p) return c;
        }
        return null;
      }

      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(s.t('idc_intro'), style: t.bodyMedium),
          const SizedBox(height: 12),
          if (!open) Text(s.t('idc_closed'), key: const Key('idc-closed'), style: t.bodySmall),
          if (purposes.isEmpty) Text(s.t('idc_nothing'), style: t.bodySmall),
          for (final p in purposes)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(s.t('idc_p_$p'), style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text(s.t('idc_s_${identityState(latest(p))}'), style: t.bodySmall),
                  if (open && !const ['approved', 'review'].contains(identityState(latest(p)))) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: Key('idc-start-$p'),
                      onPressed: _busy ? null : () => _start(p),
                      icon: const Icon(Icons.verified_user_outlined),
                      label: Text(identityState(latest(p)) == 'open' ? s.t('idc_resume') : s.t('idc_start')),
                    ),
                  ],
                ]),
              ),
            ),
          if (open && purposes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(s.t('idc_privacy'), style: t.bodySmall),
          ],
          if (widget.only == null && jsonList(d['businesses']).isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(s.t('idc_bizTitle'), style: t.titleMedium),
            Text(s.t('idc_bizIntro'), style: t.bodySmall),
            if (d['business_open'] != true) Text(s.t('idc_bizClosed'), key: const Key('idc-biz-closed'), style: t.bodySmall),
            for (final b in jsonList(d['businesses']))
              for (final p in [for (final x in (b['purposes'] as List? ?? const [])) '$x'])
                () {
                  Map<String, dynamic>? last;
                  for (final c in jsonList(b['checks'])) {
                    if (c['purpose'] == p) {
                      last = c;
                      break;
                    }
                  }
                  final state = identityState(last);
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('${b['name'] ?? s.t('idc_bizNoName')} · RCCM ${b['number']}', style: t.titleSmall),
                        Text(s.t('idc_bp_$p'), style: t.bodySmall),
                        const SizedBox(height: 4),
                        Text(s.t('idc_s_$state'), style: t.bodySmall),
                        if (d['business_open'] == true && !const ['approved', 'review'].contains(state)) ...[
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            key: Key('idc-biz-${b['subject_type']}-${b['subject_id']}-$p'),
                            onPressed: _busy ? null : () => _start(p, business: b),
                            icon: const Icon(Icons.business_outlined),
                            label: Text(state == 'open' ? s.t('idc_resume') : s.t('idc_bizStart')),
                          ),
                        ],
                      ]),
                    ),
                  );
                }(),
          ],
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('idc_title'))), body: body);
  }
}

// ── Administration ─────────────────────────────────────────────────────────────────────────────────────

class IdentityAdminScreen extends StatefulWidget {
  const IdentityAdminScreen({super.key});
  @override
  State<IdentityAdminScreen> createState() => _IdentityAdminScreenState();
}

class _IdentityAdminScreenState extends State<IdentityAdminScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;
  bool _started = false;
  bool _enabled = false;
  final _workflow = TextEditingController();
  final _days = TextEditingController();
  final _kybWorkflow = TextEditingController();
  bool _kybEnabled = false;
  List<Map<String, dynamic>> _rules = const [];
  List<Map<String, dynamic>> _bizRules = const [];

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
    _workflow.dispose();
    _days.dispose();
    _kybWorkflow.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('identityAdminBoard', {}));
      final st = jsonMap(d['settings']);
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
        _enabled = st['didit_enabled'] == true;
        _workflow.text = '${st['didit_workflow_id'] ?? ''}';
        _days.text = st['validity_days'] == null ? '' : '${st['validity_days']}';
        _rules = [
          for (final r in jsonList(d['rules']))
            {'purpose': r['purpose'], 'required': r['required'] == true, 'mode': r['mode']},
        ];
        _kybEnabled = st['kyb_enabled'] == true;
        _kybWorkflow.text = '${st['didit_kyb_workflow_id'] ?? ''}';
        _bizRules = [
          for (final r in jsonList(d['business_rules']))
            {'purpose': r['purpose'], 'required': r['required'] == true, 'mode': r['mode']},
        ];
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String name, Map<String, dynamic> body, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(name, body);
      messenger.showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, dynamic>> _patch(List<Map<String, dynamic>> list, String purpose, bool? required, String? mode) => [
        for (final r in list)
          if (r['purpose'] == purpose)
            () {
              final n = {...r, 'required': ?required, 'mode': ?mode};
              if (n['required'] == true && n['mode'] == null) n['mode'] = 'didit_then_human';
              return n;
            }()
          else
            r,
      ];

  void _setBizRule(String purpose, {bool? required, String? mode}) =>
      setState(() => _bizRules = _patch(_bizRules, purpose, required, mode));

  void _setRule(String purpose, {bool? required, String? mode}) {
    setState(() {
      _rules = [
        for (final r in _rules)
          if (r['purpose'] == purpose)
            () {
              final n = {...r, 'required': ?required, 'mode': ?mode};
              if (n['required'] == true && n['mode'] == null) n['mode'] = 'didit_then_human';
              return n;
            }()
          else
            r,
      ];
    });
  }

  Future<void> _save() {
    final s = S.of(context);
    final days = int.tryParse(_days.text.trim());
    final wf = _workflow.text.trim();
    return _act('identityAdminSave', {
      'settings': {
        'didit_enabled': _enabled,
        'didit_workflow_id': wf.isEmpty ? null : wf,
        'validity_days': days,
        'kyb_enabled': _kybEnabled,
        'didit_kyb_workflow_id': _kybWorkflow.text.trim().isEmpty ? null : _kybWorkflow.text.trim(),
      },
      'rules': _rules,
      'business_rules': _bizRules,
    }, s.t('idc_saved'));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('idc_adminTitle'))),
        body: _error != null ? ErrorState(_error!, onRetry: _load) : const Center(child: CircularProgressIndicator()),
      );
    }
    final keys = jsonMap(d['keys']);
    final checks = jsonList(d['checks']);
    final pending = checks.where((c) => c['review_status'] == 'pending').toList();
    final recent = checks.where((c) => c['review_status'] != 'pending').take(30).toList();
    final bizChecks = jsonList(d['business_checks']);
    final bizPending = bizChecks.where((c) => c['review_status'] == 'pending').toList();
    final bizRecent = bizChecks.where((c) => c['review_status'] != 'pending').take(30).toList();
    Widget flag(bool ok, String yes, String no) =>
        Chip(label: Text(ok ? yes : no), avatar: Icon(ok ? Icons.check_circle : Icons.error_outline, size: 18));
    return Scaffold(
      appBar: AppBar(title: Text(s.t('idc_adminTitle'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(s.t('idc_adminIntro'), style: t.bodyMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            flag(keys['api'] == true, s.t('idc_keyApiOk'), s.t('idc_keyApiMissing')),
            flag(keys['webhook'] == true, s.t('idc_keyHookOk'), s.t('idc_keyHookMissing')),
            flag(d['encryption'] == true, s.t('idc_encOk'), s.t('idc_encMissing')),
          ]),
          const SizedBox(height: 8),
          SelectableText(s.t('idc_webhookUrl', {'url': '${d['webhook_url'] ?? ''}'}), style: t.bodySmall),
          const Divider(height: 24),
          SwitchListTile(
            key: const Key('idc-enabled'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('idc_enabled')),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          TextField(
            key: const Key('idc-workflow'),
            controller: _workflow,
            decoration: InputDecoration(labelText: s.t('idc_workflow')),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('idc-days'),
            controller: _days,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('idc_validity'), helperText: s.t('idc_validityHelp')),
          ),
          const SizedBox(height: 16),
          Text(s.t('idc_rulesTitle'), style: t.titleMedium),
          for (final r in _rules)
            Card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SwitchListTile(
                  key: Key('idc-rule-${r['purpose']}'),
                  title: Text(s.t('idc_p_${r['purpose']}')),
                  value: r['required'] == true,
                  onChanged: (v) => _setRule('${r['purpose']}', required: v),
                ),
                if (r['required'] == true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final m in const ['didit_only', 'didit_then_human'])
                        ChoiceChip(
                          key: Key('idc-mode-${r['purpose']}-$m'),
                          label: Text(s.t('idc_m_$m')),
                          selected: r['mode'] == m,
                          onSelected: (_) => _setRule('${r['purpose']}', mode: m),
                        ),
                    ]),
                  ),
              ]),
            ),
          const Divider(height: 28),
          Text(s.t('idc_kybTitle'), style: t.titleMedium),
          Text(s.t('idc_kybHelp'), style: t.bodySmall),
          SwitchListTile(
            key: const Key('idc-kyb-enabled'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('idc_kybEnabled')),
            value: _kybEnabled,
            onChanged: (v) => setState(() => _kybEnabled = v),
          ),
          TextField(
            key: const Key('idc-kyb-workflow'),
            controller: _kybWorkflow,
            decoration: InputDecoration(labelText: s.t('idc_kybWorkflow')),
          ),
          for (final r in _bizRules)
            Card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SwitchListTile(
                  key: Key('idc-brule-${r['purpose']}'),
                  title: Text(s.t('idc_bizRule_${r['purpose']}')),
                  value: r['required'] == true,
                  onChanged: (v) => _setBizRule('${r['purpose']}', required: v),
                ),
                if (r['required'] == true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final m in const ['didit_only', 'didit_then_human'])
                        ChoiceChip(
                          key: Key('idc-bmode-${r['purpose']}-$m'),
                          label: Text(s.t('idc_bm_$m')),
                          selected: r['mode'] == m,
                          onSelected: (_) => _setBizRule('${r['purpose']}', mode: m),
                        ),
                    ]),
                  ),
              ]),
            ),
          const SizedBox(height: 12),
          FilledButton(key: const Key('idc-save'), onPressed: _busy ? null : _save, child: Text(s.t('save'))),
          const Divider(height: 32),
          Text(s.t('idc_pendingTitle', {'n': '${pending.length}'}), style: t.titleMedium),
          if (pending.isEmpty) Text(s.t('idc_nonePending'), style: t.bodySmall),
          for (final c in pending) _CheckCard(c: c, busy: _busy, onAct: _act),
          const SizedBox(height: 16),
          Text(s.t('idc_bizPendingTitle', {'n': '${bizPending.length}'}), style: t.titleMedium),
          if (bizPending.isEmpty) Text(s.t('idc_nonePending'), style: t.bodySmall),
          for (final c in bizPending) _CheckCard(c: c, busy: _busy, onAct: _act, business: true),
          if (bizRecent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(s.t('idc_bizRecentTitle'), style: t.titleMedium),
            for (final c in bizRecent) _CheckCard(c: c, busy: _busy, onAct: _act, business: true),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(s.t('idc_recentTitle'), style: t.titleMedium),
            for (final c in recent) _CheckCard(c: c, busy: _busy, onAct: _act),
          ],
        ]),
      ),
    );
  }
}

class _CheckCard extends StatefulWidget {
  const _CheckCard({required this.c, required this.busy, required this.onAct, this.business = false});
  final Map<String, dynamic> c;
  final bool business;
  final bool busy;
  final Future<void> Function(String, Map<String, dynamic>, String) onAct;
  @override
  State<_CheckCard> createState() => _CheckCardState();
}

class _CheckCardState extends State<_CheckCard> {
  Map<String, dynamic>? _detail;
  bool _loading = false;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_detail != null) return setState(() => _detail = null);
    setState(() => _loading = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('identityAdminDetail', {
        'check_id': widget.c['id'],
        'kind': widget.business ? 'business' : 'person',
      }));
      if (mounted) setState(() => _detail = r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final c = widget.c;
    final biz = widget.business;
    final id0 = jsonMap(jsonMap(_detail?['detail'])[biz ? 'company' : 'id_verification']);
    final reviewing = c['review_status'] == 'pending';
    return Card(
      key: Key('idc-check-${c['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            biz
                ? '${c['company_name'] ?? c['declared_name'] ?? s.t('idc_bizNoName')}'
                : '${c['full_name'] ?? s.t('idc_noName')}',
            style: t.titleSmall,
          ),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Chip(label: Text(s.t(biz ? 'idc_bp_${c['purpose']}' : 'idc_p_${c['purpose']}'))),
            Chip(label: Text('${c['status']}')),
            if (reviewing) Chip(label: Text(s.t('idc_r_${c['review_reason']}'))),
            if (c['review_status'] == 'approved' || c['review_status'] == 'rejected')
              Chip(label: Text(s.t('idc_rv_${c['review_status']}'))),
            if (c['name_match'] == false) Chip(label: Text(s.t('idc_nameMismatch'))),
            if (c['number_match'] == false) Chip(label: Text(s.t('idc_numberMismatch'))),
          ]),
          Text(
            (biz
                    ? [
                        if (c['declared_number'] != null) s.t('idc_declared', {'n': '${c['declared_number']}'}),
                        if (c['registration_number'] != null) s.t('idc_registry', {'n': '${c['registration_number']}'}),
                        c['registry_status'],
                      ]
                    : [c['document_type'], c['issuing_state']])
                .where((x) => x != null && '$x'.isNotEmpty)
                .join(' · '),
            style: t.bodySmall,
          ),
          TextButton(
            key: Key('idc-detail-${c['id']}'),
            onPressed: _loading ? null : _toggle,
            child: Text(_detail == null ? s.t('idc_showDetail') : s.t('idc_hideDetail')),
          ),
          if (_detail != null)
            _detail!['readable'] == true
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final e in id0.entries)
                      if (e.value is! Map && e.value is! List) Text('${e.key} : ${e.value}', style: t.bodySmall),
                  ])
                : Text(s.t('idc_unreadable'), style: t.bodySmall),
          if (reviewing) ...[
            TextField(
              controller: _note,
              maxLength: 500,
              decoration: InputDecoration(labelText: s.t('idc_note')),
            ),
            Wrap(spacing: 8, children: [
              FilledButton(
                key: Key('idc-approve-${c['id']}'),
                onPressed: widget.busy
                    ? null
                    : () => widget.onAct('identityAdminReview', {
                          'check_id': c['id'],
                          'decision': 'approved',
                          'kind': biz ? 'business' : 'person',
                          if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                        }, s.t('idc_reviewed')),
                child: Text(s.t('idc_approve')),
              ),
              OutlinedButton(
                key: Key('idc-reject-${c['id']}'),
                onPressed: widget.busy
                    ? null
                    : () => widget.onAct('identityAdminReview', {
                          'check_id': c['id'],
                          'decision': 'rejected',
                          'kind': biz ? 'business' : 'person',
                          if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                        }, s.t('idc_reviewed')),
                child: Text(s.t('idc_reject')),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
