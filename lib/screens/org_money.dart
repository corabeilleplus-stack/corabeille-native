// Lot N5 (25/12/2026) : l'argent de l'organisation dans l'application, mêmes fonctions serveur que le site.
// - comptes de versement : justificatif (orgDocUpload + envoi signé), code à 6 chiffres
//   (orgPayoutAccountAdd puis orgPayoutAccountConfirm), vérification d'un comptable et délai de sécurité,
//   retrait (orgPayoutAccountDisable) ; seuls les 4 derniers chiffres sont montrés ;
// - abonnement d'ambassadeur (orgSubscriptionStart), pack prépayé d'outils (orgPackStart), soutien des
//   événements de CORABEILLE (orgSupportBoard, orgSupportStart) : chaque paiement passe par le paiement
//   Mobile Money commun, montant et référence venant du serveur ;
// - argent d'un événement (onglet de l'éditeur) : séquestre et calcul du versement (orgEscrow), demande
//   de versement (orgPayoutRequest).
// Aucun montant, frais ou délai n'est calculé ni inventé ici : tout est lu sur le serveur.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';

const _kDocTypes = {'application/pdf', 'image/jpeg', 'image/png', 'image/webp'};
const _kExt = {'application/pdf': 'pdf', 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp'};

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Pièce privée de l'organisation : demande le fichier, l'envoie, renvoie sa référence (ou null).
Future<String?> _uploadDoc(BuildContext context) async {
  final api = AppScope.of(context).api;
  final m = await pickMedia(context, allowed: _kDocTypes);
  if (m == null || !context.mounted) return null;
  try {
    final slot = jsonMap(await api.fn('orgDocUpload', {'ext': _kExt[m.type] ?? 'pdf', 'size': m.bytes.length}));
    await uploadToSlot(api, slot, m);
    return '${slot['ref']}';
  } catch (e) {
    if (context.mounted) _snack(context, errorText(context, e));
    return null;
  }
}

/// Ouvre un paiement préparé par le serveur ({amount_xof, context}) et le fait régler en Mobile Money.
/// La plateforme confirme elle-même le paiement (statut relu par la feuille) ; on relit ensuite l'écran.
Future<bool> _pay(BuildContext context, String fn, Map<String, dynamic> data, String label) async {
  final s = S.of(context);
  final api = AppScope.of(context).api;
  try {
    final r = jsonMap(await api.fn(fn, data));
    final amount = asIntOrNull(r['amount_xof']) ?? 0;
    final ctx = '${r['context'] ?? ''}';
    if (!context.mounted) return false;
    if (amount <= 0 || ctx.isEmpty) {
      _snack(context, s.t('om_nothingDue'));
      return false;
    }
    final ok = await payWithMobileMoney(context, amount: amount, partnerId: ctx, description: label, confirm: (_) async {});
    if (ok == true && context.mounted) _snack(context, s.t('om_paid'));
    return ok == true;
  } catch (e) {
    if (context.mounted) _snack(context, errorText(context, e));
    return false;
  }
}

bool _usable(Map<String, dynamic> a) {
  final from = DateTime.tryParse('${a['usable_from'] ?? ''}');
  return a['status'] == 'active' && from != null && !from.isAfter(DateTime.now());
}

// ── Écran « Argent » de l'organisation ──────────────────────────────────────────────────────────────
class OrgMoneyScreen extends StatefulWidget {
  const OrgMoneyScreen({super.key, required this.partnerId});
  final String partnerId;
  @override
  State<OrgMoneyScreen> createState() => _OrgMoneyScreenState();
}

class _OrgMoneyScreenState extends State<OrgMoneyScreen> {
  Map<String, dynamic>? _partner;
  List<Map<String, dynamic>> _plans = [];
  Object? _error;
  bool _started = false;
  int _version = 0;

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
      final d = jsonMap(await AppScope.of(context).api.fn('orgSpace', {}));
      final p = jsonList(d['partners']).where((x) => '${x['id']}' == widget.partnerId).firstOrNull;
      if (!mounted) return;
      setState(() {
        _partner = p;
        _plans = jsonList(d['plans']);
        _error = p == null ? Exception(S.of(context).t('om_notFound')) : null;
        _version++;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = _partner;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('om_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : p == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                key: ValueKey(_version),
                padding: const EdgeInsets.all(12),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SectionTitle(s.t('om_accounts')),
                        _Accounts(partner: p, reload: _load),
                        SectionTitle(s.t('om_subTitle')),
                        _Subscription(partner: p, plans: _plans, reload: _load),
                        SectionTitle(s.t('om_packTitle')),
                        _Pack(partner: p, reload: _load),
                        SectionTitle(s.t('om_supportTitle')),
                        Text(s.t('om_supportIntro'), style: Theme.of(context).textTheme.bodySmall),
                        _Support(partner: p),
                        const SizedBox(height: 24),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ── Comptes de versement ────────────────────────────────────────────────────────────────────────────
class _Accounts extends StatefulWidget {
  const _Accounts({required this.partner, required this.reload});
  final Map<String, dynamic> partner;
  final Future<void> Function() reload;
  @override
  State<_Accounts> createState() => _AccountsState();
}

class _AccountsState extends State<_Accounts> {
  String _kind = 'momo';
  final _provider = TextEditingController(text: 'MTN');
  final _holder = TextEditingController();
  final _number = TextEditingController();
  final Map<String, TextEditingController> _codes = {};
  String? _proof;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_provider, _holder, _number, ..._codes.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgPayoutAccountAdd', {
        'partner_id': widget.partner['id'],
        'kind': _kind,
        'provider': _provider.text.trim(),
        'holder_name': _holder.text.trim(),
        'number': _number.text.trim(),
        'proof_path': _proof,
      }));
      if (!mounted) return;
      _snack(context, r['code_sent'] == true ? s.t('om_codeSent') : s.t('om_codeNotSent'));
      _holder.clear();
      _number.clear();
      _proof = null;
      await widget.reload();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(String fn, Map<String, dynamic> data, String done) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return;
      _snack(context, done);
      await widget.reload();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final owner = widget.partner['my_role'] == 'owner';
    final accounts = jsonList(widget.partner['accounts']);
    final ready = _proof != null && _holder.text.trim().length >= 2 && _number.text.trim().length >= 8 && _provider.text.trim().length >= 2;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.t('om_accountsIntro'), style: Theme.of(context).textTheme.bodySmall),
      if (accounts.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('om_noAccount'))),
      for (final a in accounts)
        Card(
          key: Key('om-acc-${a['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s.t('om_kind_${a['kind']}')} · ${a['provider'] ?? ''} · •••• ${a['last4'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
              Text('${a['holder_name'] ?? ''}', style: Theme.of(context).textTheme.bodySmall),
              Text(_usable(a) ? s.t('om_acc_usable') : s.t('om_acc_${a['status']}'), key: Key('om-acc-status-${a['id']}')),
              if (a['status'] == 'active' && !_usable(a) && a['usable_from'] != null)
                Text(s.t('om_usableFrom', {'date': dateTime(context, DateTime.tryParse('${a['usable_from']}'))}), style: Theme.of(context).textTheme.bodySmall),
              if (a['review_note'] != null) Text('${a['review_note']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              if (owner && a['status'] == 'code_sent')
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  SizedBox(
                    width: 140,
                    child: TextField(
                      key: Key('om-code-${a['id']}'),
                      controller: _codes.putIfAbsent('${a['id']}', TextEditingController.new),
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: s.t('om_code'), counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: Key('om-confirm-${a['id']}'),
                    onPressed: _busy || !RegExp(r'^\d{6}$').hasMatch(_codes['${a['id']}']?.text ?? '')
                        ? null
                        : () => _act('orgPayoutAccountConfirm', {'account_id': a['id'], 'code': _codes['${a['id']}']!.text}, s.t('om_confirmed')),
                    child: Text(s.t('om_confirm')),
                  ),
                ]),
              if (owner && a['status'] != 'rejected')
                TextButton(
                  key: Key('om-disable-${a['id']}'),
                  onPressed: _busy
                      ? null
                      : () async {
                          final yes = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              content: Text(s.t('om_disableConfirm')),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('om_back'))),
                                FilledButton(key: const Key('om-disable-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('om_disable'))),
                              ],
                            ),
                          );
                          if (yes == true && context.mounted) await _act('orgPayoutAccountDisable', {'account_id': a['id']}, s.t('om_disabled'));
                        },
                  child: Text(s.t('om_disable')),
                ),
            ]),
          ),
        ),
      if (owner)
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.t('om_addAccount'), style: Theme.of(context).textTheme.titleSmall),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: DropdownButtonFormField<String>(
                  key: const Key('om-a-kind'),
                  isExpanded: true,
                  initialValue: _kind,
                  decoration: InputDecoration(labelText: s.t('om_kind')),
                  items: [for (final k in ['momo', 'bank']) DropdownMenuItem(value: k, child: Text(s.t('om_kind_$k')))],
                  onChanged: (v) => setState(() => _kind = v ?? 'momo'),
                ),
              ),
              TextField(key: const Key('om-a-provider'), controller: _provider, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: _kind == 'momo' ? s.t('om_operator') : s.t('om_bank'))),
              TextField(key: const Key('om-a-holder'), controller: _holder, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('om_holder'))),
              TextField(
                key: const Key('om-a-number'),
                controller: _number,
                keyboardType: _kind == 'momo' ? TextInputType.phone : TextInputType.text,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: _kind == 'momo' ? s.t('om_number') : s.t('om_iban')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('om-a-proof'),
                icon: const Icon(Icons.attach_file),
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        final ref = await _uploadDoc(context);
                        if (mounted) setState(() => (_proof = ref ?? _proof, _busy = false));
                      },
                label: Text(_proof == null ? s.t('om_proof') : s.t('om_proofReady')),
              ),
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('om_steps'), style: Theme.of(context).textTheme.bodySmall)),
              const SizedBox(height: 8),
              FilledButton(key: const Key('om-a-send'), onPressed: ready && !_busy ? _add : null, child: Text(s.t('om_sendCode'))),
            ]),
          ),
        ),
    ]);
  }
}

