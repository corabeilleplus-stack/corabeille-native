// Finances dans l'application (propriétaire, 09/12/2026 : espace équipe natif rôle par rôle).
// Mêmes fonctions et mêmes règles que /admin/finances du site (moteur financier 0067) :
// financeBoard (soldes des comptes SYSCOHADA, mode du moteur, propositions), financeJournal
// (écritures en partie double), financeDecide (contre-signature : on ne valide jamais sa propre
// proposition, refus avec motif), financeCancel (retirer sa proposition). Administration et
// comptable ; toutes les règles sont dans les fonctions SQL. Aussi dans l'application (10/12/2026) :
// export du journal (financeExport, fichier CSV partagé), contre-passation et réglages du moteur
// proposés (financePropose, contre-signés par une autre personne), arrêt d'urgence (financeQuick).
import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:typed_data' show Uint8List;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/identity.dart';

import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../ui/reason_dialog.dart';
import 'staff_treasury.dart';
import 'package:go_router/go_router.dart';

const kFinanceRoles = {'admin', 'accountant'};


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
    'rates_over_100',
    'note_required',
    'status_invalid',
    'timesheet_blocked',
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
        _board = jsonMap(r[0]);
        _journal = jsonList(r[1]);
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
      note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(
          title: s.t('fin_reject'),
          label: s.t('fin_rejectReason'),
          okLabel: s.t('fin_reject'),
          keyPrefix: 'fin',
        ),
      );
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

  /// Export du journal (comme le site) : fichier CSV partagé depuis le téléphone.
  Future<void> _export() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(
        start: DateTime(DateTime.now().year, DateTime.now().month),
        end: DateTime.now(),
      ),
    );
    if (range == null || !mounted) return;
    String day(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    try {
      final rows = jsonList(
        await AppScope.of(context).api.fn('financeExport', {'from': day(range.start), 'to': day(range.end)}),
      );
      const cols = ['date', 'piece', 'journal', 'mode', 'compte', 'code', 'libelle_compte', 'libelle', 'operation', 'debit', 'credit'];
      String cell(dynamic v) {
        final t = '${v ?? ''}';
        return RegExp(r'[;"\n\r]').hasMatch(t) ? '"${t.replaceAll('"', '""')}"' : t;
      }

      final csv = StringBuffer('\uFEFF${cols.join(';')}\r\n');
      for (final r in rows) {
        csv.write('${cols.map((c) => cell(r[c])).join(';')}\r\n');
      }
      final name = 'journal-${day(range.start)}-${day(range.end)}.csv';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(Uint8List.fromList(utf8.encode(csv.toString())), mimeType: 'text/csv', name: name)],
          fileNameOverrides: [name],
          subject: name,
        ),
      );
      messenger.showSnackBar(SnackBar(content: Text(s.t('fin_exported'))));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(financeErrorText(context, e))));
    }
  }

  /// Contre-passation d'une écriture : proposée avec motif, puis contre-signée par un autre.
  Future<void> _reverse(Map<String, dynamic> e) async {
    final s = S.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('fin_reverse'), okLabel: s.t('fin_propose'), keyPrefix: 'fin-rev'),
    );
    if (note == null || !mounted) return;
    await _propose({'kind': 'reverse', 'payload': {'entry_id': e['id']}, 'note': note});
  }

  Future<void> _propose(Map<String, dynamic> body) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmIdentity(context)) return;
    if (!mounted) return;
    try {
      await AppScope.of(context).api.fn('financePropose', body);
      messenger.showSnackBar(SnackBar(content: Text(s.t('fin_proposed'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(financeErrorText(context, e))));
    }
  }

  Future<void> _proposeSettings() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SettingsSheet(settings: jsonMap(_board?['settings'])),
    );
    if (v == null || v.isEmpty || !mounted) return;
    await _propose({'kind': 'settings', 'payload': v});
  }

  /// Arrêt d'urgence du moteur (immédiat, comme le bouton du site).
  Future<void> _kill() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('fin_kill')),
        content: Text(s.t('fin_killText')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('fin-kill-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('fin_kill'))),
        ],
      ),
    );
    if (ok != true || !mounted || !await confirmIdentity(context) || !mounted) return;
    try {
      await AppScope.of(context).api.fn('financeQuick', {'action': 'kill'});
      messenger.showSnackBar(SnackBar(content: Text(s.t('fin_killDone'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(financeErrorText(context, e))));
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
    final pending = jsonList(_board?['proposals']).where((p) => p['status'] == 'pending').length;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('fin_title')),
          actions: [
            IconButton(
              key: const Key('fin-payouts'),
              tooltip: s.t('poq_title'),
              icon: const Icon(Icons.outbox_outlined),
              onPressed: () => context.push('/equipe/finances/sorties'),
            ),
            IconButton(
              key: const Key('fin-producer-taxes'),
              tooltip: s.t('ptb_title'),
              icon: const Icon(Icons.account_balance_outlined),
              onPressed: () => context.push('/equipe/finances/taxes-producteurs'),
            ),
          ],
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
    final settings = jsonMap(b['settings']);
    final mode = '${settings['engine_mode'] ?? 'off'}';
    final killed = settings['kill_switch'] == true;
    final byLedger = <String, List<Map<String, dynamic>>>{};
    for (final a in jsonList(b['accounts'])) {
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
              color: killed ? Status.danger(context) : Brand.gold,
            ),
            title: Text(s.t('fin_mode_$mode')),
            subtitle: Text([
              if (killed) s.t('fin_killed'),
              s.t('fin_events', {
                'posted': '${asInt(jsonMap(b['events'])['posted'])}',
                'rejected': '${asInt(jsonMap(b['events'])['rejected'])}',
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
                fcfa(context, asInt(a['balance'])),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: asInt(a['balance']) < 0 ? Status.danger(context) : null,
                ),
              ),
            ),
        ],
        const SizedBox(height: 16),
        // Export, réglages du moteur et arrêt d'urgence : dans l'application (10/12/2026).
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('fin-treasury'),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(
                    builder: (_) => TreasuryScreen(balances: {
                      for (final a in jsonList(_board?['accounts'])) '${a['code']}': asInt(a['balance']),
                    }),
                  ))
                  .then((_) => _load()),
              icon: const Icon(Icons.savings_outlined),
              label: Text(s.t('trs_title')),
            ),
            OutlinedButton.icon(
              key: const Key('fin-export'),
              onPressed: _export,
              icon: const Icon(Icons.file_download_outlined),
              label: Text(s.t('fin_export')),
            ),
            if (_board?['is_admin'] == true) ...[
              OutlinedButton.icon(
                key: const Key('fin-settings'),
                onPressed: _proposeSettings,
                icon: const Icon(Icons.tune),
                label: Text(s.t('fin_settings')),
              ),
              OutlinedButton.icon(
                key: const Key('fin-kill'),
                style: OutlinedButton.styleFrom(foregroundColor: Status.danger(context)),
                onPressed: _kill,
                icon: const Icon(Icons.power_settings_new),
                label: Text(s.t('fin_kill')),
              ),
            ],
          ],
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
                if (e['reversed'] != true && e['id'] != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: Key('fin-reverse-${e['code']}'),
                      onPressed: () => _reverse(e),
                      icon: const Icon(Icons.undo),
                      label: Text(s.t('fin_reverse')),
                    ),
                  ),
                for (final l in jsonList(e['lines']))
                  ListTile(
                    dense: true,
                    title: Text('${l['syscohada'] ?? ''} ${(en ? l['name_en'] : null) ?? l['name_fr'] ?? l['account']}'),
                    subtitle: '${l['op_ref'] ?? ''}'.isEmpty ? null : Text('${l['op_ref']}'),
                    trailing: Text(
                      asInt(l['debit']) > 0
                          ? '${s.t('fin_debit')} ${fcfa(context, asInt(l['debit']))}'
                          : '${s.t('fin_credit')} ${fcfa(context, asInt(l['credit']))}',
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
    final items = jsonList(_board?['proposals']);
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
    final payload = jsonMap(p['payload']);
    switch ('${p['kind']}') {
      case 'reverse':
        return '${payload['entry_id'] ?? ''}';
      case 'account_code':
        return '${payload['code'] ?? ''} → ${payload['syscohada'] ?? ''}';
      case 'rates':
        final names = {
          for (final a in jsonList(_board?['accounts'])) '${a['code']}': '${a['name_fr'] ?? a['code']}',
        };
        return [
          S.of(context).t('fin_ratesFor', {'activity': '${payload['activity'] ?? ''}'}),
          for (final e in jsonMap(payload['rates']).entries) '${names[e.key] ?? e.key} : ${e.value} %',
        ].join('\n');
      case 'contributions':
        return S.of(context).t('fin_contributionsOf', {
          'code': '${payload['contribution'] ?? ''}',
          'amount': fcfa(context, asInt(payload['total_xof'])),
        });
      case 'payroll':
        return S.of(context).t('fin_payrollOf', {
          'count': '${jsonList(payload['sheets']).length}',
          'amount': fcfa(context, asInt(payload['total_net_xof'])),
        });
      default:
        return payload.entries
            .map((e) => '${e.key} : ${e.value is num ? fcfa(context, asInt(e.value)) : e.value}')
            .join('\n');
    }
  }
}

