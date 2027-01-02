// Prêts de matériel dans l'application (parité du 28/12/2026) : mêmes fonctions et mêmes règles que
// le site (src/views/modules/EquipmentCatalog.jsx, src/components/modules/prets/*).
//  • Catalogue (/materiel, public) : matériel, caution, prix par jour, disponibilité ; demande après
//    acceptation des clauses (version enregistrée), téléphone vérifié exigé par le serveur.
//  • Mes prêts (/mes-prets) : état, montants, code et QR de remise, paiement, somme due, caution.
//  • Équipe (/equipe/prets, administration et boutique) : demandes, remise et retour par le code
//    avec photos, historique, matériel, cautions à vérifier (quatre yeux), clauses et pénalité.
// Un nouveau matériel ou un réglage vide n'est jamais pré-rempli.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import '../ui/qr_view.dart';
import '../theme.dart';
<<<<<<< HEAD
import '../ui/cosign_box.dart';
=======
>>>>>>> origin/main

const _photoTypes = {'image/jpeg', 'image/png', 'image/webp'};

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

String loanErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('ln_errors_${e.message}')) return s.t('ln_errors_${e.message}');
  if (e is ApiError && e.message != null && RegExp(r'^[a-z_]+$').hasMatch(e.message!)) return s.t('ln_errors_failed');
  return errorText(context, e);
}

String _day(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '—';
  final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

Widget _amounts(BuildContext context, List<(String, String)> rows) => Table(
      columnWidths: const {1: IntrinsicColumnWidth()},
      children: [
        for (final (k, v) in rows)
          TableRow(children: [
            Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(k)),
            Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
      ],
    );

// ── Catalogue ──────────────────────────────────────────────────────────────────────────────────────────
class LoansCatalogScreen extends StatefulWidget {
  const LoansCatalogScreen({super.key});
  @override
  State<LoansCatalogScreen> createState() => _LoansCatalogScreenState();
}

class _LoansCatalogScreenState extends State<LoansCatalogScreen> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('loansCatalog', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final signedIn = AppScope.of(context).auth.signedIn;
    final d = _d;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final items = jsonList(d['items']);
      final terms = d['terms'] == null ? null : jsonMap(d['terms']);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('ln_catalog_intro')),
          if (signedIn)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('ln-mine'),
                icon: const Icon(Icons.inventory_2_outlined),
                onPressed: () => context.push('/mes-prets'),
                label: Text(s.t('ln_catalog_mine')),
              ),
            ),
          if (d['open'] != true || items.isEmpty) EmptyState(s.t('ln_catalog_empty')),
          if (d['open'] == true)
            for (final i in items)
              Card(
                key: Key('ln-item-${i['id']}'),
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if ('${i['photo_url'] ?? ''}'.isNotEmpty) NetImage('${i['photo_url']}', height: 160),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('${i['name']}', style: Theme.of(context).textTheme.titleMedium),
                      if ('${i['description'] ?? ''}'.isNotEmpty) Text('${i['description']}', style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 6),
                      _amounts(context, [
                        (s.t('ln_catalog_deposit'), fcfa(context, asIntOrNull(i['deposit_xof']))),
                        (s.t('ln_catalog_perDay'), fcfa(context, asIntOrNull(i['daily_rate_xof']))),
                        (s.t('ln_catalog_maxDays'), s.t('ln_catalog_days', {'count': '${i['max_days']}'})),
                        (s.t('ln_catalog_available'), '${i['available'] ?? 0}'),
                      ]),
                      const SizedBox(height: 6),
                      if (!signedIn)
                        OutlinedButton(onPressed: () => context.push('/moi'), child: Text(s.t('ln_catalog_signIn')))
                      else
                        FilledButton(
                          key: Key('ln-ask-${i['id']}'),
                          onPressed: asInt(i['available']) < 1 || terms == null
                              ? null
                              : () async {
                                  final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LoanRequestScreen(item: i, terms: terms)));
                                  if (done == true) await _load();
                                },
                          child: Text(s.t(asInt(i['available']) < 1 ? 'ln_catalog_unavailable' : 'ln_catalog_ask')),
                        ),
                    ]),
                  ),
                ]),
              ),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('ln_catalog_title'))), body: body);
  }
}

class LoanRequestScreen extends StatefulWidget {
  const LoanRequestScreen({super.key, required this.item, required this.terms});
  final Map<String, dynamic> item;
  final Map<String, dynamic> terms;
  @override
  State<LoanRequestScreen> createState() => _LoanRequestScreenState();
}

class _LoanRequestScreenState extends State<LoanRequestScreen> {
  final _qty = TextEditingController(), _days = TextEditingController();
  bool _accepted = false, _busy = false, _needPhone = false;

