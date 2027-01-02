// Boîtiers connectés dans l'application (parité du 28/12/2026) : mêmes fonctions et mêmes règles que
// le site (src/components/modules/ruchers/HiveBoxes*.jsx, HiveSpace.jsx, OwnerRules.jsx).
//  • Membre (/mes-boitiers) : demander des boîtiers pour un rucher, payer le devis, payer l'abonnement
//    mensuel, voir l'état et les paiements ; ouvrir les mesures.
//  • Mesures d'un rucher : boîtiers, courbe, estimations, travaux proposés, alertes, notes, règles.
//  • Équipe (/equipe/boitiers) : réglages, devis, refus, pose, retrait, logiciel d'un abonné.
// L'accès aux mesures est vérifié par la base ; un nouveau réglage ou une nouvelle règle part vide.
import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import 'fieldwork.dart' show OrderFormScreen;
import '../theme.dart';

const kHiveMetrics = ['weight_kg', 'temp_in_c', 'temp_out_c', 'humidity_pct', 'battery_pct', 'sound_db'];
const _ops = {'gt': '>', 'gte': '≥', 'lt': '<', 'lte': '≤', 'eq': '=', 'ne': '≠'};

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

String hiveBoxErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('hb_err_${e.message}')) return s.t('hb_err_${e.message}');
  if (e is ApiError && e.message != null && RegExp(r'^[a-z_]+$').hasMatch(e.message!)) return s.t('hb_err_failed');
  return errorText(context, e);
}

String _day(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '—';
  final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

String _when(BuildContext context, dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? S.of(context).t('hs_never') : dateTime(context, d.toLocal());
}

String _kg(num n) => ((n * 10).round() / 10).toString();
String _signed(num n) => '${n > 0 ? '+' : ''}${_kg(n)}';

/// Paiement Mobile Money d'un devis ou d'un mois : le serveur donne montant et référence.
Future<bool> _pay(BuildContext context, String prepare, Map<String, dynamic> payload, String confirm,
    Map<String, dynamic> Function(String partnerId, String reference) args, String description) async {
  final api = AppScope.of(context).api;
  try {
    final p = jsonMap(await api.fn(prepare, payload));
    final partnerId = '${p['partnerId'] ?? p['partner_id']}';
    if (!context.mounted) return false;
    return await payWithMobileMoney(
          context,
          amount: asInt(p['amount']),
          partnerId: partnerId,
          description: description,
          confirm: (ref) async {
            await api.fn(confirm, args(partnerId, ref));
          },
        ) ==
        true;
  } catch (e) {
    if (context.mounted) _snack(context, hiveBoxErrorText(context, e));
    return false;
  }
}

// ── Membre ─────────────────────────────────────────────────────────────────────────────────────────────
class HiveBoxesScreen extends StatefulWidget {
  const HiveBoxesScreen({super.key});
  @override
  State<HiveBoxesScreen> createState() => _HiveBoxesScreenState();
}

class _HiveBoxesScreenState extends State<HiveBoxesScreen> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('hiveBoxMemberBoard', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(hiveBoxErrorText(context, _error!))));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d['ready'] != true) {
      body = Center(child: EmptyState(s.t('hb_notReady')));
    } else {
      final enabled = d['enabled'] == true;
      final apiaries = jsonList(d['apiaries']);
      final equipped = apiaries.where((a) => asInt(a['boxes']) > 0 || a['request'] != null).toList();
      final shown = enabled ? apiaries : equipped;
      final price = enabled ? asInt(d['monthly_price_xof']) : 0;
      body = !enabled && equipped.isEmpty
          ? Center(child: EmptyState(s.t('hb_off')))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
                if (enabled) Text(s.t('hb_intro', {'price': fcfa(context, price)})),
                if (shown.isEmpty) EmptyState(s.t('hb_noApiary')),
                for (final a in shown) _ApiaryBoxes(a: a, price: price, enabled: enabled, onChanged: _load),
              ]),
            );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('hb_title'))), body: body);
  }
}

class _ApiaryBoxes extends StatelessWidget {
  const _ApiaryBoxes({required this.a, required this.price, required this.enabled, required this.onChanged});
  final Map<String, dynamic> a;
  final int price;
  final bool enabled;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final boxes = asInt(a['boxes']);
    final state = '${a['state']}';
    final payments = jsonList(a['payments']);
    final request = a['request'] == null ? null : jsonMap(a['request']);
    final open = request != null && ['requested', 'quoted', 'paid'].contains(request['status']);
    final id = '${a['apiary_id']}';
    return Card(
      key: Key('hb-a-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${a['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
            Chip(label: Text(s.t('hb_state_$state'))),
          ]),
          if (boxes > 0)
            Text([
              s.t('hb_boxes', {'n': '$boxes'}),
              if (a['paid_until'] != null)
                s.t(state == 'active' && payments.isEmpty ? 'hb_trialUntil' : 'hb_paidUntil', {'date': _day(a['paid_until'])}),
            ].join(' · ')),
          if (state == 'grace') Text(s.t('hb_graceHelp')),
          if (state == 'suspended') Text(s.t('hb_suspendedHelp'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (boxes > 0 && ['active', 'grace', 'corabeille'].contains(state))
            OutlinedButton.icon(
              key: Key('hb-open-$id'),
              icon: const Icon(Icons.show_chart),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HiveSpaceScreen(apiaryId: id, name: '${a['name'] ?? ''}'))),
              label: Text(s.t('hs_open')),
            ),
          if (boxes > 0 && price > 0) ...[
            Text(s.t('hb_month', {'amount': fcfa(context, price * boxes), 'n': '$boxes', 'price': fcfa(context, price)})),
            FilledButton(
              key: Key('hb-sub-$id'),
              onPressed: () async {
                final ok = await _pay(context, 'hiveSubPrepare', {'apiary_id': id}, 'hiveSubConfirm',
                    (p, r) => {'partner_id': p, 'transaction_id': r}, s.t('hb_subPayFor'));
                if (ok && context.mounted) {
                  _snack(context, s.t('hb_subPaid'));
                  await onChanged();
                }
              },
              child: Text(s.t('hb_subPay')),
            ),
          ],
          if (request != null) _RequestState(r: request, onChanged: onChanged),
          if (enabled && !open) _RequestForm(apiaryId: id, onDone: onChanged),
          if (payments.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(s.t('hb_history')),
              children: [
                for (final p in payments)
                  ListTile(
                    dense: true,
                    title: Text(s.t('hb_line', {'amount': fcfa(context, asIntOrNull(p['amount'])), 'n': '${p['boxes']}', 'date': _day(p['period_end'])})),
                  ),
              ],
            ),
        ]),
      ),
    );
  }
}