// ── Abonnement, pack, soutien ───────────────────────────────────────────────────────────────────────
class _Subscription extends StatelessWidget {
  const _Subscription({required this.partner, required this.plans, required this.reload});
  final Map<String, dynamic> partner;
  final List<Map<String, dynamic>> plans;
  final Future<void> Function() reload;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (partner['org_tier'] != 'ambassador') return Text(s.t('om_subAmbassadorOnly'));
    final sub = partner['subscription'] == null ? null : jsonMap(partner['subscription']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
        sub != null ? s.t('om_subActive', {'date': dateTime(context, DateTime.tryParse('${sub['ends_at']}'), time: false)}) : s.t('om_subNone'),
        key: const Key('om-sub-state'),
      ),
      if (plans.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('om_noPlans'))),
      for (final p in plans)
        Card(
          key: Key('om-plan-${p['id']}'),
          child: ListTile(
            title: Text('${p['label'] ?? ''}'),
            subtitle: Text('${fcfa(context, asIntOrNull(p['price_xof']))} ${s.t('om_period_${p['period']}')}'),
            trailing: FilledButton(
              key: Key('om-plan-buy-${p['id']}'),
              onPressed: () async {
                if (await _pay(context, 'orgSubscriptionStart', {'partner_id': partner['id'], 'plan_id': p['id']}, '${p['label'] ?? ''}')) await reload();
              },
              child: Text(sub != null ? s.t('om_renew') : s.t('om_subscribe')),
            ),
          ),
        ),
    ]);
  }
}