  @override
  void dispose() {
    _qty.dispose();
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final i = widget.item, t = widget.terms;
    final available = asInt(i['available']), maxDays = asInt(i['max_days']);
    final q = int.tryParse(_qty.text.trim()), d = int.tryParse(_days.text.trim());
    final valid = q != null && q >= 1 && q <= available && d != null && d >= 1 && d <= maxDays;
    final deposit = valid ? asInt(i['deposit_xof']) * q : null;
    final rental = valid ? asInt(i['daily_rate_xof']) * d * q : null;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ln_request_title', {'name': '${i['name']}'}))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(s.t('ln_request_intro')),
        TextField(
          key: const Key('ln-r-qty'),
          controller: _qty,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: s.t('ln_request_quantity'), helperText: '1 – $available'),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('ln-r-days'),
          controller: _days,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: s.t('ln_request_days', {'max': '$maxDays'})),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        if (deposit != null && rental != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _amounts(context, [
                (s.t('ln_request_deposit'), fcfa(context, deposit)),
                (s.t('ln_request_rental'), fcfa(context, rental)),
                (s.t('ln_request_total'), fcfa(context, deposit + rental)),
              ]),
            ),
          ),
        Card(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.t('ln_request_warningTitle'), style: Theme.of(context).textTheme.titleSmall),
              Text('• ${s.t('ln_request_warnPenalty', {'amount': fcfa(context, asIntOrNull(t['penalty_per_day_xof']))})}'),
              Text('• ${s.t('ln_request_warnDebt')}'),
              Text('• ${s.t('ln_request_warnRefund')}'),
            ]),
          ),
        ),
        SectionTitle(s.t('ln_request_terms', {'version': '${t['version']}'})),
        Container(
          constraints: const BoxConstraints(maxHeight: 240),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(Radii.s)),
          child: SingleChildScrollView(child: Text('${t['text'] ?? ''}')),
        ),
        CheckboxListTile(
          key: const Key('ln-r-accept'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _accepted,
          title: Text(s.t('ln_request_accept', {'version': '${t['version']}'})),
          onChanged: (v) => setState(() => _accepted = v == true),
        ),
        if (_needPhone)
          Card(
            child: ListTile(
              leading: const Icon(Icons.phone_outlined),
              title: Text(s.t('ln_errors_phone_required')),
              trailing: TextButton(
                key: const Key('ln-r-phone'),
                onPressed: () async {
                  await context.push('/compte');
                  if (mounted) setState(() => _needPhone = false);
                },
                child: Text(s.t('ln_phone_verify')),
              ),
            ),
          ),
        FilledButton(
          key: const Key('ln-r-send'),
          onPressed: _busy || !_accepted || !valid || _needPhone
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await AppScope.of(context).api.fn('loanRequest', {
                      'item_id': i['id'],
                      'quantity': q,
                      'days': d,
                      'terms_version': t['version'],
                      'accept_terms': true,
                    });
                    if (!context.mounted) return;
                    _snack(context, s.t('ln_request_sent'));
                    Navigator.pop(context, true);
                  } catch (e) {
                    if (!context.mounted) return;
                    if (e is ApiError && e.message == 'phone_required') setState(() => _needPhone = true);
                    _snack(context, loanErrorText(context, e));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(s.t('ln_request_send')),
        ),
      ]),
    );
  }
}

// ── Mes prêts ──────────────────────────────────────────────────────────────────────────────────────────
class MyLoansScreen extends StatefulWidget {
  const MyLoansScreen({super.key});
  @override
  State<MyLoansScreen> createState() => _MyLoansScreenState();
}