class _RequestState extends StatelessWidget {
  const _RequestState({required this.r, required this.onChanged});
  final Map<String, dynamic> r;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final st = '${r['status']}';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(Radii.s)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.t('hb_rs_$st'), style: Theme.of(context).textTheme.titleSmall),
        if (r['payment_issue'] == true) Text(s.t('hb_issue'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (st == 'quoted') Text(s.t('hb_quote', {'amount': fcfa(context, asIntOrNull(r['quote_xof']))})),
        if (r['quote_note'] != null) Text('${r['quote_note']}', style: Theme.of(context).textTheme.bodySmall),
        if (st == 'declined' && r['decline_reason'] != null) Text('${r['decline_reason']}', style: Theme.of(context).textTheme.bodySmall),
        Wrap(spacing: 8, children: [
          if (st == 'quoted')
            FilledButton(
              key: Key('hb-pay-${r['id']}'),
              onPressed: () async {
                final ok = await _pay(context, 'hiveBoxPayPrepare', {'request_id': r['id']}, 'hiveBoxPayConfirm',
                    (_, ref) => {'request_id': r['id'], 'transaction_id': ref}, s.t('hb_payFor'));
                if (ok && context.mounted) {
                  _snack(context, s.t('hb_paid'));
                  await onChanged();
                }
              },
              child: Text(s.t('hb_pay')),
            ),
          if (st == 'requested' || st == 'quoted')
            TextButton(
              key: Key('hb-cancel-${r['id']}'),
              onPressed: () async {
                try {
                  await AppScope.of(context).api.fn('hiveBoxCancel', {'request_id': r['id']});
                  if (!context.mounted) return;
                  _snack(context, s.t('hb_cancelled'));
                  await onChanged();
                } catch (e) {
                  if (context.mounted) _snack(context, hiveBoxErrorText(context, e));
                }
              },
              child: Text(s.t('hb_cancel')),
            ),
        ]),
      ]),
    );
  }
}

class _RequestForm extends StatefulWidget {
  const _RequestForm({required this.apiaryId, required this.onDone});
  final String apiaryId;
  final Future<void> Function() onDone;
  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final _n = TextEditingController(), _note = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    _n.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final n = int.tryParse(_n.text.trim());
    final ok = n != null && n >= 1 && n <= 50;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      Text(s.t('hb_reqTitle'), style: Theme.of(context).textTheme.titleSmall),
      TextField(
        key: Key('hb-n-${widget.apiaryId}'),
        controller: _n,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: s.t('hb_reqCount'), helperText: '1 – 50'),
        onChanged: (_) => setState(() {}),
      ),
      TextField(controller: _note, maxLength: 1000, maxLines: 2, decoration: InputDecoration(labelText: s.t('hb_reqNote'))),
      FilledButton(
        key: Key('hb-req-${widget.apiaryId}'),
        onPressed: _busy || !ok
            ? null
            : () async {
                setState(() => _busy = true);
                try {
                  await AppScope.of(context).api.fn('hiveBoxRequest', {
                    'apiary_id': widget.apiaryId,
                    'boxes': n,
                    if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                  });
                  if (!mounted) return;
                  _snack(this.context, s.t('hb_reqSent'));
                  await widget.onDone();
                } catch (e) {
                  if (mounted) _snack(this.context, hiveBoxErrorText(this.context, e));
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
        child: Text(s.t('hb_reqSend')),
      ),
    ]);
  }
}

// ── Mesures d'un rucher ────────────────────────────────────────────────────────────────────────────────
class HiveSpaceScreen extends StatefulWidget {
  const HiveSpaceScreen({super.key, required this.apiaryId, this.name = ''});
  final String apiaryId;
  final String name;
  @override
  State<HiveSpaceScreen> createState() => _HiveSpaceScreenState();
}

