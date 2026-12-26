// Lot N7b (26/12/2026) : argent des organisations côté comptable et administration, mêmes fonctions
// serveur que le site (orgFinanceBoard). Comptes de versement à vérifier (4 derniers chiffres, justificatif
// par lien court ; orgPayoutAccountReview), demandes de versement (orgPayoutReview, orgPayoutManual),
// remboursements de participants (orgRefundManual), soutiens à rembourser (corabSupportRefundApprove,
// corabSupportRefundMark), virements à confirmer par une autre personne (orgTransferReview), dépôts reçus
// (orgCreditDeposit) et clôture des programmes terminés (orgProgramClose).
// Envois Mobile Money (pawapaySend) : administration seulement ; interrupteur des sorties, plafonds et
// contre-signature sont vérifiés par le serveur à chaque envoi. Aucun montant n'est calculé ici.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';

typedef StaffAct = Future<Map<String, dynamic>?> Function(String fn, Map<String, dynamic> data, {String? done});

class StaffOrgMoneyTab extends StatefulWidget {
  const StaffOrgMoneyTab({super.key, required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<StaffOrgMoneyTab> createState() => _StaffOrgMoneyTabState();
}

class _StaffOrgMoneyTabState extends State<StaffOrgMoneyTab> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgFinanceBoard', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Action puis relecture du tableau d'argent (le tableau de l'équipe est relu par [widget.act]).
  Future<bool> _act(String fn, Map<String, dynamic> data, {String? done}) async {
    final r = await widget.act(fn, data, done: done);
    await _load();
    return r != null;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final names = {for (final p in jsonList(widget.board['partners'])) '${p['id']}': '${p['name'] ?? ''}'};
    final admin = jsonMap(widget.board['can'])['settings'] == true;
    final accounts = jsonList(d['accounts']).where((a) => a['status'] == 'review').toList();
    final payouts = jsonList(d['payouts']);
    final refunds = jsonList(d['refunds']);
    final supports = jsonList(d['supports']);
    final proofs = jsonList(d['proofs']);
    final programs = jsonList(d['programs']);
    final titles = {for (final p in programs) '${p['id']}': '${p['title'] ?? ''}'};
    final ended = programs.where((p) => DateTime.tryParse('${p['last_end'] ?? ''}')?.isBefore(DateTime.now()) ?? false).toList();
    String name(Object? id) => names['$id'] ?? '$id';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.t('sm_securityNote'), style: Theme.of(context).textTheme.bodySmall),
              _Section(title: s.t('sm_accounts'), count: accounts.length, children: [
                for (final a in accounts) _AccountRow(key: ValueKey('a${a['id']}'), a: a, name: name(a['partner_id']), act: _act),
              ]),
              _Section(title: s.t('sm_payouts'), count: payouts.length, children: [
                for (final p in payouts) _PayoutRow(key: ValueKey('p${p['id']}'), p: p, name: name(p['partner_id']), admin: admin, act: _act),
              ]),
              _Section(title: s.t('sm_refunds'), count: refunds.length, children: [
                for (final r in refunds) _RefundRow(key: ValueKey('r${r['id']}'), r: r, admin: admin, act: _act),
              ]),
              _Section(title: s.t('sm_supports'), count: supports.length, children: [
                for (final x in supports) _SupportRow(key: ValueKey('s${x['id']}'), x: x, name: name(x['partner_id']), admin: admin, act: _act),
              ]),
              _Section(title: s.t('sm_proofs'), count: proofs.length, children: [
                for (final p in proofs) _ProofRow(key: ValueKey('t${p['id']}'), p: p, title: titles['${p['program_id']}'] ?? '${p['program_id']}', act: _act),
              ]),
              Padding(padding: const EdgeInsets.only(top: 16), child: Text(s.t('sm_deposit'), style: Theme.of(context).textTheme.titleMedium)),
              Text(s.t('sm_depositHint'), style: Theme.of(context).textTheme.bodySmall),
              if (programs.isEmpty) Text(s.t('sm_nothing')) else _DepositForm(programs: programs, names: names, act: _act),
              _Section(title: s.t('sm_closeTitle'), count: ended.length, children: [
                for (final p in ended) _CloseRow(key: ValueKey('c${p['id']}'), p: p, name: name(p['partner_id']), act: _act),
              ]),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.count, required this.children});
  final String title;
  final int count;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(children: [
            Flexible(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            const SizedBox(width: 8),
            Chip(label: Text('$count')),
          ]),
        ),
        if (count == 0) Text(S.of(context).t('sm_nothing')) else ...children,
      ]);
}