class _MyLoansScreenState extends State<MyLoansScreen> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('loansMine', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pay(Map<String, dynamic> l, String kind) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    try {
      final p = jsonMap(await api.fn('loanPayPrepare', {'loan_id': l['id'], 'kind': kind}));
      if (!mounted) return;
      final ok = await payWithMobileMoney(
        context,
        amount: asInt(p['amount']),
        partnerId: '${p['partnerId']}',
        description: s.t(kind == 'debt' ? 'ln_mine_payDebtFor' : 'ln_mine_payFor', {'name': '${l['item_name']}'}),
        confirm: (ref) async {
          await api.fn('loanPayConfirm', {'loan_id': l['id'], 'kind': kind, 'transaction_id': ref});
        },
      );
      if (ok == true && mounted) {
        _snack(context, s.t('ln_mine_paid'));
        await _load();
      }
    } catch (e) {
      if (mounted) _snack(context, loanErrorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final loans = jsonList(d['loans']);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(icon: const Icon(Icons.storefront_outlined), onPressed: () => context.push('/materiel'), label: Text(s.t('ln_mine_catalog'))),
          ),
          if (d['blocked'] != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(leading: const Icon(Icons.block), title: Text(s.t('ln_mine_blocked_${d['blocked']}'))),
            ),
          if (loans.isEmpty) EmptyState(s.t('ln_mine_empty')),
          for (final l in loans) _myLoan(l),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('ln_mine_title'))), body: body);
  }

  Widget _myLoan(Map<String, dynamic> l) {
    final s = S.of(context);
    final status = '${l['status']}';
    final debtDue = asInt(l['debt_xof']) > 0 && l['debt_paid_at'] == null;
    final payout = l['payout'] == null ? null : jsonMap(l['payout']);
    final code = l['handover_code'];
    return Card(
      key: Key('ln-l-${l['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${l['quantity']} × ${l['item_name']}', style: Theme.of(context).textTheme.titleMedium)),
            Chip(label: Text(s.t('ln_status_$status'))),
          ]),
          Text(s.t('ln_mine_requestedOn', {'date': _day(l['created_at']), 'count': '${l['days']}'}), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          _amounts(context, [
            (s.t('ln_request_deposit'), fcfa(context, asIntOrNull(l['deposit_xof']))),
            (s.t('ln_request_rental'), fcfa(context, asIntOrNull(l['rental_xof']))),
            if (l['due_on'] != null) (s.t('ln_mine_dueOn'), _day(l['due_on'])),
            if (status == 'returned') ...[
              (
                s.t('ln_mine_penalty'),
                '${fcfa(context, asIntOrNull(l['penalty_xof']))}${asInt(l['days_late']) > 0 ? ' (${s.t('ln_mine_daysLate', {'count': '${l['days_late']}'})})' : ''}'
              ),
              if (asInt(l['damage_xof']) > 0) (s.t('ln_mine_damage'), fcfa(context, asIntOrNull(l['damage_xof']))),
              (s.t('ln_mine_refund'), fcfa(context, asIntOrNull(l['refund_xof']))),
            ],
          ]),
          if (l['decision_note'] != null) Text('${l['decision_note']}', style: Theme.of(context).textTheme.bodySmall),
          if (l['damage_note'] != null) Text('${l['damage_note']}', style: Theme.of(context).textTheme.bodySmall),
          if (payout != null) Text(s.t('ln_mine_payout_${payout['status']}', {'amount': fcfa(context, asIntOrNull(payout['amount_xof']))})),
          if (code != null && status != 'approved')
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                QrView('$code', size: 120),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.t('ln_mine_codeTitle'), style: Theme.of(context).textTheme.titleSmall),
                    SelectableText('$code', key: const Key('ln-code'), style: const TextStyle(fontSize: 24, letterSpacing: 4, fontFeatures: [FontFeature.tabularFigures()])),
                    Text(s.t('ln_mine_codeHelp'), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ]),
            ),
          Wrap(spacing: 8, children: [
            if (status == 'approved')
              FilledButton(
                key: Key('ln-pay-${l['id']}'),
                onPressed: () => _pay(l, 'loan'),
                child: Text(s.t('ln_mine_pay', {'amount': fcfa(context, asInt(l['deposit_xof']) + asInt(l['rental_xof']))})),
              ),
            if (debtDue)
              FilledButton(
                key: Key('ln-debt-${l['id']}'),
                onPressed: () => _pay(l, 'debt'),
                child: Text(s.t('ln_mine_payDebt', {'amount': fcfa(context, asIntOrNull(l['debt_xof']))})),
              ),
            if (status == 'requested' || status == 'approved')
              OutlinedButton(
                key: Key('ln-cancel-${l['id']}'),
                onPressed: () async {
                  try {
                    await AppScope.of(context).api.fn('loanCancel', {'loan_id': l['id']});
                    if (!mounted) return;
                    _snack(context, s.t('ln_mine_cancelled'));
                    await _load();
                  } catch (e) {
                    if (mounted) _snack(context, loanErrorText(context, e));
                  }
                },
                child: Text(s.t('ln_mine_cancel')),
              ),
          ]),
        ]),
      ),
    );
  }
}

// ── Équipe ─────────────────────────────────────────────────────────────────────────────────────────────
class LoansTeamScreen extends StatefulWidget {
  const LoansTeamScreen({super.key});
  @override
  State<LoansTeamScreen> createState() => _LoansTeamScreenState();
}

