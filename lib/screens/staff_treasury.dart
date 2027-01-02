// Caisses et charges dans l'application (0181/0182, 15/12/2026) — mêmes fonctions et mêmes règles
// que Finances › Caisses et charges du site :
//  • treasuryBoard : caisses (numéros masqués par le serveur), activités, charges, taux ;
//  • treasuryReceiverSave : compte de réception d'une caisse, administrateur, code « treasury » ;
//  • treasuryCostSave : charge en coût brut (mensuel, ou achat ÷ durée), administrateur ou comptable ;
//  • treasuryRatesPropose : taux d'une activité, validés par l'autre signataire (onglet À valider).
// Rien n'est calculé ni inventé ici sauf l'affichage (reste au Bénéfice, objectif de réserve).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'account_screen.dart' show askCode;
import '../theme.dart';

const kMarginFunds = [
  'FUND_CHARGES',
  'FUND_RESERVES',
  'FUND_SALARIES',
  'FUND_REFUNDS',
  'FUND_INVEST',
  'FUND_DEPRECIATION',
];
const kNatures = ['platform', 'external_service', 'salary', 'depreciation', 'rent', 'other'];

/// Part de la marge laissée au Bénéfice (arrondie au millième, comme le site).
double profitShare(Map<String, num> rates) {
  final used = rates.values.fold<double>(0, (a, b) => a + b.toDouble());
  return ((100 - used) * 1000).round() / 1000;
}

String _pct(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

String treasuryErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  final raw = errorText(context, e);
  for (final code in const [
    'code_required',
    'account_invalid',
    'value_invalid',
    'rates_over_100',
    'note_required',
    'status_invalid',
    'forbidden',
    'not_found',
  ]) {
    if (raw.contains(code)) return s.t('trs_err_$code');
  }
  return raw;
}

class TreasuryScreen extends StatefulWidget {
  const TreasuryScreen({super.key, this.balances = const {}});

  /// Soldes du moteur financier (financeBoard), par code de compte.
  final Map<String, int> balances;
  @override
  State<TreasuryScreen> createState() => _TreasuryScreenState();
}