class _HiveSpaceScreenState extends State<HiveSpaceScreen> {
  Map<String, dynamic>? _d;
  bool _denied = false;
  String _metric = 'weight_kg', _range = 'week';
  List<Map<String, dynamic>>? _points;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('hiveOverview', {'apiary_id': widget.apiaryId}));
      if (!mounted) return;
      setState(() => (_d = r, _denied = false));
      if (jsonList(r['boxes']).isNotEmpty) await _loadReadings();
    } catch (_) {
      if (mounted) setState(() => _denied = true);
    }
  }

  Future<void> _loadReadings() async {
    setState(() => _points = null);
    try {
      final r = await AppScope.of(context).api.fn('hiveReadings', {'apiary_id': widget.apiaryId, 'range': _range});
      if (mounted) setState(() => _points = r is List ? jsonList(r) : const []);
    } catch (_) {
      if (mounted) setState(() => _points = const []);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return;
      _snack(context, s.t(done));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, hiveBoxErrorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_denied) {
      body = Center(child: EmptyState(s.t('hs_denied')));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final boxes = jsonList(d['boxes']);
      final proposals = jsonList(d['proposals']);
      final alerts = jsonList(d['alerts']);
      final notes = jsonList(d['notes']);
      final estimates = boxes.where((b) => b['estimate'] is Map && jsonMap(b['estimate'])['now_kg'] != null && jsonMap(b['estimate'])['from_kg'] != null).toList();
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          if (boxes.isEmpty) EmptyState(s.t('hs_noBox')),
          if (boxes.isNotEmpty) ...[
            SectionTitle(s.t('hs_boxes')),
            for (final b in boxes)
              Card(
                child: ListTile(
                  title: Text('${b['name'] ?? ''}'),
                  subtitle: Text([
                    s.t('hs_lastSeen', {'date': _when(context, b['last_seen_at'])}),
                    if (b['last'] is Map)
                      [for (final m in kHiveMetrics) if (jsonMap(b['last'])[m] != null) '${s.t('hs_m_$m')} ${jsonMap(b['last'])[m]}'].join(' · '),
                  ].where((x) => x.isNotEmpty).join('\n')),
                  trailing: Chip(label: Text(s.t(b['silent'] == true ? 'hs_silent' : 'hs_online'))),
                ),
              ),
            SectionTitle(s.t('hs_metric')),
            DropdownButtonFormField<String>(
              key: const Key('hs-metric'),
              initialValue: _metric,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.t('hs_metric')),
              items: [for (final m in kHiveMetrics) DropdownMenuItem(value: m, child: Text(s.t('hs_m_$m')))],
              onChanged: (v) => setState(() => _metric = v ?? _metric),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [for (final r in ['day', 'week', 'month']) ButtonSegment(value: r, label: Text(s.t('hs_r_$r')))],
              selected: {_range},
              onSelectionChanged: (v) {
                setState(() => _range = v.first);
                unawaited(_loadReadings());
              },
            ),
            const SizedBox(height: 8),
            if (_points == null)
              const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
            else if (!_points!.any((p) => p[_metric] != null))
              Text(s.t('hs_noData'))
            else
              HiveChart(points: _points!, boxes: boxes, metric: _metric, label: s.t('hs_chartLabel', {'metric': s.t('hs_m_$_metric'), 'range': s.t('hs_r_$_range')})),
            if (estimates.isNotEmpty) ...[
              SectionTitle(s.t('hs_estimates')),
              for (final b in estimates) _estimate(context, b, d['last_harvest'] != null),
              Text(s.t('hs_estimateNote'), style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
          if (proposals.isNotEmpty) ...[
            SectionTitle(s.t('hs_proposals')),
            for (final p in proposals)
              Card(
                child: ListTile(
                  title: Text(s.t('hs_proposal', {'work': '${p['rate_label'] ?? ''}', 'reason': '${p['reason'] ?? ''}'})),
                  subtitle: Wrap(spacing: 8, children: [
                    FilledButton(
                      key: Key('hs-order-${p['id']}'),
                      onPressed: () async {
                        try {
                          final cat = jsonMap(await AppScope.of(context).api.fn('fieldworkCatalog', {}));
                          if (!context.mounted) return;
                          final r = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
                            builder: (_) => OrderFormScreen(
                              apiaries: [{'id': widget.apiaryId, 'name': d['name'] ?? widget.name, 'commune': ''}],
                              catalog: cat,
                              initialRate: '${p['rate_id']}',
                            ),
                          ));
                          if (r != null) await _run('hiveProposalClose', {'proposal_id': p['id'], 'status': 'ordered'}, 'hs_ordered');
                        } catch (e) {
                          if (context.mounted) _snack(context, hiveBoxErrorText(context, e));
                        }
                      },
                      child: Text(s.t('hs_order')),
                    ),
                    TextButton(
                      onPressed: () => _run('hiveProposalClose', {'proposal_id': p['id'], 'status': 'dismissed'}, 'hs_dismissed'),
                      child: Text(s.t('hs_dismiss')),
                    ),
                  ]),
                ),
              ),
          ],
          SectionTitle(s.t('hs_alerts')),
          if (alerts.isEmpty) Text(s.t('hs_noAlerts')),
          for (final a in alerts)
            CompactTile(
              icon: Icons.notifications_outlined,
              title: '${a['rule'] ?? ''} · ${a['box'] ?? ''}',
              subtitle: '${_when(context, a['at'])} (${s.t(a['team'] == true ? 'hs_alertTeam' : 'hs_alertMine')})',
            ),
          if (notes.isNotEmpty) ...[
            SectionTitle(s.t('hs_notes')),
            for (final n in notes) CompactTile(icon: Icons.sticky_note_2_outlined, title: '${n['text'] ?? ''}', subtitle: _when(context, n['at'])),
          ],
          if (d['is_owner'] == true) ..._rules(d),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(widget.name.isEmpty ? s.t('hs_title') : widget.name)), body: body);
  }

  Widget _estimate(BuildContext context, Map<String, dynamic> b, bool harvest) {
    final s = S.of(context);
    final e = jsonMap(b['estimate']);
    final now = num.parse('${e['now_kg']}'), from = num.parse('${e['from_kg']}');
    final week = e['week_from_kg'] == null ? null : num.parse('${e['week_from_kg']}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text([
        '${b['name']} —',
        s.t(harvest ? 'hs_estimateHarvest' : 'hs_estimateStart', {'gain': _signed(now - from), 'date': _day(e['since']), 'from': _kg(from), 'now': _kg(now)}),
        if (week != null) s.t('hs_estimateWeek', {'gain': _signed(now - week), 'from': _kg(week), 'now': _kg(now)}),
      ].join(' ')),
    );
  }

  List<Widget> _rules(Map<String, dynamic> d) {
    final s = S.of(context);
    final rules = jsonList(d['rules']);
    final rates = jsonList(d['rates']);
    final links = jsonList(d['own_links']);
    Future<void> edit([Map<String, dynamic>? r]) async {
      final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
        builder: (_) => RuleFormScreen(apiaryId: widget.apiaryId, rule: r, rates: rates, links: links),
      ));
      if (v != null) await _run('hiveOwnerRuleSave', v, 'hs_ruleSaved');
    }

    return [
      SectionTitle(s.t('hs_rulesTitle')),
      Text(s.t('hs_rulesIntro'), style: Theme.of(context).textTheme.bodySmall),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(key: const Key('hs-rule-add'), icon: const Icon(Icons.add), onPressed: edit, label: Text(s.t('hs_ruleAdd'))),
      ),
      if (rules.isEmpty) Text(s.t('hs_rulesNone')),
      for (final r in rules)
        Card(
          key: Key('hs-rule-${r['id']}'),
          child: ListTile(
            title: Text('${r['name']}'),
            subtitle: Text('${s.t(r['active'] == true ? 'hs_ruleOn' : 'hs_ruleOff')} · ${s.t('hs_fires', {'n': '${asInt(r['fires_7d'])}'})}'),
            onTap: () => edit(r),
            trailing: Wrap(children: [
              IconButton(
                key: Key('hs-rule-toggle-${r['id']}'),
                tooltip: s.t(r['active'] == true ? 'hs_turnOff' : 'hs_turnOn'),
                icon: Icon(r['active'] == true ? Icons.toggle_on : Icons.toggle_off_outlined),
                onPressed: () => _run('hiveOwnerRuleSave', rulePayload(widget.apiaryId, {...r, 'active': r['active'] != true}), 'hs_ruleSaved'),
              ),
              IconButton(
                key: Key('hs-rule-del-${r['id']}'),
                tooltip: s.t('hs_ruleDelete'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      content: Text(s.t('hs_deleteConfirm', {'name': '${r['name']}'})),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('hs_cancel'))),
                        FilledButton(key: const Key('hs-del-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('hs_ruleDelete'))),
                      ],
                    ),
                  );
                  if (ok == true) await _run('hiveOwnerRuleDelete', {'rule_id': r['id']}, 'hs_ruleDeleted');
                },
              ),
            ]),
          ),
        ),
    ];
  }
}