class _LoansTeamScreenState extends State<LoansTeamScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  String _tab = 'requests';

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('loansAdmin', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<bool> _act(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return true;
      _snack(context, s.t(done));
      await _load();
      return true;
    } catch (e) {
      if (mounted) _snack(context, loanErrorText(context, e));
      return false;
    }
  }

  Future<String?> _ask(String label, {int min = 1, bool optional = false}) =>
      showDialog<String>(context: context, builder: (_) => _TextDialog(label: label, min: min, optional: optional));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(loanErrorText(context, _error!))));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final admin = d['admin'] == true;
      final loans = jsonList(d['loans']);
      final requested = loans.where((l) => l['status'] == 'requested').toList();
      final ongoing = loans.where((l) => ['approved', 'paid', 'handed_over'].contains(l['status'])).toList();
      final history = loans.where((l) => ['returned', 'refused', 'cancelled'].contains(l['status'])).toList();
      final tabs = {
        'requests': s.t('ln_admin_tabRequests', {'count': '${requested.length}'}),
        'ongoing': s.t('ln_admin_tabOngoing', {'count': '${ongoing.length}'}),
        'history': s.t('ln_admin_tabHistory'),
        'items': s.t('ln_admin_tabItems'),
        'payouts': s.t('ln_admin_tabPayouts'),
        if (admin) 'settings': s.t('ln_admin_tabSettings'),
      };
      final tab = tabs.containsKey(_tab) ? _tab : 'requests';
      List<Widget> list(List<Map<String, dynamic>> rows, Widget Function(Map<String, dynamic>) extra) =>
          rows.isEmpty ? [Text(s.t('ln_admin_none'))] : [for (final l in rows) _line(l, extra(l))];
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          if (d['module_on'] != true) Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('ln_admin_moduleOff')))),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final e in tabs.entries)
              ChoiceChip(key: Key('ln-tab-${e.key}'), label: Text(e.value), selected: tab == e.key, onSelected: (_) => setState(() => _tab = e.key)),
          ]),
          const SizedBox(height: 8),
          ...switch (tab) {
            'requests' => list(requested, (l) => Wrap(spacing: 8, children: [
                  FilledButton(
                    key: Key('ln-accept-${l['id']}'),
                    onPressed: () async {
                      final n = await _ask(s.t('ln_admin_note'), min: 0, optional: true);
                      if (n != null) await _act('loanDecide', {'loan_id': l['id'], 'accept': true, if (n.isNotEmpty) 'note': n}, 'ln_admin_accepted');
                    },
                    child: Text(s.t('ln_admin_accept')),
                  ),
                  OutlinedButton(
                    key: Key('ln-refuse-${l['id']}'),
                    onPressed: () async {
                      final n = await _ask(s.t('ln_admin_note'), min: 3);
                      if (n != null) await _act('loanDecide', {'loan_id': l['id'], 'accept': false, 'note': n}, 'ln_admin_refused');
                    },
                    child: Text(s.t('ln_admin_refuse')),
                  ),
                ])),
            'ongoing' => list(ongoing, (l) => switch ('${l['status']}') {
                  'approved' => Text(s.t('ln_admin_waitingPayment'), style: Theme.of(context).textTheme.bodySmall),
                  final st => FilledButton(
                      key: Key('ln-hand-${l['id']}'),
                      onPressed: () async {
                        final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LoanHandoverScreen(loan: l, returning: st == 'handed_over')));
                        if (done == true) await _load();
                      },
                      child: Text(s.t(st == 'handed_over' ? 'ln_admin_returnTitle' : 'ln_admin_handoverTitle')),
                    ),
                }),
            'history' => list(history, (l) => l['status'] == 'returned' ? Text(_settled(l)) : const SizedBox.shrink()),
            'items' => _items(d),
            'payouts' => _payouts(d, loans, admin),
            _ => [_LoanSettings(settings: d['settings'] == null ? const {} : jsonMap(d['settings']), onSave: (v) => _act('loanSettingsSave', v, 'ln_admin_settingsSaved'))],
          },
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('ln_admin_title'))), body: body);
  }

  String _settled(Map<String, dynamic> l) => S.of(context).t('ln_admin_settled', {
        'penalty': fcfa(context, asIntOrNull(l['penalty_xof'])),
        'damage': fcfa(context, asIntOrNull(l['damage_xof'])),
        'refund': fcfa(context, asIntOrNull(l['refund_xof'])),
        'debt': fcfa(context, asIntOrNull(l['debt_xof'])),
      });

  Widget _line(Map<String, dynamic> l, Widget extra) {
    final s = S.of(context);
    return Card(
      key: Key('ln-tl-${l['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${l['quantity']} × ${l['item_name']}', style: Theme.of(context).textTheme.titleMedium)),
            Chip(label: Text(s.t('ln_status_${l['status']}'))),
          ]),
          Text('${l['borrower_name'] ?? '—'} · ${s.t('ln_mine_requestedOn', {'date': _day(l['created_at']), 'count': '${l['days']}'})}'),
          Text([
            s.t('ln_admin_amounts', {'deposit': fcfa(context, asIntOrNull(l['deposit_xof'])), 'rental': fcfa(context, asIntOrNull(l['rental_xof']))}),
            if (l['due_on'] != null) '${s.t('ln_mine_dueOn')} ${_day(l['due_on'])}',
          ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          extra,
        ]),
      ),
    );
  }

  List<Widget> _items(Map<String, dynamic> d) {
    final s = S.of(context);
    final items = jsonList(d['items']);
    Future<void> edit([Map<String, dynamic>? i]) async {
      final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => LoanItemFormScreen(item: i)));
      if (v != null) await _act('loanItemSave', v, 'ln_admin_itemSaved');
    }

    return [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(key: const Key('ln-item-new'), icon: const Icon(Icons.add), onPressed: edit, label: Text(s.t('ln_admin_itemNew'))),
      ),
      for (final i in items)
        CompactTile(
          icon: i['active'] == true ? Icons.check_circle_outline : Icons.pause_circle_outline,
          title: '${i['name']}',
          subtitle: '${s.t('ln_admin_itemLine', {'count': '${i['quantity_total']}', 'deposit': fcfa(context, asIntOrNull(i['deposit_xof'])), 'rate': fcfa(context, asIntOrNull(i['daily_rate_xof']))})} · ${s.t(i['active'] == true ? 'ln_admin_itemOn' : 'ln_admin_itemOff')}',
          onTap: () => edit(i),
        ),
    ];
  }

  List<Widget> _payouts(Map<String, dynamic> d, List<Map<String, dynamic>> loans, bool admin) {
    final s = S.of(context);
    final byLoan = {for (final l in loans) l['id']: l};
    final open = jsonList(d['payouts']).where((p) => p['status'] != 'sent').toList();
    if (open.isEmpty) return [Text(s.t('ln_admin_noPayouts'))];
    return [
      for (final p in open)
        Builder(builder: (context) {
          final loan = byLoan[p['loan_id']];
          final status = '${p['status']}';
          final same = loan?['returned_by'] != null && loan?['returned_by'] == d['me'];
          final canReview = status == 'to_review' || (status == 'disputed' && admin);
          final mine = loan?['borrower_id'] == d['me'];
          return Card(
            key: Key('ln-p-${p['id']}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(s.t('ln_admin_payoutLine', {'amount': fcfa(context, asIntOrNull(p['amount_xof'])), 'name': '${loan?['borrower_name'] ?? '—'}'}), style: Theme.of(context).textTheme.titleSmall)),
                  Chip(label: Text(s.t('ln_mine_payoutStatus_$status'))),
                ]),
                if (loan != null) Text('${loan['quantity']} × ${loan['item_name']} · ${_settled(loan)}', style: Theme.of(context).textTheme.bodySmall),
                if (loan?['damage_note'] != null) Text('${loan!['damage_note']}', style: Theme.of(context).textTheme.bodySmall),
                if (p['review_note'] != null) Text('${s.t('ln_admin_reviewNoteShown')} ${p['review_note']}'),
                if (p['last_error'] != null) Text('${p['last_error']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                _LoanProofs(loanId: '${p['loan_id']}'),
                if (canReview && same) Text(s.t('ln_admin_reviewSamePerson'), style: Theme.of(context).textTheme.bodySmall),
                if (canReview && !same) ...[
                  Text(s.t('ln_admin_reviewHelp'), style: Theme.of(context).textTheme.bodySmall),
                  Wrap(spacing: 8, children: [
                    FilledButton(
                      key: Key('ln-approve-${p['id']}'),
                      onPressed: () async {
                        final n = await _ask(s.t('ln_admin_reviewNote'), min: 0, optional: true);
                        if (n != null) await _act('loanPayoutReview', {'payout_id': p['id'], 'approve': true, if (n.isNotEmpty) 'note': n}, 'ln_admin_reviewApproved');
                      },
                      child: Text(s.t('ln_admin_reviewApprove')),
                    ),
                    OutlinedButton(
                      key: Key('ln-dispute-${p['id']}'),
                      onPressed: () async {
                        final n = await _ask(s.t('ln_admin_reviewNote'), min: 3);
                        if (n != null) await _act('loanPayoutReview', {'payout_id': p['id'], 'approve': false, 'note': n}, 'ln_admin_reviewDisputed');
                      },
                      child: Text(s.t('ln_admin_reviewDispute')),
                    ),
                  ]),
                ],
                if (status == 'pending') Text(s.t('ln_admin_payoutAuto'), style: Theme.of(context).textTheme.bodySmall),
                Wrap(spacing: 8, children: [
                  if (admin && ['pending', 'failed'].contains(status) && !mine)
                    FilledButton.icon(
                      key: Key('ln-send-${p['id']}'),
                      icon: const Icon(Icons.send_to_mobile),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            content: Text(s.t('fw_sendConfirm', {'a': fcfa(context, asIntOrNull(p['amount_xof']))})),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('fw_back'))),
                              FilledButton(key: const Key('ln-send-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('fw_yes'))),
                            ],
                          ),
                        );
                        if (ok == true) await _act('pawapaySend', {'source': 'loan', 'ref': '${p['id']}'}, 'fw_sendDone');
                      },
                      label: Text(s.t('fw_sendMoney')),
                    ),
                  if (admin && ['pending', 'disputed', 'failed'].contains(status))
                    OutlinedButton(
                      key: Key('ln-mark-${p['id']}'),
                      onPressed: () async {
                        final ref = await _ask(s.t('ln_admin_payoutRef'));
                        if (ref != null) await _act('loanPayoutMark', {'payout_id': p['id'], 'status': 'sent', 'reference': ref}, 'ln_admin_payoutMarked');
                      },
                      child: Text(s.t('ln_admin_payoutSent')),
                    ),
                  if (admin && ['pending', 'failed'].contains(status) && !mine) CosignBox(source: 'loan', refId: '${p['id']}'),
                ]),
              ]),
            ),
          );
        }),
    ];
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.label, this.min = 1, this.optional = false});
  final String label;
  final int min;
  final bool optional;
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
    final len = _c.text.trim().length;
    final ok = widget.optional ? (len == 0 || len >= widget.min) : len >= widget.min;
    return AlertDialog(
      content: TextField(key: const Key('ln-text'), controller: _c, maxLength: 1000, autofocus: true, decoration: InputDecoration(labelText: widget.label), onChanged: (_) => setState(() {})),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('fw_back'))),
        FilledButton(key: const Key('ln-text-send'), onPressed: ok ? () => Navigator.pop(context, _c.text.trim()) : null, child: Text(s.t('fw_send'))),
      ],
    );
  }
}

