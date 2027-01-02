// Bourse CORABEILLE, espace de l'équipe dans l'application native (27/12/2026) : mêmes fonctions du serveur que
// /admin/bourse du site. Les onglets et les boutons suivent les droits renvoyés par le serveur (bourseStaffBoard.can) ;
// chaque geste est revérifié par le serveur et la base (rôle, état, deuxième personne).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'bourse.dart' show pickBourseDoc;
import '../theme.dart';

/// Rôles qui voient la tuile « Bourse CORABEILLE » (même liste que le menu du site).
const kBourseStaffRoles = {'admin', 'operations_manager', 'field_technician', 'accountant'};

String _st(S s, String v) => s.has('bo_s_$v') ? s.t('bo_s_$v') : v;
DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v');

/// Un champ du dialogue de saisie.
class _F {
  const _F(this.key, this.label, {this.number = false, this.lines = 1, this.date = false, this.options});
  final String key;
  final String label;
  final bool number;
  final int lines;
  final bool date;
  final Map<String, String>? options;
}

/// Petit formulaire : rend les valeurs saisies (texte), ou null si annulé.
Future<Map<String, String>?> _ask(BuildContext context, String title, List<_F> fields, {Map<String, String> initial = const {}}) =>
    showDialog<Map<String, String>>(context: context, builder: (_) => _AskDialog(title: title, fields: fields, initial: initial));

class _AskDialog extends StatefulWidget {
  const _AskDialog({required this.title, required this.fields, required this.initial});
  final String title;
  final List<_F> fields;
  final Map<String, String> initial;
  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.fields) f.key: TextEditingController(text: widget.initial[f.key] ?? ''),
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
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: f.options != null
                    ? DropdownButtonFormField<String>(
                        isExpanded: true,
                        key: Key('sb-${f.key}'),
                        initialValue: _c[f.key]!.text.isEmpty ? null : _c[f.key]!.text,
                        decoration: InputDecoration(labelText: f.label),
                        items: [for (final e in f.options!.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                        onChanged: (v) => _c[f.key]!.text = v ?? '',
                      )
                    : TextField(
                        key: Key('sb-${f.key}'),
                        controller: _c[f.key],
                        maxLines: f.lines,
                        keyboardType: f.number ? const TextInputType.numberWithOptions(decimal: true) : null,
                        decoration: InputDecoration(labelText: f.label, hintText: f.date ? 'AAAA-MM-JJ' : null),
                      ),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('sb-ok'),
          onPressed: () => Navigator.pop(context, {for (final e in _c.entries) e.key: e.value.text.trim()}),
          child: Text(s.t('bo_save')),
        ),
      ],
    );
  }
}

num? _num(String? v) => v == null || v.isEmpty ? null : num.tryParse(v.replaceAll(',', '.'));

class StaffBourseScreen extends StatefulWidget {
  const StaffBourseScreen({super.key});
  @override
  State<StaffBourseScreen> createState() => _StaffBourseScreenState();
}