/// Règle enregistrée telle que le serveur l'attend (mêmes champs que le site).
Map<String, dynamic> rulePayload(String apiaryId, Map<String, dynamic> r) {
  final silence = r['trigger'] == 'silence';
  return {
    if (r['id'] != null) 'id': r['id'],
    'apiary_id': apiaryId,
    'name': '${r['name'] ?? ''}'.trim(),
    'active': r['active'] == true,
    'trigger': silence ? 'silence' : 'message',
    'msg_type': null,
    'silence_hours': silence ? r['silence_hours'] : null,
    'conditions': silence ? const [] : jsonList(r['conditions']),
    'actions': [
      for (final a in jsonList(r['actions']))
        if (a['kind'] == 'notify')
          {
            'kind': 'notify',
            'title': '${a['title'] ?? ''}'.trim(),
            if ('${a['body'] ?? ''}'.trim().isNotEmpty) 'body': '${a['body']}'.trim(),
            'crew': a['crew'] == true,
          }
        else
          a,
    ],
    'cooldown_minutes': r['cooldown_minutes'],
  };
}

/// Courbe simple d'une mesure, une ligne par boîtier, avec les bornes lues sous forme de texte.
class HiveChart extends StatelessWidget {
  const HiveChart({super.key, required this.points, required this.boxes, required this.metric, required this.label});
  final List<Map<String, dynamic>> points;
  final List<Map<String, dynamic>> boxes;
  final String metric;
  final String label;

  @override
  Widget build(BuildContext context) {
    final series = <String, List<(DateTime, double)>>{};
    for (final p in points) {
      final v = p[metric], t = DateTime.tryParse('${p['t']}');
      if (v == null || t == null) continue;
      final n = double.tryParse('$v');
      if (n == null) continue;
      (series['${p['link_id']}'] ??= []).add((t, n));
    }
    for (final l in series.values) {
      l.sort((a, b) => a.$1.compareTo(b.$1));
    }
    final all = [for (final l in series.values) ...l];
    final lo = all.map((x) => x.$2).reduce(math.min), hi = all.map((x) => x.$2).reduce(math.max);
    final t0 = all.map((x) => x.$1).reduce((a, b) => a.isBefore(b) ? a : b), t1 = all.map((x) => x.$1).reduce((a, b) => a.isAfter(b) ? a : b);
    final palette = [Theme.of(context).colorScheme.primary, Colors.teal, Colors.deepOrange, Colors.indigo, Colors.brown, Colors.pink];
    final names = {for (final b in boxes) '${b['link_id']}': '${b['name'] ?? ''}'};
    final keys = series.keys.toList();
    return Semantics(
      label: '$label. ${_kg(lo)} – ${_kg(hi)}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_kg(hi), style: Theme.of(context).textTheme.bodySmall),
        SizedBox(
          height: 200,
          width: double.infinity,
          child: ExcludeSemantics(
            child: CustomPaint(painter: _ChartPainter([for (final k in keys) series[k]!], [for (var i = 0; i < keys.length; i++) palette[i % palette.length]], lo, hi, t0, t1, Theme.of(context).dividerColor)),
          ),
        ),
        Row(children: [
          Text(_kg(lo), style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          Text('${_day(t0.toIso8601String())} → ${_day(t1.toIso8601String())}', style: Theme.of(context).textTheme.bodySmall),
        ]),
        Wrap(spacing: 12, children: [
          for (var i = 0; i < keys.length; i++)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 12, height: 3, color: palette[i % palette.length]),
              const SizedBox(width: 4),
              Text(names[keys[i]] ?? '—'),
            ]),
        ]),
      ]),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.series, this.colors, this.lo, this.hi, this.t0, this.t1, this.grid);
  final List<List<(DateTime, double)>> series;
  final List<Color> colors;
  final double lo, hi;
  final DateTime t0, t1;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final g = Paint()..color = grid..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }
    final span = t1.difference(t0).inMilliseconds.toDouble();
    final range = hi - lo;
    for (var s = 0; s < series.length; s++) {
      final paint = Paint()
        ..color = colors[s]
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;
      final path = Path();
      for (final (i, (t, v)) in series[s].indexed) {
        final x = span == 0 ? size.width / 2 : size.width * t.difference(t0).inMilliseconds / span;
        final y = range == 0 ? size.height / 2 : size.height - size.height * (v - lo) / range;
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, paint);
      if (series[s].length == 1) canvas.drawCircle(path.getBounds().center, 3, paint..style = PaintingStyle.fill);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.series != series;
}

/// Éditeur d'une règle. Nouvelle règle : aucun chiffre pré-rempli (seuils, heures, délai entre deux
/// déclenchements) ; l'enregistrement reste bloqué tant qu'ils ne sont pas saisis.
class RuleFormScreen extends StatefulWidget {
  const RuleFormScreen({super.key, required this.apiaryId, this.rule, this.rates = const [], this.links = const []});
  final String apiaryId;
  final Map<String, dynamic>? rule;
  final List<Map<String, dynamic>> rates;
  final List<Map<String, dynamic>> links;
  @override
  State<RuleFormScreen> createState() => _RuleFormScreenState();
}