class _LoanProofs extends StatefulWidget {
  const _LoanProofs({required this.loanId});
  final String loanId;
  @override
  State<_LoanProofs> createState() => _LoanProofsState();
}

class _LoanProofsState extends State<_LoanProofs> {
  Map<String, dynamic>? _urls;
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget group(String key, String alt, List list) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.t(key, {'count': '${list.length}'})),
          if (list.isNotEmpty)
            SizedBox(
              height: 100,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final (i, u) in list.indexed)
                  Padding(padding: const EdgeInsets.only(right: 6), child: Semantics(label: s.t(alt, {'n': '${i + 1}'}), child: NetImage('$u', height: 100, width: 130))),
              ]),
            ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextButton(
        key: Key('ln-proofs-${widget.loanId}'),
        onPressed: () async {
          setState(() => _open = !_open);
          if (_open && _urls == null) {
            try {
              final r = jsonMap(await AppScope.of(context).api.fn('loanPhotoUrls', {'loan_id': widget.loanId}));
              if (mounted) setState(() => _urls = r);
            } catch (e) {
              if (mounted) _snack(this.context, loanErrorText(this.context, e));
            }
          }
        },
        child: Text(s.t(_open ? 'ln_admin_hideProofs' : 'ln_admin_showProofs')),
      ),
      if (_open && _urls != null) ...[
        group('ln_admin_proofHandover', 'ln_admin_proofAltHandover', _urls!['handover'] as List? ?? const []),
        group('ln_admin_proofReturn', 'ln_admin_proofAltReturn', _urls!['return'] as List? ?? const []),
      ],
    ]);
  }
}