class _Pack extends StatefulWidget {
  const _Pack({required this.partner, required this.reload});
  final Map<String, dynamic> partner;
  final Future<void> Function() reload;
  @override
  State<_Pack> createState() => _PackState();
}

class _PackState extends State<_Pack> {
  final _amount = TextEditingController();
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final n = int.tryParse(_amount.text) ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.t('om_packBalance', {'amount': fcfa(context, asIntOrNull(widget.partner['pack_balance_xof']) ?? 0)}), key: const Key('om-pack-balance')),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: TextField(
            key: const Key('om-pack-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final d = v.replaceAll(RegExp(r'\D'), '');
              if (d != v) _amount.value = TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
              setState(() {});
            },
            decoration: InputDecoration(labelText: s.t('om_packAmount')),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const Key('om-pack-buy'),
          onPressed: n <= 0
              ? null
              : () async {
                  if (await _pay(context, 'orgPackStart', {'partner_id': widget.partner['id'], 'amount_xof': n}, s.t('om_packTitle'))) {
                    _amount.clear();
                    await widget.reload();
                  }
                },
          child: Text(s.t('om_packBuy')),
        ),
      ]),
      Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('om_packHint'), style: Theme.of(context).textTheme.bodySmall)),
    ]);
  }
}

class _Support extends StatefulWidget {
  const _Support({required this.partner});
  final Map<String, dynamic> partner;
  @override
  State<_Support> createState() => _SupportState();
}