class _RuleFormScreenState extends State<RuleFormScreen> {
  late final _name = TextEditingController(text: '${widget.rule?['name'] ?? ''}');
  late bool _active = widget.rule == null || widget.rule!['active'] == true;
  late String _trigger = '${widget.rule?['trigger'] ?? 'message'}';
  late String _hours = widget.rule?['silence_hours'] == null ? '' : '${widget.rule!['silence_hours']}';
  late String _cooldown = widget.rule?['cooldown_minutes'] == null ? '' : '${widget.rule!['cooldown_minutes']}';
  late final List<Map<String, dynamic>> _conds = [for (final c in jsonList(widget.rule?['conditions'])) {...c}];
  late final List<Map<String, dynamic>> _acts = widget.rule == null
      ? [{'kind': 'notify', 'title': '', 'body': '', 'crew': false}]
      : [for (final a in jsonList(widget.rule!['actions'])) {...a}];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  num? _num(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(',', '.'));

  /// Corps prêt à envoyer, ou null tant qu'il manque une valeur.
  Map<String, dynamic>? _payload() {
    if (_name.text.trim().length < 2 || _acts.isEmpty) return null;
    final hours = int.tryParse(_hours), cooldown = int.tryParse(_cooldown);
    if (cooldown == null || cooldown < 0 || cooldown > 10080) return null;
    if (_trigger == 'silence' && (hours == null || hours < 1 || hours > 720)) return null;
    final conds = <Map<String, dynamic>>[];
    if (_trigger == 'message') {
      for (final c in _conds) {
        final k = c['kind'];
        if (k == 'contains') {
          if ('${c['text'] ?? ''}'.trim().isEmpty) return null;
          conds.add({'kind': k, 'field': c['field'], 'text': '${c['text']}'.trim()});
        } else if (k == 'variation') {
          final a = _num(c['amount']);
          if (a == null || a <= 0) return null;
          conds.add({'kind': k, 'field': c['field'], 'direction': c['direction'], 'amount': a});
        } else {
          final v = _num(c['value']);
          if (v == null) return null;
          if (k == 'repeat') {
            final n = int.tryParse('${c['count'] ?? ''}');
            if (n == null || n < 2 || n > 50) return null;
            conds.add({'kind': k, 'field': c['field'], 'op': c['op'], 'value': v, 'count': n});
          } else {
            conds.add({'kind': k, 'field': c['field'], 'op': c['op'], 'value': v});
          }
        }
      }
    }
    for (final a in _acts) {
      if (a['kind'] == 'notify' && '${a['title'] ?? ''}'.trim().length < 2) return null;
      if (a['kind'] == 'note' && '${a['text'] ?? ''}'.trim().length < 2) return null;
      if (a['kind'] == 'mission' && '${a['rate_id'] ?? ''}'.isEmpty) return null;
      if (a['kind'] == 'emit_own' && '${a['link_id'] ?? ''}'.isEmpty) return null;
    }
    return rulePayload(widget.apiaryId, {
      'id': widget.rule?['id'],
      'name': _name.text,
      'active': _active,
      'trigger': _trigger,
      'silence_hours': hours,
      'conditions': conds,
      'actions': [
        for (final a in _acts)
          if (a['kind'] == 'note') {'kind': 'note', 'text': '${a['text']}'.trim()} else a,
      ],
      'cooldown_minutes': cooldown,
    });
  }