/// Remise ou retour : code à 6 chiffres de l'emprunteur, photos d'état ; au retour, état et dégâts.
class LoanHandoverScreen extends StatefulWidget {
  const LoanHandoverScreen({super.key, required this.loan, required this.returning});
  final Map<String, dynamic> loan;
  final bool returning;
  @override
  State<LoanHandoverScreen> createState() => _LoanHandoverScreenState();
}

class _LoanHandoverScreenState extends State<LoanHandoverScreen> {
  final _code = TextEditingController(), _condition = TextEditingController(), _damage = TextEditingController(), _note = TextEditingController();
  final _photos = <String>[];
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _condition, _damage, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _photoTypes, maxBytes: 8 * 1024 * 1024);
    if (m == null) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('loanPhotoUpload', {'loan_id': widget.loan['id'], 'content_type': m.type}));
      await uploadToSlot(api, {'bucket': 'loan-proofs', 'path': slot['path'], 'token': slot['token']}, m);
      if (mounted) setState(() => _photos.add('${slot['uri']}'));
    } catch (e) {
      if (mounted) _snack(context, e is ApiError ? loanErrorText(context, e) : s.t('ln_errors_upload_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = widget.loan;
    final damageText = _damage.text.trim();
    final damage = damageText.isEmpty ? 0 : int.tryParse(damageText);
    final ok = RegExp(r'^\d{6}$').hasMatch(_code.text.trim()) &&
        _photos.isNotEmpty &&
        (!widget.returning || (damage != null && damage >= 0 && (damage == 0 || _note.text.trim().length >= 3)));
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.returning ? 'ln_admin_returnTitle' : 'ln_admin_handoverTitle'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text('${l['quantity']} × ${l['item_name']} · ${l['borrower_name'] ?? '—'}', style: Theme.of(context).textTheme.titleMedium),
        TextField(
          key: const Key('ln-h-code'),
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(labelText: s.t('ln_admin_code')),
          onChanged: (_) => setState(() {}),
        ),
        Text(s.t('ln_admin_photos', {'count': '${_photos.length}'})),
        Wrap(spacing: 6, children: [
          for (final p in _photos) InputChip(label: Text(p.split('/').last), onDeleted: () => setState(() => _photos.remove(p))),
          if (_photos.length < 6)
            ActionChip(key: const Key('ln-h-photo'), avatar: const Icon(Icons.add_a_photo_outlined), label: Text(s.t('fw_addPhoto')), onPressed: _busy ? null : _addPhoto),
        ]),
        if (_photos.isEmpty) Text(s.t('ln_admin_photosRequired'), style: Theme.of(context).textTheme.bodySmall),
        if (widget.returning) ...[
          TextField(controller: _condition, maxLength: 1000, decoration: InputDecoration(labelText: s.t('ln_admin_condition'))),
          TextField(
            key: const Key('ln-h-damage'),
            controller: _damage,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('ln_admin_damage')),
            onChanged: (_) => setState(() {}),
          ),
        ],
        TextField(
          key: const Key('ln-h-note'),
          controller: _note,
          maxLength: 1000,
          decoration: InputDecoration(labelText: s.t(widget.returning ? 'ln_admin_damageNote' : 'ln_admin_note')),
          onChanged: (_) => setState(() {}),
        ),
        if (widget.returning) Text(s.t('ln_admin_penaltyAuto', {'amount': fcfa(context, asIntOrNull(l['penalty_per_day_xof']))}), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('ln-h-send'),
          onPressed: _busy || !ok
              ? null
              : () async {
                  setState(() => _busy = true);
                  final base = {
                    'loan_id': l['id'],
                    'code': _code.text.trim(),
                    'photos': _photos,
                    if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                  };
                  try {
                    await AppScope.of(context).api.fn(widget.returning ? 'loanReturn' : 'loanHandover', {
                      ...base,
                      if (widget.returning) ...{
                        if (_condition.text.trim().isNotEmpty) 'condition': _condition.text.trim(),
                        'damage_xof': damage,
                      },
                    });
                    if (!context.mounted) return;
                    _snack(context, s.t(widget.returning ? 'ln_admin_returnedDone' : 'ln_admin_handedDone'));
                    Navigator.pop(context, true);
                  } catch (e) {
                    if (context.mounted) _snack(context, loanErrorText(context, e));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(s.t(widget.returning ? 'ln_admin_confirmReturn' : 'ln_admin_confirmHandover')),
        ),
      ]),
    );
  }
}