class _SupportState extends State<_Support> {
  List<Map<String, dynamic>>? _budgets;
  Object? _error;
  Map<String, dynamic>? _budget;
  String _kind = 'amount';
  final _value = TextEditingController();
  bool _public = true;

  @override
  void initState() {
    super.initState();
    if (widget.partner['org_status'] == 'approved') unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgSupportBoard', {}));
      if (mounted) setState(() => (_budgets = jsonList(r['budgets']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (widget.partner['org_status'] != 'approved') return Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('om_supportApprovedOnly')));
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    final list = _budgets;
    if (list == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
    if (list.isEmpty) return Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('om_supportNone')));
    final b = _budget;
    final v = num.tryParse(_value.text) ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final x in list)
        Card(
          key: Key('om-budget-${x['id']}'),
          child: ListTile(
            title: Text('${x['title'] ?? ''}'),
            subtitle: Text([
              s.t('om_raised', {'raised': fcfa(context, asIntOrNull(x['raised_xof']) ?? 0), 'total': fcfa(context, asIntOrNull(x['total_xof']) ?? 0)}),
              for (final t in jsonList(x['tiers'])) '${t['label'] ?? t['code']} ≥ ${fcfa(context, asIntOrNull(t['min_xof']))}',
            ].join(' · ')),
            trailing: OutlinedButton(key: Key('om-budget-pick-${x['id']}'), onPressed: () => setState(() => _budget = x), child: Text(s.t('om_support'))),
          ),
        ),
      if (b != null)
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${b['title'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
              DropdownButtonFormField<String>(
                key: const Key('om-s-kind'),
                isExpanded: true,
                initialValue: _kind,
                decoration: InputDecoration(labelText: s.t('om_supportKind')),
                items: [for (final k in ['amount', 'pct', 'subsidy']) DropdownMenuItem(value: k, child: Text(s.t('om_skind_$k')))],
                onChanged: (k) => setState(() => _kind = k ?? 'amount'),
              ),
              TextField(
                key: const Key('om-s-value'),
                controller: _value,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: _kind == 'pct' ? s.t('om_pct') : s.t('om_amount')),
              ),
              SwitchListTile(
                key: const Key('om-s-public'),
                contentPadding: EdgeInsets.zero,
                value: _public,
                onChanged: (x) => setState(() => _public = x),
                title: Text(s.t('om_publicName')),
              ),
              FilledButton(
                key: const Key('om-s-pay'),
                onPressed: v <= 0 || (_kind != 'pct' && v != v.roundToDouble())
                    ? null
                    : () async {
                        final ok = await _pay(context, 'orgSupportStart', {
                          'budget_id': b['id'],
                          'partner_id': widget.partner['id'],
                          'kind': _kind,
                          'public_name': _public,
                          if (_kind == 'pct') 'pct': v else 'amount_xof': v.round(),
                        }, '${b['title'] ?? ''}');
                        if (ok) {
                          setState(() => _budget = null);
                          _value.clear();
                          await _load();
                        }
                      },
                child: Text(s.t('om_supportPay')),
              ),
            ]),
          ),
        ),
    ]);
  }
}

// ── Argent d'un événement (onglet de l'éditeur) ─────────────────────────────────────────────────────
class OrgProgramMoneyTab extends StatefulWidget {
  const OrgProgramMoneyTab({super.key, required this.program, required this.partner});
  final Map<String, dynamic> program;
  final Map<String, dynamic> partner;
  @override
  State<OrgProgramMoneyTab> createState() => _OrgProgramMoneyTabState();
}

class _OrgProgramMoneyTabState extends State<OrgProgramMoneyTab> {
  Map<String, dynamic>? _d;
  Object? _error;
  String _kind = 'final';
  String? _account;
  final _amount = TextEditingController();
  String? _proof;
  bool _busy = false;