/// Proposition de réglages du moteur (contre-signée par une autre personne, comme sur le site).
class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({required this.settings});
  final Map<String, dynamic> settings;
  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

const _kCaps = [
  'cap_payout_xof',
  'cap_beneficiary_day_xof',
  'cap_day_xof',
  'cosign_fieldwork_xof',
  'cosign_loan_xof',
  'cosign_producer_xof',
  'cosign_refund_xof',
  'cosign_courier_xof',
];

class _SettingsSheetState extends State<_SettingsSheet> {
  late String _mode = '${widget.settings['engine_mode'] ?? 'off'}';
  late final Map<String, TextEditingController> _c = {
    for (final k in _kCaps) k: TextEditingController(text: widget.settings[k] == null ? '' : '${widget.settings[k]}'),
    'cosign_valid_hours': TextEditingController(
      text: widget.settings['cosign_valid_hours'] == null ? '' : '${widget.settings['cosign_valid_hours']}',
    ),
  };

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Seulement ce qui change (le serveur refuse une proposition vide).
  Map<String, dynamic> _changes() {
    final out = <String, dynamic>{};
    if (_mode != '${widget.settings['engine_mode'] ?? 'off'}') out['engine_mode'] = _mode;
    for (final e in _c.entries) {
      final t = e.value.text.trim();
      final v = t.isEmpty ? null : int.tryParse(t);
      if (t.isNotEmpty && v == null) continue;
      final before = widget.settings[e.key] == null ? null : asInt(widget.settings[e.key]);
      if (v != before) out[e.key] = v;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final changes = _changes();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('fin_settings'), style: Theme.of(context).textTheme.titleLarge),
            Text(s.t('fin_settingsHelp'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                for (final m in const ['off', 'mirror', 'real']) ButtonSegment(value: m, label: Text(s.t('fin_mode_$m'))),
              ],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            const SizedBox(height: 8),
            for (final k in [..._kCaps, 'cosign_valid_hours'])
              TextField(
                key: Key('fin-set-$k'),
                controller: _c[k],
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.t('fin_set_$k'),
                  suffixText: k == 'cosign_valid_hours' ? 'h' : 'F CFA',
                  helperText: s.t('fin_setEmpty'),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('fin-set-ok'),
              onPressed: changes.isEmpty ? null : () => Navigator.pop(context, changes),
              child: Text(s.t('fin_propose')),
            ),
          ],
        ),
      ),
    );
  }
}