/// Fiche d'un matériel. Nouveau matériel : quantité, caution, prix et durée à saisir (rien d'inventé),
/// et il part « retiré ».
class LoanItemFormScreen extends StatefulWidget {
  const LoanItemFormScreen({super.key, this.item});
  final Map<String, dynamic>? item;
  @override
  State<LoanItemFormScreen> createState() => _LoanItemFormScreenState();
}

class _LoanItemFormScreenState extends State<LoanItemFormScreen> {
  static const _nums = ['quantity_total', 'deposit_xof', 'daily_rate_xof', 'max_days'];
  late final _c = {
    for (final k in ['name', 'description', 'photo_url', ..._nums]) k: TextEditingController(text: widget.item?[k] == null ? '' : '${widget.item![k]}'),
  };
  late bool _active = widget.item?['active'] == true;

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
    final n = {for (final k in _nums) k: int.tryParse(_c[k]!.text.trim())};
    final photo = _c['photo_url']!.text.trim();
    final photoOk = photo.isEmpty || (Uri.tryParse(photo)?.hasScheme == true && photo.startsWith('http'));
    final ok = _c['name']!.text.trim().length >= 2 &&
        photoOk &&
        n['quantity_total'] != null && n['quantity_total']! >= 0 && n['quantity_total']! <= 10000 &&
        n['deposit_xof'] != null && n['deposit_xof']! >= 0 &&
        n['daily_rate_xof'] != null && n['daily_rate_xof']! >= 0 &&
        n['max_days'] != null && n['max_days']! >= 1 && n['max_days']! <= 365;
    Widget f(String k, String label, {TextInputType? type, int? max, int lines = 1}) => TextField(
          key: Key('ln-i-$k'),
          controller: _c[k],
          keyboardType: type,
          maxLength: max,
          maxLines: lines,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
        );
    return Scaffold(
      appBar: AppBar(title: Text(widget.item == null ? s.t('ln_admin_itemNew') : s.t('ln_admin_itemEdit', {'name': '${widget.item!['name']}'}))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        f('name', s.t('ln_admin_itemName'), max: 160),
        f('photo_url', s.t('ln_admin_itemPhoto'), type: TextInputType.url, max: 2000),
        f('quantity_total', s.t('ln_admin_itemQuantity'), type: TextInputType.number),
        f('max_days', s.t('ln_admin_itemMaxDays'), type: TextInputType.number),
        f('deposit_xof', s.t('ln_admin_itemDeposit'), type: TextInputType.number),
        f('daily_rate_xof', s.t('ln_admin_itemRate'), type: TextInputType.number),
        f('description', s.t('ln_admin_itemDescription'), max: 4000, lines: 3),
        SwitchListTile(key: const Key('ln-i-active'), contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('ln_admin_itemActive'))),
        FilledButton(
          key: const Key('ln-i-save'),
          onPressed: !ok
              ? null
              : () => Navigator.pop(context, {
                    if (widget.item?['id'] != null) 'id': widget.item!['id'],
                    'name': _c['name']!.text.trim(),
                    'description': _c['description']!.text.trim(),
                    'photo_url': photo,
                    for (final k in _nums) k: n[k],
                    'active': _active,
                  }),
          child: Text(s.t('ln_admin_itemSave')),
        ),
      ]),
    );
  }
}