  Widget _num_(String key, String label, String value, void Function(String) set, {bool decimal = false}) => SizedBox(
        width: 140,
        child: TextFormField(
          key: Key(key),
          initialValue: value,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal, signed: decimal),
          decoration: InputDecoration(labelText: label),
          onChanged: (v) => setState(() => set(v.trim())),
        ),
      );

  Widget _field(Map<String, dynamic> c, int i) {
    final s = S.of(context);
    final options = [...kHiveMetrics, 'state'];
    return DropdownButton<String>(
      key: Key('hs-c-field-$i'),
      value: options.contains(c['field']) ? '${c['field']}' : null,
      items: [for (final m in options) DropdownMenuItem(value: m, child: Text(s.t('hs_m_$m')))],
      onChanged: (v) => setState(() => c['field'] = v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final kinds = ['notify', 'note', if (widget.rates.isNotEmpty) 'mission', if (widget.links.isNotEmpty) 'emit_own'];
    final body = _payload();
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.rule == null ? 'hs_ruleAdd' : 'hs_ruleEdit'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        TextField(key: const Key('hs-r-name'), controller: _name, maxLength: 120, decoration: InputDecoration(labelText: s.t('hs_ruleName')), onChanged: (_) => setState(() {})),
        Text(s.t('hs_when'), style: Theme.of(context).textTheme.titleSmall),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          DropdownButton<String>(
            key: const Key('hs-r-trigger'),
            value: _trigger,
            items: [
              DropdownMenuItem(value: 'message', child: Text(s.t('hs_whenMessage'))),
              DropdownMenuItem(value: 'silence', child: Text(s.t('hs_whenSilence'))),
            ],
            onChanged: (v) => setState(() => _trigger = v ?? _trigger),
          ),
          if (_trigger == 'silence') _num_('hs-r-hours', s.t('hs_hours'), _hours, (v) => _hours = v),
        ]),
        if (_trigger == 'message') ...[
          const SizedBox(height: 8),
          Text(s.t('hs_conditions'), style: Theme.of(context).textTheme.titleSmall),
          for (final (i, c) in _conds.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(s.t('hs_k_${c['kind']}'), style: Theme.of(context).textTheme.labelLarge),
                  _field(c, i),
                  if (c['kind'] == 'threshold' || c['kind'] == 'repeat') ...[
                    DropdownButton<String>(
                      value: '${c['op']}',
                      items: [for (final e in _ops.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                      onChanged: (v) => setState(() => c['op'] = v),
                    ),
                    _num_('hs-c-value-$i', s.t('hs_value'), '${c['value'] ?? ''}', (v) => c['value'] = v, decimal: true),
                  ],
                  if (c['kind'] == 'repeat') _num_('hs-c-count-$i', s.t('hs_count'), '${c['count'] ?? ''}', (v) => c['count'] = v),
                  if (c['kind'] == 'variation') ...[
                    DropdownButton<String>(
                      value: '${c['direction']}',
                      items: [
                        DropdownMenuItem(value: 'drop', child: Text(s.t('hs_drop'))),
                        DropdownMenuItem(value: 'rise', child: Text(s.t('hs_rise'))),
                      ],
                      onChanged: (v) => setState(() => c['direction'] = v),
                    ),
                    _num_('hs-c-amount-$i', s.t('hs_amount'), '${c['amount'] ?? ''}', (v) => c['amount'] = v, decimal: true),
                  ],
                  if (c['kind'] == 'contains')
                    SizedBox(
                      width: 200,
                      child: TextFormField(
                        initialValue: '${c['text'] ?? ''}',
                        maxLength: 100,
                        decoration: InputDecoration(labelText: s.t('hs_text')),
                        onChanged: (v) => setState(() => c['text'] = v),
                      ),
                    ),
                  TextButton(onPressed: () => setState(() => _conds.removeAt(i)), child: Text(s.t('hs_remove'))),
                ]),
              ),
            ),
          if (_conds.length < 10)
            Wrap(spacing: 6, children: [
              for (final k in ['threshold', 'variation', 'repeat', 'contains'])
                ActionChip(
                  key: Key('hs-add-c-$k'),
                  label: Text('+ ${s.t('hs_k_$k')}'),
                  onPressed: () => setState(() => _conds.add({
                        'kind': k,
                        'field': k == 'contains' ? 'state' : 'weight_kg',
                        if (k == 'threshold' || k == 'repeat') 'op': 'gte',
                        if (k == 'variation') 'direction': 'drop',
                      })),
                ),
            ]),
        ],
        const SizedBox(height: 8),
        Text(s.t('hs_actions'), style: Theme.of(context).textTheme.titleSmall),
        for (final (i, a) in _acts.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(s.t('hs_a_${a['kind']}'), style: Theme.of(context).textTheme.labelLarge)),
                  TextButton(onPressed: () => setState(() => _acts.removeAt(i)), child: Text(s.t('hs_remove'))),
                ]),
                if (a['kind'] == 'notify') ...[
                  TextFormField(
                    key: Key('hs-a-title-$i'),
                    initialValue: '${a['title'] ?? ''}',
                    maxLength: 120,
                    decoration: InputDecoration(labelText: s.t('hs_alertTitle')),
                    onChanged: (v) => setState(() => a['title'] = v),
                  ),
                  TextFormField(
                    initialValue: '${a['body'] ?? ''}',
                    maxLength: 300,
                    decoration: InputDecoration(labelText: s.t('hs_alertBody')),
                    onChanged: (v) => setState(() => a['body'] = v),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: a['crew'] == true,
                    title: Text(s.t('hs_crew')),
                    onChanged: (v) => setState(() => a['crew'] = v == true),
                  ),
                ],
                if (a['kind'] == 'note')
                  TextFormField(
                    initialValue: '${a['text'] ?? ''}',
                    maxLength: 300,
                    decoration: InputDecoration(labelText: s.t('hs_noteText')),
                    onChanged: (v) => setState(() => a['text'] = v),
                  ),
                if (a['kind'] == 'mission')
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: widget.rates.any((r) => '${r['id']}' == '${a['rate_id']}') ? '${a['rate_id']}' : null,
                    decoration: InputDecoration(labelText: s.t('hs_work')),
                    items: [for (final r in widget.rates) DropdownMenuItem(value: '${r['id']}', child: Text('${r['label']}'))],
                    onChanged: (v) => setState(() => a['rate_id'] = v),
                  ),
                if (a['kind'] == 'emit_own')
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: widget.links.any((l) => '${l['id']}' == '${a['link_id']}') ? '${a['link_id']}' : null,
                    decoration: InputDecoration(labelText: s.t('hs_software')),
                    items: [for (final l in widget.links) DropdownMenuItem(value: '${l['id']}', child: Text('${l['name']}'))],
                    onChanged: (v) => setState(() => a['link_id'] = v),
                  ),
              ]),
            ),
          ),
        if (_acts.length < 6)
          Wrap(spacing: 6, children: [
            for (final k in kinds)
              ActionChip(
                key: Key('hs-add-a-$k'),
                label: Text('+ ${s.t('hs_a_$k')}'),
                onPressed: () => setState(() => _acts.add(switch (k) {
                      'notify' => {'kind': k, 'title': '', 'body': '', 'crew': false},
                      'note' => {'kind': k, 'text': ''},
                      'mission' => {'kind': k, 'rate_id': ''},
                      _ => {'kind': k, 'link_id': ''},
                    })),
              ),
          ]),
        Text(s.t('hs_help'), style: Theme.of(context).textTheme.bodySmall),
        _num_('hs-r-cooldown', s.t('hs_cooldown'), _cooldown, (v) => _cooldown = v),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('hs_ruleActive'))),
        FilledButton(key: const Key('hs-r-save'), onPressed: body == null ? null : () => Navigator.pop(context, body), child: Text(s.t('hs_ruleSave'))),
      ]),
    );
  }
}

// ── Équipe ─────────────────────────────────────────────────────────────────────────────────────────────
class HiveBoxesTeamScreen extends StatefulWidget {
  const HiveBoxesTeamScreen({super.key});
  @override
  State<HiveBoxesTeamScreen> createState() => _HiveBoxesTeamScreenState();
}

