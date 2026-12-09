// Finances dans l'application (propriétaire, 09/12/2026 : espace équipe natif rôle par rôle).
// Mêmes fonctions et mêmes règles que /admin/finances du site (moteur financier 0067) :
// financeBoard (soldes des comptes SYSCOHADA, mode du moteur, propositions), financeJournal
// (écritures en partie double), financeDecide (contre-signature : on ne valide jamais sa propre
// proposition, refus avec motif), financeCancel (retirer sa proposition). Administration et
// comptable ; toutes les règles sont dans les fonctions SQL. Les réglages et contre-passations se
// proposent sur le site.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'staff_space.dart' show AdminOnly, openOnSite;

const kFinanceRoles = {'admin', 'accountant'};

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];
int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String financeErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  final raw = errorText(context, e);
  for (final code in const [
    'same_person',
    'forbidden',
    'not_ready',
    'proposal_decided',
    'reason_required',
    'engine_off',
  ]) {
    if (raw.contains(code)) return s.t('fin_err_$code');
  }
  return raw;
}

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});
  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  Map<String, dynamic>? _board;
  List<Map<String, dynamic>>? _journal;
  Object? _error;
  bool _started = false;
  String _q = '';
  Timer? _debounce;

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
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final r = await Future.wait([
        api.fn('financeBoard', {}),
        api.fn('financeJournal', {'limit': 100, if (_q.trim().isNotEmpty) 'search': _q.trim()}),
      ]);
      if (!mounted) return;
      setState(() {
        _board = _map(r[0]);
        _journal = _list(r[1]);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _decide(Map<String, dynamic> p, bool approve) async {
    final s = S.of(context);
    String? note;
    if (!approve) {
      note = await showDialog<String>(context: context, builder: (_) => const _ReasonDialog());
      if (note == null || note.isEmpty) return;
    }
    if (!mounted) return;
    try {
      await AppScope.of(context).api.fn('financeDecide', {
        'proposal_id': p['id'],
        'approve': approve,
        'note': ?note,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(approve ? s.t('fin_approved') : s.t('fin_rejected'))),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(financeErrorText(context, e))));
      }
    }
  }

  Future<void> _cancel(Map<String, dynamic> p) async {
    try {
      await AppScope.of(context).api.fn('financeCancel', {'proposal_id': p['id']});
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(financeErrorText(context, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final pending = _list(_board?['proposals']).where((p) => p['status'] == 'pending').length;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('fin_title')),
          bottom: TabBar(
            tabs: [
              Tab(text: s.t('fin_accounts')),
              Tab(text: s.t('fin_journal')),
              Tab(
                child: pending == 0
                    ? Text(s.t('fin_toApprove'))
                    : Badge(label: Text('$pending'), child: Text(s.t('fin_toApprove'))),
              ),
            ],
          ),
        ),
        body: _error != null && _board == null
            ? Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(financeErrorText(context, _error!), textAlign: TextAlign.center),
              ))
            : _board == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  RefreshIndicator(onRefresh: _load, child: _accounts(context)),
                  RefreshIndicator(onRefresh: _load, child: _entries(context)),
                  RefreshIndicator(onRefresh: _load, child: _proposals(context)),
                ],
              ),
      ),
    );
  }

  Widget _accounts(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final b = _board!;
    final settings = _map(b['settings']);
    final mode = '${settings['engine_mode'] ?? 'off'}';
    final killed = settings['kill_switch'] == true;
    final byLedger = <String, List<Map<String, dynamic>>>{};
    for (final a in _list(b['accounts'])) {
      (byLedger['${a['ledger'] ?? ''}'] ??= []).add(a);
    }
    final en = Localizations.localeOf(context).languageCode == 'en';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: ListTile(
            key: const Key('fin-mode'),
            leading: Icon(
              killed ? Icons.pause_circle : Icons.account_balance,
              color: killed ? const Color(0xFFC62828) : Brand.gold,
            ),
            title: Text(s.t('fin_mode_$mode')),
            subtitle: Text([
              if (killed) s.t('fin_killed'),
              s.t('fin_events', {
                'posted': '${_int(_map(b['events'])['posted'])}',
                'rejected': '${_int(_map(b['events'])['rejected'])}',
              }),
            ].join(' · ')),
          ),
        ),
        for (final e in byLedger.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
            child: Text(e.key.isEmpty ? s.t('fin_ledger') : e.key, style: t.titleSmall),
          ),
          for (final a in e.value)
            ListTile(
              key: Key('fin-acc-${a['code']}'),
              dense: true,
              title: Text('${(en ? a['name_en'] : null) ?? a['name_fr'] ?? a['code']}'),
              subtitle: Text('${a['syscohada'] ?? ''} · ${a['code']}'),
              trailing: Text(
                fcfa(context, _int(a['balance'])),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _int(a['balance']) < 0 ? const Color(0xFFC62828) : null,
                ),
              ),
            ),
        ],
        const SizedBox(height: 16),
        AdminOnly(
          child: OutlinedButton.icon(
            onPressed: () => openOnSite('/admin/finances'),
            icon: const Icon(Icons.open_in_new),
            label: Text(s.t('fin_moreOnSite')),
          ),
        ),
      ],
    );
  }

  Widget _entries(BuildContext context) {
    final s = S.of(context);
    final items = _journal ?? const [];
    final en = Localizations.localeOf(context).languageCode == 'en';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        TextField(
          key: const Key('fin-search'),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: s.t('fin_search')),
          onChanged: (v) {
            _q = v;
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 500), () => unawaited(_load()));
          },
        ),
        const SizedBox(height: 8),
        if (items.isEmpty) EmptyState(s.t('fin_noEntries'), icon: Icons.receipt_long_outlined),
        for (final e in items)
          Card(
            child: ExpansionTile(
              key: Key('fin-entry-${e['code']}'),
              title: Text('${e['code'] ?? ''} · ${e['memo'] ?? e['kind'] ?? ''}'),
              subtitle: Text([
                dateTime(context, DateTime.tryParse('${e['posted_at'] ?? ''}')),
                if (e['mode'] == 'mirror') s.t('fin_mirror'),
                if (e['reversed'] == true) s.t('fin_reversed'),
              ].join(' · ')),
              children: [
                for (final l in _list(e['lines']))
                  ListTile(
                    dense: true,
                    title: Text('${l['syscohada'] ?? ''} ${(en ? l['name_en'] : null) ?? l['name_fr'] ?? l['account']}'),
                    subtitle: '${l['op_ref'] ?? ''}'.isEmpty ? null : Text('${l['op_ref']}'),
                    trailing: Text(
                      _int(l['debit']) > 0
                          ? '${s.t('fin_debit')} ${fcfa(context, _int(l['debit']))}'
                          : '${s.t('fin_credit')} ${fcfa(context, _int(l['credit']))}',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _proposals(BuildContext context) {
    final s = S.of(context);
    final me = '${_board?['me'] ?? ''}';
    final items = _list(_board?['proposals']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('fin_cosignNote'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        if (items.isEmpty) EmptyState(s.t('fin_noProposals'), icon: Icons.fact_check_outlined),
        for (final p in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('fin_kind_${p['kind']}'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(_describe(context, p)),
                  if ('${p['note'] ?? ''}'.isNotEmpty) Text('« ${p['note']} »'),
                  Text(
                    [
                      dateTime(context, DateTime.tryParse('${p['proposed_at'] ?? ''}')),
                      s.t('fin_status_${p['status']}'),
                      if ('${p['decision_note'] ?? ''}'.isNotEmpty) '${p['decision_note']}',
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (p['status'] == 'pending')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: p['proposed_by'] == me
                          ? Row(
                              children: [
                                Expanded(child: Text(s.t('fin_yours'))),
                                TextButton(onPressed: () => _cancel(p), child: Text(s.t('fin_withdraw'))),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    key: Key('fin-reject-${p['id']}'),
                                    onPressed: () => _decide(p, false),
                                    child: Text(s.t('fin_reject')),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton(
                                    key: Key('fin-approve-${p['id']}'),
                                    onPressed: () => _decide(p, true),
                                    child: Text(s.t('fin_approve')),
                                  ),
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _describe(BuildContext context, Map<String, dynamic> p) {
    final payload = _map(p['payload']);
    switch ('${p['kind']}') {
      case 'reverse':
        return '${payload['entry_id'] ?? ''}';
      case 'account_code':
        return '${payload['code'] ?? ''} → ${payload['syscohada'] ?? ''}';
      default:
        return payload.entries
            .map((e) => '${e.key} : ${e.value is num ? fcfa(context, _int(e.value)) : e.value}')
            .join('\n');
    }
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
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
      title: Text(s.t('fin_reject')),
      content: TextField(
        key: const Key('fin-reason'),
        controller: _c,
        maxLines: 3,
        maxLength: 1000,
        decoration: InputDecoration(labelText: s.t('fin_rejectReason')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('fin-reason-ok'),
          onPressed: () => Navigator.pop(context, _c.text.trim()),
          child: Text(s.t('fin_reject')),
        ),
      ],
    );
  }
}