/// Clauses et pénalité (administration). Seules les valeurs saisies et changées sont envoyées.
class _LoanSettings extends StatefulWidget {
  const _LoanSettings({required this.settings, required this.onSave});
  final Map<String, dynamic> settings;
  final Future<bool> Function(Map<String, dynamic>) onSave;
  @override
  State<_LoanSettings> createState() => _LoanSettingsState();
}

class _LoanSettingsState extends State<_LoanSettings> {
  late final _penalty = TextEditingController(text: widget.settings['loan_penalty_per_day_xof'] == null ? '' : '${widget.settings['loan_penalty_per_day_xof']}');
  late final _version = TextEditingController(text: '${widget.settings['loan_terms_version'] ?? ''}');
  late final _text = TextEditingController(text: '${widget.settings['loan_terms_text'] ?? ''}');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_penalty, _version, _text]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _changes() {
    final out = <String, dynamic>{};
    final p = _penalty.text.trim();
    if (p.isNotEmpty && p != '${widget.settings['loan_penalty_per_day_xof'] ?? ''}') {
      final n = int.tryParse(p);
      if (n == null || n < 0) return null;
      out['loan_penalty_per_day_xof'] = n;
    }
    final v = _version.text.trim(), t = _text.text.trim();
    if (v.isNotEmpty && v != '${widget.settings['loan_terms_version'] ?? ''}') out['loan_terms_version'] = v;
    if (t.isNotEmpty && t != '${widget.settings['loan_terms_text'] ?? ''}') {
      if (t.length < 20) return null;
      out['loan_terms_text'] = t;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ch = _changes();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('ln_admin_settingsIntro'), style: Theme.of(context).textTheme.bodySmall),
          TextField(key: const Key('ln-s-penalty'), controller: _penalty, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ln_admin_penalty')), onChanged: (_) => setState(() {})),
          TextField(key: const Key('ln-s-version'), controller: _version, maxLength: 40, decoration: InputDecoration(labelText: s.t('ln_admin_termsVersion')), onChanged: (_) => setState(() {})),
          TextField(
            key: const Key('ln-s-text'),
            controller: _text,
            maxLines: 8,
            maxLength: 20000,
            decoration: InputDecoration(labelText: s.t('ln_admin_termsText'), helperText: s.t('ln_admin_termsHelp'), helperMaxLines: 3, border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (ch == null) Text(s.t('hb_err_invalid_values'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(
            key: const Key('ln-s-save'),
            onPressed: _busy || ch == null || ch.isEmpty
                ? null
                : () async {
                    setState(() => _busy = true);
                    await widget.onSave(ch);
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(s.t('ln_admin_settingsSave')),
          ),
        ]),
      ),
    );
  }
}