Future<void> _openDoc(BuildContext context, Object? ref) async {
  try {
    final r = jsonMap(await AppScope.of(context).api.fn('orgDocView', {'ref': '$ref'}));
    if (context.mounted) await openDoc(context, '${r['url'] ?? ''}');
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
  }
}

/// Ligne avec une zone de texte (note ou référence) et des boutons d'action.
abstract class _RowState<T extends StatefulWidget> extends State<T> {
  final text = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> run(Future<bool> Function() f) async {
    setState(() => busy = true);
    final ok = await f();
    if (ok) text.clear();
    if (mounted) setState(() => busy = false);
  }

  Widget field(String key, String label, {String? hint}) => TextField(
        key: Key(key),
        controller: text,
        maxLength: 300,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 2),
      );
}

class _AccountRow extends StatefulWidget {
  const _AccountRow({super.key, required this.a, required this.name, required this.act});
  final Map<String, dynamic> a;
  final String name;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_AccountRow> createState() => _AccountRowState();
}

class _AccountRowState extends _RowState<_AccountRow> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final a = widget.a, id = a['id'];
    final note = text.text.trim();
    return Card(
      key: Key('sm-acc-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.name} · ${s.t('om_kind_${a['kind']}')} · ${a['provider'] ?? ''} · •••• ${a['last4'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
          Text('${a['holder_name'] ?? ''} · ${dateTime(context, DateTime.tryParse('${a['added_at'] ?? ''}'))}', style: Theme.of(context).textTheme.bodySmall),
          if (a['proof_path'] != null)
            Align(alignment: Alignment.centerLeft, child: OutlinedButton(key: Key('sm-acc-proof-$id'), onPressed: () => _openDoc(context, a['proof_path']), child: Text(s.t('sm_proof')))),
          field('sm-acc-note-$id', s.t('so_note')),
          Text(s.t('sm_otherPerson'), style: Theme.of(context).textTheme.bodySmall),
          Wrap(spacing: 8, children: [
            FilledButton(
              key: Key('sm-acc-ok-$id'),
              onPressed: busy ? null : () => run(() => widget.act('orgPayoutAccountReview', {'account_id': id, 'approve': true, if (note.isNotEmpty) 'note': note})),
              child: Text(s.t('so_accept')),
            ),
            OutlinedButton(
              key: Key('sm-acc-no-$id'),
              onPressed: busy || note.length < 3 ? null : () => run(() => widget.act('orgPayoutAccountReview', {'account_id': id, 'approve': false, 'note': note})),
              child: Text(s.t('so_refuse')),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _PayoutRow extends StatefulWidget {
  const _PayoutRow({super.key, required this.p, required this.name, required this.admin, required this.act});
  final Map<String, dynamic> p;
  final String name;
  final bool admin;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_PayoutRow> createState() => _PayoutRowState();
}

class _PayoutRowState extends _RowState<_PayoutRow> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p, id = p['id'];
    final v = text.text.trim();
    final status = '${p['status'] ?? ''}';
    return Card(
      key: Key('sm-po-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${widget.name} · ${s.t('om_pk_${p['kind']}')}', style: Theme.of(context).textTheme.titleSmall)),
            Chip(label: Text(s.t('om_ps_$status'))),
          ]),
          Text(
            '${s.t('sm_payoutLine', {
                  'gross': fcfa(context, asIntOrNull(p['gross_xof'])),
                  'fee': fcfa(context, asIntOrNull(p['payout_fee_xof']) ?? 0),
                  'net': fcfa(context, asIntOrNull(p['net_xof']) ?? 0),
                })} · ${dateTime(context, DateTime.tryParse('${p['requested_at'] ?? ''}'))}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (p['proof_path'] != null)
            Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: () => _openDoc(context, p['proof_path']), child: Text(s.t('sm_proof')))),
          if (status == 'requested') ...[
            field('sm-po-note-$id', s.t('so_note')),
            Wrap(spacing: 8, children: [
              FilledButton(
                key: Key('sm-po-ok-$id'),
                onPressed: busy ? null : () => run(() => widget.act('orgPayoutReview', {'payout_id': id, 'approve': true, if (v.isNotEmpty) 'note': v})),
                child: Text(s.t('so_accept')),
              ),
              OutlinedButton(
                key: Key('sm-po-no-$id'),
                onPressed: busy || v.length < 3 ? null : () => run(() => widget.act('orgPayoutReview', {'payout_id': id, 'approve': false, 'note': v})),
                child: Text(s.t('so_refuse')),
              ),
            ]),
          ] else ...[
            if (widget.admin && ['approved', 'failed'].contains(status))
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: Key('sm-po-send-$id'),
                  onPressed: busy ? null : () => run(() => widget.act('pawapaySend', {'source': 'org_payout', 'ref': id}, done: s.t('sm_sent'))),
                  child: Text(s.t('sm_sendMomo')),
                ),
              ),
            field('sm-po-ref-$id', s.t('sm_reference'), hint: s.t('sm_manualHint')),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: Key('sm-po-manual-$id'),
                onPressed: busy || v.length < 2 ? null : () => run(() => widget.act('orgPayoutManual', {'payout_id': id, 'reference': v})),
                child: Text(s.t('sm_markSent')),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _RefundRow extends StatefulWidget {
  const _RefundRow({super.key, required this.r, required this.admin, required this.act});
  final Map<String, dynamic> r;
  final bool admin;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_RefundRow> createState() => _RefundRowState();
}