class _HiveBoxesTeamScreenState extends State<HiveBoxesTeamScreen> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('hiveBoxTeamBoard', {}));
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
      if (mounted) _snack(context, hiveBoxErrorText(context, e));
      return false;
    }
  }

  Future<String?> _ask(String label) => showDialog<String>(context: context, builder: (_) => _AskDialog(label: label));

  Future<void> _install(String apiaryId, String? requestId, List<Map<String, dynamic>> free) async {
    final s = S.of(context);
    if (free.isEmpty) return _snack(context, s.t('hbt_noFreeLink'));
    final ids = await showDialog<List<String>>(context: context, builder: (_) => _LinkPicker(links: free));
    if (ids == null || ids.isEmpty) return;
    await _act('hiveBoxInstall', {'apiary_id': apiaryId, 'request_id': requestId, 'link_ids': ids}, 'hbt_installed');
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
    } else if (d['ready'] != true) {
      body = Center(child: EmptyState(s.t('hb_notReady')));
    } else {
      final admin = d['is_admin'] == true;
      final requests = jsonList(d['requests']);
      final apiaries = jsonList(d['apiaries']);
      final issues = jsonList(d['sub_issues']);
      List<Map<String, dynamic>> freeFor(dynamic id) => jsonList(apiaries.where((a) => a['apiary_id'] == id).firstOrNull?['free_links']);
      final owners = {for (final r in requests) if (r['owner_id'] != null) '${r['owner_id']}': '${r['owner_name'] ?? '—'}'};
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          if (admin) _HbSettings(settings: jsonMap(d['settings']), onSave: (v) => _act('hiveBoxSaveSettings', v, 'hbt_saved')),
          SectionTitle(s.t('hbt_requests')),
          if (requests.isEmpty) Text(s.t('hbt_noRequests')),
          for (final r in requests)
            Card(
              key: Key('hbt-r-${r['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(s.t('hbt_by', {'owner': '${r['owner_name'] ?? '—'}', 'apiary': '${r['apiary_name'] ?? ''}', 'n': '${r['boxes']}'}))),
                    Chip(label: Text(s.t('hb_rs_${r['status']}'))),
                  ]),
                  if (r['note'] != null) Text('${r['note']}', style: Theme.of(context).textTheme.bodySmall),
                  if (r['payment_issue'] == true)
                    Text(s.t('hbt_issueRequest', {'reference': '${r['payment_reference'] ?? ''}'}), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  if (r['quote_xof'] != null && r['status'] != 'requested') Text(s.t('hb_quote', {'amount': fcfa(context, asIntOrNull(r['quote_xof']))})),
                  Wrap(spacing: 8, children: [
                    if (admin && (r['status'] == 'requested' || r['status'] == 'quoted')) ...[
                      FilledButton(
                        key: Key('hbt-quote-${r['id']}'),
                        onPressed: () async {
                          final v = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _QuoteDialog(r: r));
                          if (v != null) await _act('hiveBoxQuote', {'request_id': r['id'], ...v}, 'hbt_quoted');
                        },
                        child: Text(s.t('hbt_quote')),
                      ),
                      OutlinedButton(
                        key: Key('hbt-decline-${r['id']}'),
                        onPressed: () async {
                          final why = await _ask(s.t('hbt_reason'));
                          if (why != null) await _act('hiveBoxDecline', {'request_id': r['id'], 'reason': why}, 'hbt_declined');
                        },
                        child: Text(s.t('hbt_decline')),
                      ),
                    ],
                    if (r['status'] == 'paid' && r['payment_issue'] != true)
                      FilledButton(
                        key: Key('hbt-install-${r['id']}'),
                        onPressed: () => _install('${r['apiary_id']}', '${r['id']}', freeFor(r['apiary_id'])),
                        child: Text(s.t('hbt_install')),
                      ),
                  ]),
                ]),
              ),
            ),
          if (apiaries.isNotEmpty) ...[
            SectionTitle(s.t('hbt_apiaries')),
            for (final a in apiaries)
              Card(
                key: Key('hbt-a-${a['apiary_id']}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${a['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
                      Chip(label: Text(s.t('hb_state_${a['state']}'))),
                    ]),
                    if (a['paid_until'] != null) Text(s.t('hb_paidUntil', {'date': _day(a['paid_until'])})),
                    for (final b in jsonList(a['boxes']))
                      CompactTile(
                        icon: Icons.sensors,
                        title: '${b['name'] ?? ''}',
                        subtitle: s.t('hbt_lastSeen', {'date': _when(context, b['last_seen_at'])}),
                        trailing: admin
                            ? TextButton(
                                key: Key('hbt-remove-${b['link_id']}'),
                                onPressed: () async {
                                  final why = await _ask(s.t('hbt_reason'));
                                  if (why != null) await _act('hiveBoxRemove', {'link_id': b['link_id'], 'reason': why}, 'hbt_removed');
                                },
                                child: Text(s.t('hbt_remove')),
                              )
                            : null,
                      ),
                    Wrap(spacing: 8, children: [
                      if (jsonList(a['boxes']).isNotEmpty)
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HiveSpaceScreen(apiaryId: '${a['apiary_id']}', name: '${a['name'] ?? ''}'))),
                          child: Text(s.t('hs_open')),
                        ),
                      if (a['owner_kind'] == 'corabeille')
                        FilledButton(
                          key: Key('hbt-install-a-${a['apiary_id']}'),
                          onPressed: () => _install('${a['apiary_id']}', null, jsonList(a['free_links'])),
                          child: Text(s.t('hbt_install')),
                        ),
                    ]),
                  ]),
                ),
              ),
          ],
          if (admin && owners.isNotEmpty) _LinkOwner(owners: owners, onSave: (v) => _act('hiveLinkOwner', v, 'hs_linkSaved')),
          if (issues.isNotEmpty) ...[
            SectionTitle(s.t('hbt_issues')),
            for (final x in issues) Text(s.t('hbt_issueLine', {'amount': fcfa(context, asIntOrNull(x['amount'])), 'reference': '${x['reference'] ?? ''}'})),
          ],
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('hbt_title'))), body: body);
  }
}

/// Réglages : aucune valeur inventée ; un réglage vide doit être saisi avant d'enregistrer.
class _HbSettings extends StatefulWidget {
  const _HbSettings({required this.settings, required this.onSave});
  final Map<String, dynamic> settings;
  final Future<bool> Function(Map<String, dynamic>) onSave;
  @override
  State<_HbSettings> createState() => _HbSettingsState();
}