class _TreasuryScreenState extends State<TreasuryScreen> {
  Map<String, dynamic>? _d;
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
      final r = jsonMap(await AppScope.of(context).api.fn('treasuryBoard', {}));
      if (mounted) {
        setState(() {
          _d = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _call(String name, Map<String, dynamic> body, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).api.fn(name, body);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(treasuryErrorText(context, e))));
    }
  }

  Future<void> _receiver(Map<String, dynamic> box) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ReceiverSheet(),
    );
    if (v == null || !mounted) return;
    final ticket = await askCode(context, purpose: 'treasury', intro: s.t('trs_codeHint'));
    if (ticket == null || !mounted) return;
    await _call('treasuryReceiverSave', {
      'box': box['code'],
      'receiver': v,
      'ticket': ticket,
    }, s.t('trs_receiverSaved'));
  }

  Future<void> _cost([Map<String, dynamic>? initial]) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CostSheet(activities: jsonList(_d?['activities']), initial: initial),
    );
    if (v == null || !mounted) return;
    await _call('treasuryCostSave', v, s.t('trs_costSaved'));
  }

  Future<void> _rates(Map<String, dynamic> act, Map<String, num> current) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => RatesSheet(activity: '${act['code']}', current: current, names: _fundNames()),
    );
    if (v == null || !mounted) return;
    await _call('treasuryRatesPropose', v, s.t('trs_ratesProposed'));
  }

  Map<String, String> _fundNames() {
    final en = S.of(context).lang == 'en';
    return {
      for (final f in jsonList(_d?['funds']))
        '${f['code']}': '${(en ? f['name_en'] : null) ?? f['name_fr'] ?? f['code']}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('trs_title'))),
      body: _error != null && _d == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(treasuryErrorText(context, _error!), textAlign: TextAlign.center),
              ),
            )
          : _d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d!;
    final isAdmin = d['is_admin'] == true;
    final canEdit = isAdmin || d['is_accountant'] == true;
    final acts = jsonList(d['activities']);
    final actName = {for (final a in acts) '${a['code']}': '${a['label'] ?? a['code']}'};
    final sum = jsonMap(d['summary']);
    final months = jsonMap(d['settings'])['reserve_target_months'];
    final names = _fundNames();
    final rates = jsonList(d['rates']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('trs_boxes'), style: t.titleMedium),
        Text(s.t('trs_boxesHelp'), style: t.bodySmall),
        for (final b in jsonList(d['boxes']))
          Card(
            key: Key('trs-box-${b['code']}'),
            child: ListTile(
              title: Text('${b['label']}'),
              subtitle: Text(['${b['description'] ?? ''}', _receiverText(s, jsonMap(b['receiver']))].join('\n')),
              isThreeLine: true,
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fcfa(context, widget.balances['${b['fin_account']}'] ?? 0),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (isAdmin)
                    InkWell(
                      key: Key('trs-receiver-${b['code']}'),
                      onTap: () => _receiver(b),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(s.t('trs_change'), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Text(s.t('trs_costs'), style: t.titleMedium)),
            if (canEdit)
              TextButton.icon(
                key: const Key('trs-cost-add'),
                onPressed: _cost,
                icon: const Icon(Icons.add),
                label: Text(s.t('trs_costAdd')),
              ),
          ],
        ),
        Text(s.t('trs_costsHelp'), style: t.bodySmall),
        Card(
          child: Column(
            children: [
              ListTile(
                dense: true,
                title: Text(s.t('trs_monthlyTotal')),
                trailing: Text(fcfa(context, asInt(sum['total'])), key: const Key('trs-total')),
              ),
              ListTile(
                dense: true,
                title: Text(s.t('trs_common')),
                subtitle: Text(s.t('trs_commonHelp')),
                trailing: Text(fcfa(context, asInt(sum['common']))),
              ),
              if (months != null)
                ListTile(
                  dense: true,
                  title: Text(s.t('trs_reserveTarget')),
                  subtitle: Text(s.t('trs_reserveHelp', {'count': '$months'})),
                  trailing: Text(fcfa(context, asInt(sum['total']) * asInt(months)), key: const Key('trs-reserve')),
                ),
              for (final e in jsonMap(sum['byActivity']).entries)
                ListTile(
                  dense: true,
                  title: Text(actName[e.key] ?? e.key),
                  trailing: Text(fcfa(context, asInt(e.value))),
                ),
            ],
          ),
        ),
        if (jsonList(d['costs']).isEmpty) EmptyState(s.t('trs_noCosts'), icon: Icons.receipt_outlined),
        for (final c in jsonList(d['costs']))
          Card(
            key: Key('trs-cost-${c['id']}'),
            child: ListTile(
              enabled: c['active'] != false,
              title: Text('${c['label']}'),
              subtitle: Text(
                [
                  s.t('trs_nature_${c['nature']}'),
                  c['activity'] == null ? s.t('trs_commonShort') : (actName['${c['activity']}'] ?? '${c['activity']}'),
                  if (c['nature'] == 'depreciation')
                    s.t('trs_depOf', {
                      'amount': fcfa(context, asInt(c['purchase_xof'])),
                      'count': '${c['life_months']}',
                    }),
                ].join(' · '),
              ),
              trailing: Text(s.t('trs_perMonth', {'amount': fcfa(context, asInt(c['monthly_cost_xof']))})),
              onTap: canEdit ? () => _cost(c) : null,
            ),
          ),
        const SizedBox(height: 16),
        Text(s.t('trs_rates'), style: t.titleMedium),
        Text(s.t('trs_ratesHelp'), style: t.bodySmall),
        for (final a in acts)
          Builder(
            builder: (context) {
              final cur = <String, num>{
                for (final r in rates.where((r) => r['activity'] == a['code']))
                  '${r['fund']}': num.tryParse('${r['pct']}') ?? 0,
              };
              return Card(
                key: Key('trs-act-${a['code']}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${a['label']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          if (canEdit)
                            TextButton(
                              key: Key('trs-propose-${a['code']}'),
                              onPressed: () => _rates(a, cur),
                              child: Text(s.t('trs_propose')),
                            ),
                        ],
                      ),
                      if (cur.isEmpty)
                        Text(s.t('trs_noRates'), style: t.bodySmall)
                      else ...[
                        for (final f in kMarginFunds.where((f) => (cur[f] ?? 0) > 0))
                          Row(
                            children: [
                              Expanded(child: Text(names[f] ?? f)),
                              Text('${_pct(cur[f]!)} %'),
                            ],
                          ),
                        Row(
                          children: [
                            Expanded(child: Text(names['FUND_PROFIT'] ?? s.t('trs_profit'))),
                            Text('${_pct(profitShare(cur))} %', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  String _receiverText(S s, Map<String, dynamic> r) {
    if (r.isEmpty) return s.t('trs_noReceiver');
    if (r['channel'] == 'momo') return '${s.t('trs_op_${r['operator']}')} ${r['number'] ?? ''}';
    return '${r['bank_name'] ?? ''} ${r['account'] ?? ''}';
  }
}

/// Compte de réception (Mobile Money ou banque) ; rend la charge utile du serveur.
class ReceiverSheet extends StatefulWidget {
  const ReceiverSheet({super.key});
  @override
  State<ReceiverSheet> createState() => _ReceiverSheetState();
}

class _ReceiverSheetState extends State<ReceiverSheet> {
  String _channel = 'momo';
  String _op = 'mtn';
  final _number = TextEditingController();
  final _bank = TextEditingController();
  final _holder = TextEditingController();
  final _account = TextEditingController();

  @override
  void dispose() {
    for (final c in [_number, _bank, _holder, _account]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready => _channel == 'momo'
      ? RegExp(r'^\+?[0-9 .-]{8,20}$').hasMatch(_number.text.trim())
      : _bank.text.trim().length >= 2 &&
            _holder.text.trim().length >= 2 &&
            RegExp(r'^[A-Za-z0-9 ]{10,40}$').hasMatch(_account.text.trim());

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('trs_receiverTitle'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'momo', label: Text(s.t('trs_momo'))),
                ButtonSegment(value: 'bank', label: Text(s.t('trs_bank'))),
              ],
              selected: {_channel},
              onSelectionChanged: (v) => setState(() => _channel = v.first),
            ),
            const SizedBox(height: 8),
            if (_channel == 'momo') ...[
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _op,
                decoration: InputDecoration(labelText: s.t('trs_operator')),
                items: [
                  for (final o in const ['mtn', 'moov', 'celtiis'])
                    DropdownMenuItem(value: o, child: Text(s.t('trs_op_$o'))),
                ],
                onChanged: (v) => setState(() => _op = v ?? 'mtn'),
              ),
              TextField(
                key: const Key('trs-number'),
                controller: _number,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: s.t('trs_number')),
                onChanged: (_) => setState(() {}),
              ),
            ] else ...[
              TextField(
                controller: _bank,
                decoration: InputDecoration(labelText: s.t('trs_bankName')),
                onChanged: (_) => setState(() {}),
              ),
              TextField(
                controller: _holder,
                decoration: InputDecoration(labelText: s.t('trs_holder')),
                onChanged: (_) => setState(() {}),
              ),
              TextField(
                controller: _account,
                decoration: InputDecoration(labelText: s.t('trs_account')),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('trs-receiver-ok'),
              onPressed: _ready
                  ? () => Navigator.pop(
                      context,
                      _channel == 'momo'
                          ? {'channel': 'momo', 'momo_operator': _op, 'momo_number': _number.text.trim()}
                          : {
                              'channel': 'bank',
                              'bank_name': _bank.text.trim(),
                              'bank_holder': _holder.text.trim(),
                              'bank_account': _account.text.trim(),
                            },
                    )
                  : null,
              child: Text(s.t('trs_confirmWithCode')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Charge en coût brut ; rend la charge utile du serveur (champs d'amortissement OU montant mensuel).
class CostSheet extends StatefulWidget {
  const CostSheet({super.key, required this.activities, this.initial});
  final List<Map<String, dynamic>> activities;
  final Map<String, dynamic>? initial;
  @override
  State<CostSheet> createState() => _CostSheetState();
}

class _CostSheetState extends State<CostSheet> {
  late final Map<String, dynamic> _i = widget.initial ?? const {};
  late final _label = TextEditingController(text: '${_i['label'] ?? ''}');
  late final _monthly = TextEditingController(text: _i['monthly_xof'] == null ? '' : '${_i['monthly_xof']}');
  late final _purchase = TextEditingController(text: _i['purchase_xof'] == null ? '' : '${_i['purchase_xof']}');
  late final _life = TextEditingController(text: _i['life_months'] == null ? '' : '${_i['life_months']}');
  late final _vendor = TextEditingController(text: '${_i['vendor'] ?? ''}');
  late String _nature = '${_i['nature'] ?? 'platform'}';
  late String _activity = '${_i['activity'] ?? ''}';
  late bool _active = _i['active'] != false;

  @override
  void dispose() {
    for (final c in [_label, _monthly, _purchase, _life, _vendor]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dep => _nature == 'depreciation';
  int? _n(TextEditingController c) => int.tryParse(c.text.trim());
  bool get _ready =>
      _label.text.trim().length >= 2 &&
      (_dep ? (_n(_purchase) ?? 0) > 0 && (_n(_life) ?? 0) > 0 : (_n(_monthly) ?? 0) > 0);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void re(_) => setState(() {});
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('trs_costAdd'), style: Theme.of(context).textTheme.titleMedium),
            TextField(
              key: const Key('trs-cost-label'),
              controller: _label,
              maxLength: 120,
              decoration: InputDecoration(labelText: s.t('trs_label')),
              onChanged: re,
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _nature,
              decoration: InputDecoration(labelText: s.t('trs_nature')),
              items: [for (final n in kNatures) DropdownMenuItem(value: n, child: Text(s.t('trs_nature_$n')))],
              onChanged: (v) => setState(() => _nature = v ?? 'platform'),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _activity,
              decoration: InputDecoration(labelText: s.t('trs_activity')),
              items: [
                DropdownMenuItem(value: '', child: Text(s.t('trs_commonShort'))),
                for (final a in widget.activities)
                  DropdownMenuItem(value: '${a['code']}', child: Text('${a['label']}')),
              ],
              onChanged: (v) => setState(() => _activity = v ?? ''),
            ),
            if (_dep) ...[
              TextField(
                key: const Key('trs-cost-purchase'),
                controller: _purchase,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('trs_purchase')),
                onChanged: re,
              ),
              TextField(
                key: const Key('trs-cost-life'),
                controller: _life,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('trs_life')),
                onChanged: re,
              ),
            ] else
              TextField(
                key: const Key('trs-cost-monthly'),
                controller: _monthly,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('trs_monthly')),
                onChanged: re,
              ),
            TextField(
              controller: _vendor,
              maxLength: 120,
              decoration: InputDecoration(labelText: s.t('trs_vendor')),
            ),
            if (_i['id'] != null)
              SwitchListTile(
                value: _active,
                title: Text(s.t('trs_active')),
                onChanged: (v) => setState(() => _active = v),
              ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('trs-cost-save'),
              onPressed: _ready
                  ? () => Navigator.pop(context, {
                      if (_i['id'] != null) 'id': _i['id'],
                      'label': _label.text.trim(),
                      'nature': _nature,
                      'activity': _activity.isEmpty ? null : _activity,
                      if (_dep) ...{
                        'purchase_xof': _n(_purchase),
                        'life_months': _n(_life),
                      } else
                        'monthly_xof': _n(_monthly),
                      if (_i['start_on'] != null) 'start_on': _i['start_on'],
                      if (_vendor.text.trim().isNotEmpty) 'vendor': _vendor.text.trim(),
                      'active': _active,
                    })
                  : null,
              child: Text(s.t('trs_save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Proposition de taux d'une activité (motif obligatoire, total ≤ 100 %).
class RatesSheet extends StatefulWidget {
  const RatesSheet({super.key, required this.activity, required this.current, required this.names});
  final String activity;
  final Map<String, num> current;
  final Map<String, String> names;
  @override
  State<RatesSheet> createState() => _RatesSheetState();
}

class _RatesSheetState extends State<RatesSheet> {
  late final Map<String, TextEditingController> _c = {
    for (final f in kMarginFunds)
      f: TextEditingController(text: widget.current[f] == null ? '' : _pct(widget.current[f]!)),
  };
  final _note = TextEditingController();

  @override
  void dispose() {
    for (final c in [..._c.values, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, num> get _rates => {
    for (final e in _c.entries)
      if (e.value.text.trim().isNotEmpty) e.key: num.tryParse(e.value.text.trim().replaceAll(',', '.')) ?? -1,
  };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = _rates;
    final rest = profitShare(r);
    final valid = r.values.every((v) => v >= 0 && v <= 100) && rest >= 0 && _note.text.trim().length >= 3;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('trs_propose'), style: Theme.of(context).textTheme.titleMedium),
            for (final f in kMarginFunds)
              TextField(
                key: Key('trs-rate-$f'),
                controller: _c[f],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: widget.names[f] ?? f, suffixText: '%'),
                onChanged: (_) => setState(() {}),
              ),
            const SizedBox(height: 8),
            Text(
              rest < 0 ? s.t('trs_over') : s.t('trs_rest', {'pct': _pct(rest)}),
              key: const Key('trs-rest'),
              style: TextStyle(color: rest < 0 ? Status.danger(context) : null),
            ),
            TextField(
              key: const Key('trs-rate-note'),
              controller: _note,
              maxLength: 1000,
              decoration: InputDecoration(labelText: s.t('trs_note')),
              onChanged: (_) => setState(() {}),
            ),
            Text(s.t('trs_twoSignatures'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('trs-rate-send'),
              onPressed: valid
                  ? () => Navigator.pop(context, {'activity': widget.activity, 'rates': r, 'note': _note.text.trim()})
                  : null,
              child: Text(s.t('trs_send')),
            ),
          ],
        ),
      ),
    );
  }
}