class _RefundRowState extends _RowState<_RefundRow> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = widget.r, id = r['id'];
    final v = text.text.trim();
    final status = '${r['status'] ?? ''}';
    return Card(
      key: Key('sm-rf-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(fcfa(context, asIntOrNull(r['amount_xof'])), style: Theme.of(context).textTheme.titleSmall)),
            Chip(label: Text(s.t('sm_rs_$status'))),
          ]),
          Text([if (r['reason'] != null) s.has('sm_reason_${r['reason']}') ? s.t('sm_reason_${r['reason']}') : '${r['reason']}', dateTime(context, DateTime.tryParse('${r['created_at'] ?? ''}'))].join(' · '),
              style: Theme.of(context).textTheme.bodySmall),
          if (widget.admin && ['due', 'failed'].contains(status))
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: Key('sm-rf-send-$id'),
                onPressed: busy ? null : () => run(() => widget.act('pawapaySend', {'source': 'org_refund', 'ref': id}, done: s.t('sm_sent'))),
                child: Text(s.t('sm_sendMomo')),
              ),
            ),
          field('sm-rf-ref-$id', s.t('sm_reference'), hint: s.t('sm_manualHint')),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: Key('sm-rf-manual-$id'),
              onPressed: busy || v.length < 2 ? null : () => run(() => widget.act('orgRefundManual', {'refund_id': id, 'reference': v})),
              child: Text(s.t('sm_markSent')),
            ),
          ),
        ]),
      ),
    );
  }
}

class _SupportRow extends StatefulWidget {
  const _SupportRow({super.key, required this.x, required this.name, required this.admin, required this.act});
  final Map<String, dynamic> x;
  final String name;
  final bool admin;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_SupportRow> createState() => _SupportRowState();
}