class _HbSettingsState extends State<_HbSettings> {
  static const _keys = {'monthly_price_xof': 10000000, 'trial_days': 60, 'grace_days': 60, 'reminder_days': 30};
  late bool _enabled = widget.settings['enabled'] == true;
  late final Map<String, TextEditingController> _c = {
    for (final k in _keys.keys) k: TextEditingController(text: widget.settings[k] == null ? '' : '${widget.settings[k]}'),
  };
  bool _busy = false;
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
    final v = {for (final e in _keys.entries) e.key: int.tryParse(_c[e.key]!.text.trim())};
    final ok = _keys.entries.every((e) => v[e.key] != null && v[e.key]! >= 0 && v[e.key]! <= e.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('hbt_settings'), style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            key: const Key('hbt-enabled'),
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            onChanged: (x) => setState(() => _enabled = x),
            title: Text(s.t('hbt_enabled')),
          ),
          for (final k in _keys.keys)
            TextField(
              key: Key('hbt-set-$k'),
              controller: _c[k],
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('hbt_set_$k')),
              onChanged: (_) => setState(() {}),
            ),
          FilledButton(
            key: const Key('hbt-save'),
            onPressed: _busy || !ok
                ? null
                : () async {
                    setState(() => _busy = true);
                    await widget.onSave({'enabled': _enabled, for (final k in _keys.keys) k: v[k]});
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(s.t('hbt_save')),
          ),
        ]),
      ),
    );
  }
}

class _QuoteDialog extends StatefulWidget {
  const _QuoteDialog({required this.r});
  final Map<String, dynamic> r;
  @override
  State<_QuoteDialog> createState() => _QuoteDialogState();
}

class _QuoteDialogState extends State<_QuoteDialog> {
  late final _amount = TextEditingController(text: widget.r['quote_xof'] == null ? '' : '${widget.r['quote_xof']}');
  late final _note = TextEditingController(text: '${widget.r['quote_note'] ?? ''}');
  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final a = int.tryParse(_amount.text.trim());
    return AlertDialog(
      title: Text(s.t('hbt_quote')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(key: const Key('hbt-amount'), controller: _amount, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('hbt_amount')), onChanged: (_) => setState(() {})),
        TextField(controller: _note, maxLength: 1000, decoration: InputDecoration(labelText: s.t('hbt_quoteNote'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('hs_cancel'))),
        FilledButton(
          key: const Key('hbt-quote-send'),
          onPressed: a == null || a < 0 ? null : () => Navigator.pop(context, {'amount_xof': a, if (_note.text.trim().isNotEmpty) 'note': _note.text.trim()}),
          child: Text(s.t('hbt_quote')),
        ),
      ],
    );
  }
}

class _AskDialog extends StatefulWidget {
  const _AskDialog({required this.label});
  final String label;
  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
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
      content: TextField(key: const Key('hbt-ask'), controller: _c, maxLength: 500, autofocus: true, decoration: InputDecoration(labelText: widget.label), onChanged: (_) => setState(() {})),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('hs_cancel'))),
        FilledButton(key: const Key('hbt-ask-send'), onPressed: _c.text.trim().length < 3 ? null : () => Navigator.pop(context, _c.text.trim()), child: Text(s.t('fw_send'))),
      ],
    );
  }
}

class _LinkPicker extends StatefulWidget {
  const _LinkPicker({required this.links});
  final List<Map<String, dynamic>> links;
  @override
  State<_LinkPicker> createState() => _LinkPickerState();
}

class _LinkPickerState extends State<_LinkPicker> {
  final _chosen = <String>{};
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('hbt_install')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.t('hbt_installHelp'), style: Theme.of(context).textTheme.bodySmall),
          for (final l in widget.links)
            CheckboxListTile(
              key: Key('hbt-link-${l['link_id']}'),
              value: _chosen.contains('${l['link_id']}'),
              title: Text('${l['name'] ?? ''}'),
              onChanged: (v) => setState(() => v == true ? _chosen.add('${l['link_id']}') : _chosen.remove('${l['link_id']}')),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('hs_cancel'))),
        FilledButton(key: const Key('hbt-link-send'), onPressed: _chosen.isEmpty ? null : () => Navigator.pop(context, _chosen.toList()), child: Text(s.t('hbt_install'))),
      ],
    );
  }
}

/// Administration : à quel abonné appartient un raccordement sortant (logiciel ou plateforme).
class _LinkOwner extends StatefulWidget {
  const _LinkOwner({required this.owners, required this.onSave});
  final Map<String, String> owners;
  final Future<bool> Function(Map<String, dynamic>) onSave;
  @override
  State<_LinkOwner> createState() => _LinkOwnerState();
}

class _LinkOwnerState extends State<_LinkOwner> {
  List<Map<String, dynamic>>? _links;
  String? _link, _owner;
  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(() async {
      if (!mounted) return;
      final api = AppScope.of(context).api;
      try {
        final r = jsonMap(await api.fn('exchangesBoard', {}));
        final l = jsonList(r['links']).where((l) => ['software', 'platform'].contains(l['kind']) && l['status'] == 'active' && l['outbound_url'] != null).toList();
        if (mounted) setState(() => _links = l);
      } catch (_) {
        if (mounted) setState(() => _links = const []);
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final links = _links;
    if (links == null || links.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('hs_linkTitle'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('hs_linkHelp'), style: Theme.of(context).textTheme.bodySmall),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _link,
            decoration: InputDecoration(labelText: s.t('hs_linkLink')),
            items: [for (final l in links) DropdownMenuItem(value: '${l['id']}', child: Text('${l['name']}'))],
            onChanged: (v) => setState(() => _link = v),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _owner,
            decoration: InputDecoration(labelText: s.t('hs_linkOwner')),
            items: [for (final e in widget.owners.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _owner = v),
          ),
          FilledButton(
            onPressed: _link == null || _owner == null ? null : () => widget.onSave({'link_id': _link, 'owner_id': _owner}),
            child: Text(s.t('hs_linkSave')),
          ),
        ]),
      ),
    );
  }
}