  List<Map<String, dynamic>> get _accounts => jsonList(widget.partner['accounts']).where(_usable).toList();

  @override
  void initState() {
    super.initState();
    _account = _accounts.firstOrNull?['id'] as String?;
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgEscrow', {'program_id': widget.program['id']}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _ask() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final n = int.tryParse(_amount.text) ?? 0;
      await AppScope.of(context).api.fn('orgPayoutRequest', {
        'program_id': widget.program['id'],
        'kind': _kind,
        'account_id': _account,
        if (_kind == 'advance' && n > 0) 'amount_xof': n,
        if (_proof != null) 'proof_path': _proof,
      });
      if (!mounted) return;
      _snack(context, s.t('om_requested'));
      _amount.clear();
      _proof = null;
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String k, Object? v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(S.of(context).t('om_e_$k'))),
          Text(fcfa(context, asIntOrNull(v) ?? 0), key: Key('om-e-$k'), style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final st = jsonMap(d['state']);
    final c = jsonMap(d['compute']);
    final payouts = jsonList(d['payouts']);
    final kinds = ['final', 'session', if (widget.partner['org_tier'] == 'ambassador') 'advance'];
    final accounts = _accounts;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    _row('collected', st['collected_xof']),
                    _row('refundDue', st['refund_due_xof']),
                    _row('refunded', st['refunded_xof']),
                    Row(children: [Expanded(child: Text(s.t('om_e_paidCount'))), Text('${st['paid_count'] ?? 0}')]),
                  ]),
                ),
              ),
              if (c['unavailable'] != null)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text('${c['unavailable']}', key: const Key('om-e-unavailable')))
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(children: [
                      _row('kept', c['collected_kept_xof']),
                      _row('depositFees', c['deposit_fees_xof']),
                      _row('refundFees', c['refund_fees_xof']),
                      _row('tools', c['tools_xof']),
                      _row('already', c['already_xof']),
                      _row('distributable', c['distributable_xof']),
                    ]),
                  ),
                ),
              if (accounts.isEmpty)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('om_noUsableAccount'), key: const Key('om-e-noaccount')))
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(s.t('om_ask'), style: Theme.of(context).textTheme.titleSmall),
                      DropdownButtonFormField<String>(
                        key: const Key('om-e-kind'),
                        isExpanded: true,
                        initialValue: _kind,
                        decoration: InputDecoration(labelText: s.t('om_payoutKind')),
                        items: [for (final k in kinds) DropdownMenuItem(value: k, child: Text(s.t('om_pk_$k')))],
                        onChanged: (k) => setState(() => _kind = k ?? 'final'),
                      ),
                      DropdownButtonFormField<String>(
                        key: const Key('om-e-account'),
                        isExpanded: true,
                        initialValue: _account,
                        decoration: InputDecoration(labelText: s.t('om_account')),
                        items: [
                          for (final a in accounts) DropdownMenuItem(value: '${a['id']}', child: Text('${a['provider'] ?? ''} •••• ${a['last4'] ?? ''}')),
                        ],
                        onChanged: (v) => setState(() => _account = v),
                      ),
                      if (_kind == 'advance')
                        TextField(
                          key: const Key('om-e-amount'),
                          controller: _amount,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(labelText: s.t('om_advanceAmount')),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('om-e-proof'),
                        icon: const Icon(Icons.attach_file),
                        onPressed: _busy
                            ? null
                            : () async {
                                final ref = await _uploadDoc(context);
                                if (mounted && ref != null) setState(() => _proof = ref);
                              },
                        label: Text(_proof == null ? s.t('om_payoutProof') : s.t('om_proofReady')),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(key: const Key('om-e-send'), onPressed: _account == null || _busy ? null : _ask, child: Text(s.t('om_sendRequest'))),
                    ]),
                  ),
                ),
              for (final p in payouts)
                Card(
                  key: Key('om-payout-${p['id']}'),
                  child: ListTile(
                    title: Text('${s.t('om_pk_${p['kind']}')} · ${dateTime(context, DateTime.tryParse('${p['requested_at'] ?? ''}'), time: false)}'),
                    subtitle: Text(s.t('om_ps_${p['status']}')),
                    trailing: Text(fcfa(context, asIntOrNull(p['net_xof']) ?? asIntOrNull(p['gross_xof']))),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