class _SupportRowState extends _RowState<_SupportRow> {
  String _channel = 'pawapay';
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final x = widget.x, id = x['id'];
    final v = text.text.trim();
    return Card(
      key: Key('sm-sp-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.name} · ${fcfa(context, asIntOrNull(x['amount_xof']))}', style: Theme.of(context).textTheme.titleSmall),
          if (widget.admin)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: Key('sm-sp-send-$id'),
                onPressed: busy ? null : () => run(() => widget.act('pawapaySend', {'source': 'corab_support_refund', 'ref': id}, done: s.t('sm_sent'))),
                child: Text(s.t('sm_sendMomo')),
              ),
            ),
          Text(s.t('sm_orManual'), style: Theme.of(context).textTheme.bodySmall),
          if (x['refund_approved_by'] == null)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: Key('sm-sp-approve-$id'),
                onPressed: busy ? null : () => run(() => widget.act('corabSupportRefundApprove', {'support_id': id})),
                child: Text(s.t('sm_approveRefund')),
              ),
            )
          else ...[
            field('sm-sp-ref-$id', s.t('sm_reference')),
            DropdownButtonFormField<String>(
              key: Key('sm-sp-channel-$id'),
              isExpanded: true,
              initialValue: _channel,
              decoration: InputDecoration(labelText: s.t('sm_channel')),
              items: [for (final c in ['pawapay', 'bank', 'cash']) DropdownMenuItem(value: c, child: Text(s.t('sm_ch_$c')))],
              onChanged: (c) => setState(() => _channel = c ?? 'pawapay'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: Key('sm-sp-mark-$id'),
                onPressed: busy || v.length < 2 ? null : () => run(() => widget.act('corabSupportRefundMark', {'support_id': id, 'reference': v, 'channel': _channel})),
                child: Text(s.t('sm_markSent')),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _ProofRow extends StatefulWidget {
  const _ProofRow({super.key, required this.p, required this.title, required this.act});
  final Map<String, dynamic> p;
  final String title;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_ProofRow> createState() => _ProofRowState();
}

class _ProofRowState extends _RowState<_ProofRow> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p, id = p['id'];
    final v = text.text.trim();
    return Card(
      key: Key('sm-pr-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${widget.title} · ${fcfa(context, asIntOrNull(p['amount_xof']))}', style: Theme.of(context).textTheme.titleSmall)),
            TextButton(key: Key('sm-pr-open-$id'), onPressed: () => _openDoc(context, p['file_path']), child: Text(s.t('sm_openProof'))),
          ]),
          Text('${s.t('sm_transferRef', {'ref': '${p['external_ref'] ?? ''}'})} · ${dateTime(context, DateTime.tryParse('${p['submitted_at'] ?? ''}'))}',
              style: Theme.of(context).textTheme.bodySmall),
          if (p['mine'] == true)
            Text(s.t('sm_notSelf'), key: Key('sm-pr-mine-$id'), style: Theme.of(context).textTheme.bodySmall)
          else ...[
            field('sm-pr-note-$id', s.t('so_note')),
            Wrap(spacing: 8, children: [
              FilledButton(
                key: Key('sm-pr-ok-$id'),
                onPressed: busy ? null : () => run(() => widget.act('orgTransferReview', {'id': id, 'approve': true, if (v.isNotEmpty) 'note': v})),
                child: Text(s.t('so_accept')),
              ),
              OutlinedButton(
                key: Key('sm-pr-no-$id'),
                onPressed: busy || v.isEmpty ? null : () => run(() => widget.act('orgTransferReview', {'id': id, 'approve': false, 'note': v})),
                child: Text(s.t('so_refuse')),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _DepositForm extends StatefulWidget {
  const _DepositForm({required this.programs, required this.names, required this.act});
  final List<Map<String, dynamic>> programs;
  final Map<String, String> names;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_DepositForm> createState() => _DepositFormState();
}

class _DepositFormState extends State<_DepositForm> {
  late String? _program = widget.programs.firstOrNull?['id'] as String?;
  String _channel = 'bank';
  final _amount = TextEditingController(), _ref = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final n = int.tryParse(_amount.text) ?? 0;
    final ready = _program != null && n > 0 && _ref.text.trim().isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(
            key: const Key('sm-dep-program'),
            isExpanded: true,
            initialValue: _program,
            decoration: InputDecoration(labelText: s.t('sm_program')),
            items: [
              for (final p in widget.programs)
                DropdownMenuItem(
                  value: '${p['id']}',
                  child: Text(
                    [
                      '${p['title'] ?? ''}',
                      widget.names['${p['partner_id']}'] ?? '',
                      if ((asIntOrNull(p['due_xof']) ?? 0) > 0) s.t('sm_dueShort', {'amount': fcfa(context, asIntOrNull(p['due_xof']))}),
                    ].join(' · '),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _program = v),
          ),
          TextField(
            key: const Key('sm-dep-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final d = v.replaceAll(RegExp(r'\D'), '');
              if (d != v) _amount.value = TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
              setState(() {});
            },
            decoration: InputDecoration(labelText: s.t('sm_amount')),
          ),
          DropdownButtonFormField<String>(
            key: const Key('sm-dep-channel'),
            isExpanded: true,
            initialValue: _channel,
            decoration: InputDecoration(labelText: s.t('sm_channel')),
            items: [for (final c in ['bank', 'cash']) DropdownMenuItem(value: c, child: Text(s.t('sm_ch_$c')))],
            onChanged: (c) => setState(() => _channel = c ?? 'bank'),
          ),
          TextField(key: const Key('sm-dep-ref'), controller: _ref, maxLength: 120, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('sm_depositRef'))),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('sm-dep-send'),
              onPressed: !ready || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final ok = await widget.act('orgCreditDeposit', {'program_id': _program, 'amount_xof': n, 'channel': _channel, 'ref': _ref.text.trim()});
                      if (!mounted) return;
                      if (ok) {
                        _amount.clear();
                        _ref.clear();
                      }
                      setState(() => _busy = false);
                    },
              child: Text(s.t('sm_recordDeposit')),
            ),
          ),
        ]),
      ),
    );
  }
}