class _StaffBourseScreenState extends State<StaffBourseScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  List<Map<String, dynamic>> _techs = const [];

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
      final r = jsonMap(await api.fn('bourseStaffBoard', {}));
      if (jsonMap(r['can'])['ops'] == true && _techs.isEmpty) {
        try {
          _techs = jsonList(await api.fn('bourseTechnicians', {}));
        } catch (_) {}
      }
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String name, Map<String, dynamic> data) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(name, data);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('bo_saved'))));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  Future<void> _withRef(String name, Map<String, dynamic> data) async {
    final s = S.of(context);
    final v = await _ask(context, s.t('bx_ref'), [_F('ref', s.t('bx_ref'))]);
    if (v == null || (v['ref'] ?? '').length < 3) return;
    await _act(name, {...data, 'ref': v['ref']});
  }

  // ── Espaces ──
  Widget _spaces(S s, Map<String, dynamic> d, Map<String, dynamic> can) {
    final list = jsonList(d['spaces']);
    if (list.isEmpty) return EmptyState(s.t('bo_noSpace'), icon: Icons.landscape_outlined);
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final x in list)
        Card(
          key: Key('sb-space-${x['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${x['title']}', style: Theme.of(context).textTheme.titleMedium),
              Text([
                '${x['city'] ?? ''}',
                '${x['address'] ?? ''}',
                '${x['owner_name'] ?? '—'}',
                _st(s, '${x['status']}'),
                if (x['owner_verified'] == true) s.t('bo_verified'),
              ].where((e) => e.isNotEmpty).join(' · ')),
              if ('${x['visit_report'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${x['visit_report']}')),
              Wrap(spacing: 8, children: [
                if (can['ops'] == true && x['owner_verified'] != true)
                  TextButton(
                    key: Key('sb-verify-${x['id']}'),
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_verify'), [_F('note', s.t('bx_verifyNote'))]);
                      if (v != null && (v['note'] ?? '').length >= 3) await _act('bourseVerifyIdentity', {'user_id': x['owner_id'], 'method': 'manual', 'note': v['note']});
                    },
                    child: Text(s.t('bx_verify')),
                  ),
                if (can['ops'] == true && ['proposed', 'visit_planned'].contains(x['status']))
                  TextButton(
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_planVisit'), [
                        _F('tech', s.t('bx_technician'), options: {for (final t in _techs) '${t['id']}': '${t['name']}'}),
                        _F('at', s.t('bx_visitAt'), date: true),
                      ]);
                      final at = DateTime.tryParse(v?['at'] ?? '');
                      if (v != null && (v['tech'] ?? '').isNotEmpty && at != null) {
                        await _act('bourseSpacePlanVisit', {'id': x['id'], 'technician_id': v['tech'], 'at': at.toUtc().toIso8601String()});
                      }
                    },
                    child: Text(s.t('bx_planVisit')),
                  ),
                if (can['field'] == true && ['visit_planned', 'visited'].contains(x['status']))
                  TextButton(
                    key: Key('sb-report-${x['id']}'),
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_report'), [_F('report', s.t('bx_reportText'), lines: 5), _F('hives', s.t('bx_hives'), number: true)]);
                      final hives = int.tryParse(v?['hives'] ?? '');
                      if (v == null || (v['report'] ?? '').length < 20 || hives == null || !mounted) return;
                      final photos = <String>[];
                      final p = await pickBourseDoc(context);
                      if (p != null) photos.add(p);
                      await _act('bourseSpaceVisitReport', {'id': x['id'], 'report': v['report'], 'photos': photos, 'hives': hives});
                    },
                    child: Text(s.t('bx_report')),
                  ),
                if (can['ops'] == true && x['status'] == 'visited')
                  FilledButton(onPressed: () => _act('bourseSpaceDecide', {'id': x['id'], 'decision': 'validated'}), child: Text(s.t('bx_validate'))),
                if (can['ops'] == true && ['proposed', 'visit_planned', 'visited'].contains(x['status']))
                  TextButton(
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_refuse'), [_F('note', s.t('bx_note'))]);
                      if (v != null && (v['note'] ?? '').length >= 5) await _act('bourseSpaceDecide', {'id': x['id'], 'decision': 'refused', 'note': v['note']});
                    },
                    child: Text(s.t('bx_refuse')),
                  ),
                if (can['admin'] == true && x['status'] == 'validated')
                  FilledButton(
                    key: Key('sb-contract-${x['id']}'),
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_contract'), [
                        _F('hives_max', s.t('bx_hivesMax'), number: true),
                        _F('starts_on', s.t('bx_startsOn'), date: true),
                        _F('ends_on', s.t('bx_endsOn'), date: true),
                        _F('harvest_pct', s.t('bx_harvestPct'), number: true),
                        _F('payout_choice', s.t('bo_payout'), options: {'products': s.t('bo_products'), 'money': s.t('bo_money')}),
                        _F('reference_price_kg', s.t('bx_refPrice'), number: true),
                        _F('terms', s.t('bx_terms'), lines: 3),
                      ], initial: {'payout_choice': '${x['payout_choice'] ?? 'products'}'});
                      if (v == null) return;
                      await _act('bourseContractCreate', {
                        'space_id': x['id'],
                        'hives_max': int.tryParse(v['hives_max'] ?? ''),
                        'starts_on': v['starts_on'],
                        'ends_on': v['ends_on'],
                        'harvest_pct': _num(v['harvest_pct']),
                        'payout_choice': v['payout_choice'],
                        if (v['payout_choice'] == 'money') 'reference_price_kg': _num(v['reference_price_kg']),
                        if ((v['terms'] ?? '').isNotEmpty) 'terms': v['terms'],
                      });
                    },
                    child: Text(s.t('bx_contract')),
                  ),
              ]),
            ]),
          ),
        ),
    ]);
  }

  // ── Contrats et récoltes ──
  Widget _contracts(S s, Map<String, dynamic> d, Map<String, dynamic> can) {
    final list = jsonList(d['contracts']);
    final spaceOf = {for (final x in jsonList(d['spaces'])) '${x['id']}': x};
    final shares = jsonList(d['shares']);
    if (list.isEmpty) return EmptyState(s.t('bo_noContract'), icon: Icons.handshake_outlined);
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final c in list)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${spaceOf['${c['space_id']}']?['title'] ?? '—'}', style: Theme.of(context).textTheme.titleMedium),
              Text([
                s.t('bo_contractLine', {'h': '${c['hives_max']}', 'p': '${c['harvest_pct']}'}),
                '${dateTime(context, _date(c['starts_on']), time: false)} → ${dateTime(context, _date(c['ends_on']), time: false)}',
                _st(s, '${c['status']}'),
              ].join(' · ')),
              Wrap(spacing: 8, children: [
                if (can['admin'] == true && c['status'] == 'sent' && c['owner_signed_at'] != null)
                  FilledButton(onPressed: () => _act('bourseContractCorabSign', {'id': c['id']}), child: Text(s.t('bx_corabSign'))),
                if (can['field'] == true && c['status'] == 'signed')
                  TextButton(
                    key: Key('sb-harvest-${c['id']}'),
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_harvest'), [_F('on', s.t('bx_harvestOn'), date: true), _F('kg', s.t('bx_harvestKg'), number: true)]);
                      final kg = _num(v?['kg']);
                      if (v == null || kg == null || kg <= 0 || (v['on'] ?? '').isEmpty || !mounted) return;
                      final proof = await pickBourseDoc(context);
                      if (proof == null) return;
                      await _act('bourseHarvestRecord', {'contract_id': c['id'], 'on': v['on'], 'kg': kg, 'proof': [proof]});
                    },
                    child: Text(s.t('bx_harvest')),
                  ),
                if (can['admin'] == true && ['sent', 'signed'].contains(c['status']))
                  TextButton(
                    onPressed: () async {
                      final v = await _ask(context, s.t('bx_end'), [_F('note', s.t('bx_note'))]);
                      if (v == null || (v['note'] ?? '').length < 5) return;
                      final ended = (_date(c['ends_on']) ?? DateTime(2100)).isBefore(DateTime.now());
                      await _act('bourseContractEnd', {'id': c['id'], 'status': ended ? 'ended' : 'terminated', 'note': v['note']});
                    },
                    child: Text(s.t('bx_end')),
                  ),
              ]),
              for (final x in shares.where((x) => x['contract_id'] == c['id']))
                CompactTile(
                  icon: Icons.scale_outlined,
                  title: s.t('bo_shareKg', {'kg': '${x['share_kg']}'}),
                  subtitle: [x['payout_choice'] == 'money' ? fcfa(context, asInt(x['amount_xof'])) : s.t('bo_products'), _st(s, '${x['status']}')].join(' · '),
                  trailing: can['accountant'] != true
                      ? null
                      : x['status'] == 'computed'
                      ? TextButton(onPressed: () => _act('bourseShareSet', {'id': x['id'], 'status': 'validated'}), child: Text(s.t('bx_validate')))
                      : x['status'] == 'validated'
                      ? TextButton(onPressed: () => _withRef('bourseShareSet', {'id': x['id'], 'status': 'paid'}), child: Text(s.t('bx_paid')))
                      : null,
                ),
            ]),
          ),
        ),
    ]);
  }

  // ── Offres ──
  static const _numFields = [
    'total_parts', 'part_price_xof', 'duration_months', 'investor_profit_pct', 'entry_fee_pct', 'guarantee_entry_pct',
    'guarantee_profit_pct', 'partner_commission_pct', 'resale_band_pct', 'max_parts_per_person', 'fiscal_period_months',
  ];

  Future<void> _editOffer(S s, Map<String, dynamic>? o) async {
    final v = await _ask(
      context,
      s.t(o == null ? 'bx_newOffer' : 'bo_save'),
      [
        _F('kind', s.t('bx_f_kind'), options: {for (final k in ['hive', 'apiary_share', 'apiary', 'green_project']) k: s.t('bo_k_$k')}),
        _F('title', s.t('bx_f_title')),
        _F('description', s.t('bx_f_description'), lines: 3),
        _F('apiary_id', s.t('bx_f_apiary')),
        _F('hive_refs', s.t('bx_f_hives')),
        for (final k in _numFields) _F(k, s.t('bx_f_$k'), number: true),
        _F('starts_on', s.t('bo_f_starts'), date: true),
        _F('subscribe_until', s.t('bo_f_until'), date: true),
        _F('resale_mode', s.t('bo_f_resale'), options: {'banded': s.t('bo_resaleBanded', {'p': '…'}), 'free': s.t('bo_resaleFree')}),
        _F('info_sheet', s.t('bo_infoSheet'), lines: 8),
      ],
      initial: {
        if (o != null)
          for (final e in o.entries)
            if (e.value != null && e.value is! List && e.value is! Map) e.key: '${e.value}',
        if (o != null) 'hive_refs': [for (final h in (o['hive_refs'] as List? ?? const [])) '$h'].join(', '),
        if (o == null) 'kind': 'apiary_share',
      },
    );
    if (v == null || (v['title'] ?? '').length < 3) return;
    await _act('bourseOfferSave', {
      if (o != null) 'id': o['id'],
      'kind': v['kind'],
      'title': v['title'],
      'description': v['description'],
      'info_sheet': v['info_sheet'],
      'apiary_id': (v['apiary_id'] ?? '').isEmpty ? null : v['apiary_id'],
      'hive_refs': [for (final h in (v['hive_refs'] ?? '').split(',')) if (h.trim().isNotEmpty) h.trim()],
      'resale_mode': (v['resale_mode'] ?? '').isEmpty ? null : v['resale_mode'],
      'photos': o?['photos'] ?? const [],
      for (final k in _numFields) k: _num(v[k]),
      'starts_on': (v['starts_on'] ?? '').isEmpty ? null : v['starts_on'],
      'subscribe_until': (v['subscribe_until'] ?? '').isEmpty ? null : v['subscribe_until'],
    });
  }

  Widget _offers(S s, Map<String, dynamic> d, Map<String, dynamic> can) {
    final list = jsonList(d['offers']);
    Future<void> go(Map<String, dynamic> o, String st) async {
      if (st == 'cancelled') {
        final v = await _ask(context, s.t('bx_cancelOffer'), [_F('note', s.t('bx_note'))]);
        if (v == null || (v['note'] ?? '').length < 5) return;
        await _act('bourseOfferStatus', {'id': o['id'], 'status': st, 'note': v['note']});
      } else {
        await _act('bourseOfferStatus', {'id': o['id'], 'status': st});
      }
    }

    return ListView(padding: const EdgeInsets.all(12), children: [
      if (can['admin'] == true)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(key: const Key('sb-new-offer'), icon: const Icon(Icons.add), label: Text(s.t('bx_newOffer')), onPressed: () => _editOffer(s, null)),
        ),
      if (list.isEmpty) EmptyState(s.t('bo_noOffer'), icon: Icons.hive_outlined),
      for (final o in list)
        Card(
          key: Key('sb-offer-${o['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${o['title']}', style: Theme.of(context).textTheme.titleMedium),
              Text('${s.t('bo_k_${o['kind']}')} · ${_st(s, '${o['status']}')}'),
              if ((o['missing'] as List? ?? const []).isNotEmpty && ['draft', 'review'].contains(o['status']))
                Text(
                  s.t('bx_missing', {'l': [for (final m in o['missing'] as List) s.has('bx_f_$m') ? s.t('bx_f_$m') : '$m'].join(', ')}),
                  style: TextStyle(color: Status.warning(context)),
                ),
              if (can['admin'] == true)
                Wrap(spacing: 8, children: [
                  if (['draft', 'review'].contains(o['status'])) TextButton(onPressed: () => _editOffer(s, o), child: Text(s.t('bo_save'))),
                  if (o['status'] == 'draft') TextButton(onPressed: () => go(o, 'review'), child: Text(s.t('bx_toReview'))),
                  if (o['status'] == 'review') TextButton(onPressed: () => go(o, 'draft'), child: Text(s.t('bx_toDraft'))),
                  if (o['status'] == 'review')
                    FilledButton(
                      key: Key('sb-publish-${o['id']}'),
                      onPressed: (o['missing'] as List? ?? const []).isEmpty ? () => go(o, 'published') : null,
                      child: Text(s.t('bx_publish')),
                    ),
                  if (o['status'] == 'filled') FilledButton(onPressed: () => go(o, 'running'), child: Text(s.t('bx_start'))),
                  if (o['status'] == 'running') TextButton(onPressed: () => go(o, 'ended'), child: Text(s.t('bx_endOffer'))),
                  if (['draft', 'review', 'published', 'filled'].contains(o['status']))
                    TextButton(onPressed: () => go(o, 'cancelled'), child: Text(s.t('bx_cancelOffer'))),
                ]),
            ]),
          ),
        ),
    ]);
  }

  // ── Argent ──
  Widget _money(S s, Map<String, dynamic> d, Map<String, dynamic> can) {
    final offerOf = {for (final o in jsonList(d['offers'])) '${o['id']}': o};
    final acc = can['accountant'] == true;
    final due = jsonList(d['subscriptions']).where((x) => x['status'] == 'refund_due').toList();
    final lines = jsonList(d['lines']);
    final trades = jsonList(d['trades']);
    final running = jsonList(d['offers']).where((o) => ['running', 'ended'].contains(o['status'])).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      SectionTitle(s.t('bx_toPay')),
      if (due.isEmpty && lines.isEmpty && trades.isEmpty) EmptyState(s.t('bx_nothingToPay'), icon: Icons.check_circle_outline),
      for (final x in due)
        CompactTile(
          icon: Icons.undo,
          title: s.t('bx_refundSub', {'n': '${x['user_name'] ?? '—'}', 'a': fcfa(context, asInt(x['amount_xof']) + asInt(x['fee_xof']))}),
          subtitle: '${offerOf['${x['offer_id']}']?['title'] ?? ''}',
          trailing: acc ? TextButton(onPressed: () => _withRef('bourseSubscriptionRefunded', {'id': x['id']}), child: Text(s.t('bx_paid'))) : null,
        ),
      for (final l in lines)
        CompactTile(
          icon: Icons.payments_outlined,
          title: s.t('bx_lineToPay', {'n': '${l['user_name'] ?? '—'}', 'a': fcfa(context, asInt(l['amount_xof'])), 'd': '${l['days_held']}'}),
          subtitle: l['payout_choice'] == 'money' ? s.t('bo_money') : s.t('bo_products'),
          trailing: acc && l['user_id'] != d['me'] ? TextButton(onPressed: () => _withRef('bourseLinePaid', {'id': l['id']}), child: Text(s.t('bx_paid'))) : null,
        ),
      for (final x in trades)
        CompactTile(
          icon: Icons.swap_horiz,
          title: x['status'] == 'settled'
              ? s.t('bx_sellerToPay', {'n': '${x['seller_name'] ?? '—'}', 'a': fcfa(context, asInt(x['price_xof']))})
              : s.t('bx_buyerToRefund', {'n': '${x['buyer_name'] ?? '—'}', 'a': fcfa(context, asInt(x['price_xof']) + asInt(x['fee_xof']))}),
          subtitle: '${offerOf['${x['offer_id']}']?['title'] ?? ''}',
          trailing: acc
              ? TextButton(
                  onPressed: () => _withRef('bourseTradePayout', {'id': x['id'], 'kind': x['status'] == 'settled' ? 'seller' : 'refund'}),
                  child: Text(s.t('bx_paid')),
                )
              : null,
        ),
      if (acc && running.isNotEmpty) ...[
        SectionTitle(s.t('bx_compute')),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            key: const Key('sb-compute'),
            onPressed: () async {
              final v = await _ask(context, s.t('bx_compute'), [
                _F('offer', s.t('bo_offer'), options: {for (final o in running) '${o['id']}': '${o['title']}'}),
                _F('start', s.t('bx_periodStart'), date: true),
                _F('end', s.t('bx_periodEnd'), date: true),
                _F('revenues', s.t('bx_revenues'), number: true),
                _F('direct_costs', s.t('bx_directCosts'), number: true),
                _F('shared_costs', s.t('bx_sharedCosts'), number: true),
                _F('host_share', s.t('bx_hostShare'), number: true),
              ]);
              if (v == null || (v['offer'] ?? '').isEmpty) return;
              final b = {for (final k in ['revenues', 'direct_costs', 'shared_costs', 'host_share']) k: int.tryParse(v[k] ?? '')};
              if (b.values.any((x) => x == null)) return;
              await _act('bourseDistributionCompute', {'offer_id': v['offer'], 'start': v['start'], 'end': v['end'], 'basis': b});
            },
            child: Text(s.t('bx_compute')),
          ),
        ),
      ],
      SectionTitle(s.t('bo_dividends')),
      for (final x in jsonList(d['distributions']))
        CompactTile(
          icon: Icons.calculate_outlined,
          title: '${offerOf['${x['offer_id']}']?['title'] ?? ''} · ${fcfa(context, asInt(x['net_profit']))}',
          subtitle: '${dateTime(context, _date(x['period_start']), time: false)} → ${dateTime(context, _date(x['period_end']), time: false)} · ${_st(s, '${x['status']}')}',
          trailing: acc && x['status'] == 'computed'
              ? PopupMenuButton<String>(
                  onSelected: (v) => _act('bourseDistributionSet', {'id': x['id'], 'status': v}),
                  itemBuilder: (_) => [
                    if (x['computed_by'] != d['me']) PopupMenuItem(value: 'validated', child: Text(s.t('bx_validate'))),
                    PopupMenuItem(value: 'cancelled', child: Text(s.t('cancel'))),
                  ],
                )
              : null,
        ),
    ]);
  }

  // ── Sinistres ──
  Widget _claims(S s, Map<String, dynamic> d, Map<String, dynamic> can) {
    final targets = {
      for (final o in jsonList(d['offers']).where((o) => ['running', 'filled'].contains(o['status']))) 'o:${o['id']}': '${o['title']}',
      for (final c in jsonList(d['contracts']).where((c) => c['status'] == 'signed')) 'c:${c['id']}': s.t('bo_contracts'),
    };
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text(s.t('bx_guarantee', {'a': fcfa(context, asInt(d['guarantee']))})),
      Wrap(spacing: 8, children: [
        if (can['field'] == true && targets.isNotEmpty)
          OutlinedButton(
            key: const Key('sb-declare'),
            onPressed: () async {
              final v = await _ask(context, s.t('bx_declare'), [
                _F('target', s.t('bo_offer'), options: targets),
                _F('kind', s.t('bx_f_kind'), options: {for (final k in ['colony_death', 'theft', 'destruction']) k: s.t('bx_c_$k')}),
                _F('hive', s.t('bx_f_hives')),
                _F('description', s.t('bx_claimDesc'), lines: 3),
              ], initial: {'kind': 'colony_death'});
              if (v == null || (v['target'] ?? '').isEmpty || (v['description'] ?? '').length < 10 || !mounted) return;
              final proof = await pickBourseDoc(context);
              if (proof == null) return;
              final t = v['target']!.split(':');
              await _act('bourseClaimDeclare', {
                if (t[0] == 'o') 'offer_id': t[1] else 'contract_id': t[1],
                'kind': v['kind'],
                'description': v['description'],
                'proof': [proof],
                if ((v['hive'] ?? '').isNotEmpty) 'hive_ref': v['hive'],
              });
            },
            child: Text(s.t('bx_declare')),
          ),
        if (can['accountant'] == true) TextButton(onPressed: () => _act('bourseClaimsSettle', {}), child: Text(s.t('bx_settle'))),
      ]),
      for (final c in jsonList(d['claims']))
        CompactTile(
          icon: Icons.report_outlined,
          title: '${s.t('bx_c_${c['kind']}')} · ${_st(s, '${c['status']}')}',
          subtitle: '${c['description']}',
          trailing: can['accountant'] == true && c['status'] == 'declared' && c['declared_by'] != d['me']
              ? PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'refused') return _act('bourseClaimDecide', {'id': c['id'], 'decision': 'refused'});
                    final r = await _ask(context, s.t('bx_approve'), [_F('cost', s.t('bx_cost'), number: true)]);
                    final cost = int.tryParse(r?['cost'] ?? '');
                    if (cost != null && cost > 0) await _act('bourseClaimDecide', {'id': c['id'], 'decision': 'approved', 'cost_xof': cost});
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'approved', child: Text(s.t('bx_approve'))),
                    PopupMenuItem(value: 'refused', child: Text(s.t('bx_refuse'))),
                  ],
                )
              : null,
        ),
    ]);
  }

  // ── Réglages ──
  Widget _settings(S s, Map<String, dynamic> d) {
    final st = jsonMap(d['settings']);
    const nums = ['max_parts_per_person', 'resale_fee_pct', 'resale_fee_guarantee_pct', 'holder_price_discount_pct'];
    return ListView(padding: const EdgeInsets.all(12), children: [
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(s.t('bx_legalWarning')))),
      for (final k in ['spaces_open', 'subscriptions_open', 'money_dividends_open', 'resale_open', 'foreign_open'])
        SwitchListTile(
          key: Key('sb-sw-$k'),
          title: Text(s.t('bx_sw_$k')),
          value: st[k] == true,
          onChanged: (v) => _act('bourseSettingsSave', {k: v}),
        ),
      for (final k in nums)
        CompactTile(
          icon: Icons.tune,
          title: s.t('bx_n_$k'),
          subtitle: st[k] == null ? s.t('bx_empty') : '${st[k]}',
          onTap: () async {
            final v = await _ask(context, s.t('bx_n_$k'), [_F(k, s.t('bx_n_$k'), number: true)], initial: {k: st[k] == null ? '' : '${st[k]}'});
            if (v != null) await _act('bourseSettingsSave', {k: _num(v[k])});
          },
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (_error != null) return Scaffold(appBar: AppBar(title: Text(s.t('bx_title'))), body: Center(child: ErrorState(_error!, onRetry: _load)));
    if (d == null) return Scaffold(appBar: AppBar(title: Text(s.t('bx_title'))), body: const Center(child: CircularProgressIndicator()));
    final can = jsonMap(d['can']);
    final tabs = <(String, Widget)>[
      ('spaces', _spaces(s, d, can)),
      ('contracts', _contracts(s, d, can)),
      ('offers', _offers(s, d, can)),
      if (can['accountant'] == true || can['admin'] == true) ('money', _money(s, d, can)),
      ('claims', _claims(s, d, can)),
      if (can['admin'] == true) ('settings', _settings(s, d)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('bx_title')),
          bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(key: Key('sb-tab-${t.$1}'), text: s.t('bx_tab_${t.$1}'))]),
        ),
        body: RefreshIndicator(onRefresh: _load, child: TabBarView(children: [for (final t in tabs) t.$2])),
      ),
    );
  }
}