class _CloseRow extends StatefulWidget {
  const _CloseRow({super.key, required this.p, required this.name, required this.act});
  final Map<String, dynamic> p;
  final String name;
  final Future<bool> Function(String fn, Map<String, dynamic> data, {String? done}) act;
  @override
  State<_CloseRow> createState() => _CloseRowState();
}

class _CloseRowState extends _RowState<_CloseRow> {
  String _leftover = 'refund';
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p, id = p['id'];
    final balance = asIntOrNull(p['balance_xof']) ?? 0;
    final needRef = _leftover == 'refund' && balance > 0;
    final v = text.text.trim();
    return Card(
      key: Key('sm-cl-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${p['title'] ?? ''} · ${widget.name}', style: Theme.of(context).textTheme.titleSmall),
          Text([
            s.t('sm_balance', {'amount': fcfa(context, balance)}),
            if (p['last_end'] != null) s.t('sm_endedOn', {'date': dateTime(context, DateTime.tryParse('${p['last_end']}'), time: false)}),
          ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
          DropdownButtonFormField<String>(
            key: Key('sm-cl-leftover-$id'),
            isExpanded: true,
            initialValue: _leftover,
            decoration: InputDecoration(labelText: s.t('sm_leftover')),
            items: [for (final l in ['refund', 'keep']) DropdownMenuItem(value: l, child: Text(s.t('sm_left_$l')))],
            onChanged: (l) => setState(() => _leftover = l ?? 'refund'),
          ),
          if (needRef) field('sm-cl-ref-$id', s.t('sm_reference')),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: Key('sm-cl-close-$id'),
              onPressed: busy || (needRef && v.isEmpty) ? null : () => run(() => widget.act('orgProgramClose', {'id': id, 'leftover': _leftover, if (needRef && v.isNotEmpty) 'ref': v})),
              child: Text(s.t('sm_close')),
            ),
          ),
        ]),
      ),
    );
  }
}
