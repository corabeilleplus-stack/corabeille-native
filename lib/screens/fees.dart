// Frais de CORABEILLE (0180), mêmes fonctions du serveur que le site (src/components/producers/
// Fees.jsx) : le producteur voit ses frais, les frais qui le concernent et choisit une campagne
// avec le code reçu sur son téléphone ; l'administration tient le catalogue, pose un frais avec
// motif et annule avec motif. Le serveur vérifie le rôle à chaque appel.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';
import 'account_screen.dart' show askCode;
import 'producer_fiscal.dart' show fiscalErr;

const kFeeKinds = ['platform', 'subscription', 'campaign', 'logistics', 'other'];
const kFeeTriggers = ['sale', 'period', 'subscribe', 'manual'];
const kFeeCats = ['ruche', 'agricole', 'transforme', 'intrants'];

/// Comment le frais se calcule, en clair.
String feeRule(BuildContext context, Map<String, dynamic> f) {
  final s = S.of(context);
  final vat = num.tryParse('${f['vat_pct'] ?? ''}') ?? 0;
  return [
    f['calc'] == 'fixed'
        ? fcfa(context, (f['amount_xof'] as num?)?.toInt())
        : s.t('pfe_percentOf', {'p': '${f['pct']}', 'b': s.t('pfe_base_${f['base'] ?? 'ht'}')}),
    if (f['trigger'] == 'period' && f['period'] != null) s.t('pfe_per_${f['period']}'),
    if (vat > 0) s.t('pfe_vat', {'p': '$vat'}),
    s.t('pfe_tr_${f['trigger']}'),
  ].join(' · ');
}

/// Charge utile d'un frais (champs inutiles retirés selon le calcul et le moment).
Map<String, dynamic> feePayload(Map<String, dynamic> f) {
  num? n(Object? v) => num.tryParse('${v ?? ''}'.trim().replaceAll(',', '.'));
  final out = <String, dynamic>{
    'id': ?f['id'],
    'code': '${f['code'] ?? ''}'.trim().toLowerCase(),
    'label': '${f['label'] ?? ''}'.trim(),
    'kind': f['kind'],
    'trigger': f['trigger'],
    'calc': f['calc'],
    'active': f['active'] == true,
  };
  if (f['calc'] == 'fixed') {
    out['amount_xof'] = n(f['amount_xof'])?.toInt();
  } else {
    out['pct'] = n(f['pct']);
    out['base'] = f['base'] ?? 'ht';
  }
  if (f['trigger'] == 'period') out['period'] = f['period'] ?? 'month';
  final vat = n(f['vat_pct']);
  if (vat != null) out['vat_pct'] = vat;
  out['categories'] = [for (final c in (f['categories'] as List? ?? const [])) '$c'];
  final d = '${f['description'] ?? ''}'.trim();
  if (d.isNotEmpty) out['description'] = d;
  return out;
}

Widget _feeTile(BuildContext context, Map<String, dynamic> fee, {String? who, Widget? action}) {
  final s = S.of(context);
  final vat = (fee['vat_xof'] as num?)?.toInt() ?? 0;
  final total = fcfa(context, (fee['total_xof'] as num?)?.toInt());
  return Card(
    key: Key('fee-${fee['id']}'),
    child: ListTile(
      title: Text(who == null ? '${fee['label']}' : '${fee['label']} — $who'),
      subtitle: Text([
        dateTime(context, DateTime.tryParse('${fee['created_at']}'), time: false),
        if ('${fee['reference'] ?? ''}'.isNotEmpty) '${fee['reference']}',
        if ('${fee['note'] ?? ''}'.isNotEmpty) '${fee['note']}',
        if ('${fee['cancel_reason'] ?? ''}'.isNotEmpty) s.t('pfe_reason', {'r': '${fee['cancel_reason']}'}),
        s.t('pfe_st_${fee['status']}'),
      ].join(' · ')),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(vat > 0 ? s.t('pfe_total', {'a': total, 'v': fcfa(context, vat)}) : total, style: const TextStyle(fontWeight: FontWeight.w600)),
        ?action,
      ]),
    ),
  );
}

// ─────────────────────────── Producteur ───────────────────────────

class ProducerFeesSection extends StatefulWidget {
  const ProducerFeesSection({super.key});
  @override
  State<ProducerFeesSection> createState() => _ProducerFeesSectionState();
}

class _ProducerFeesSectionState extends State<ProducerFeesSection> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('feeMine'));
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _choose(Map<String, dynamic> f) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final ticket = await askCode(context, purpose: 'producer', intro: s.t('fx_codeHint'));
    if (ticket == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await api.fn('feeSubscribe', {'ticket': ticket, 'fee_type_id': f['id']});
      messenger.showSnackBar(SnackBar(content: Text(s.t('pfe_chosen'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return _error != null ? ErrorState(_error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    final rates = jsonList(d['rates']);
    final campaigns = jsonList(d['campaigns']);
    final fees = jsonList(d['fees']);
    return Column(
      key: const Key('fe-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(s.t('pfe_title')),
        Text(s.t('pfe_intro')),
        if (rates.isNotEmpty) ...[
          SectionTitle(s.t('pfe_applied')),
          for (final f in rates) Text('${f['label']} : ${feeRule(context, f)}'),
        ],
        SectionTitle(s.t('pfe_campaigns')),
        if (campaigns.isEmpty) Text(s.t('pfe_noCampaign')),
        for (final f in campaigns)
          Card(
            child: ListTile(
              leading: const Icon(Icons.campaign_outlined),
              title: Text('${f['label']}'),
              subtitle: Text([feeRule(context, f), if ('${f['description'] ?? ''}'.isNotEmpty) '${f['description']}'].join('\n')),
              trailing: FilledButton.tonal(
                key: Key('fe-choose-${f['id']}'),
                onPressed: _busy ? null : () => _choose(f),
                child: Text(s.t('pfe_choose')),
              ),
            ),
          ),
        SectionTitle(s.t('pfe_mine')),
        if (fees.isEmpty) Text(s.t('pfe_none')),
        for (final f in fees) _feeTile(context, f),
      ],
    );
  }
}

// ─────────────────────────── Administration ───────────────────────────

class FeesAdminSection extends StatefulWidget {
  const FeesAdminSection({super.key});
  @override
  State<FeesAdminSection> createState() => _FeesAdminSectionState();
}

class _FeesAdminSectionState extends State<FeesAdminSection> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('feeBoard'));
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit(Map<String, dynamic>? f) async {
    final done = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _FeeFormSheet(initial: f));
    if (done == true && mounted) await _load();
  }

  Future<void> _charge() async {
    final d = _d!;
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ChargeSheet(types: jsonList(d['types']), producers: jsonList(d['producers'])),
    );
    if (done == true && mounted) await _load();
  }

  Future<void> _cancel(Map<String, dynamic> fee) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('pfe_cancel'), label: s.t('pfe_cancelPrompt'), keyPrefix: 'fe-cancel'),
    );
    if (reason == null || reason.trim().length < 10 || !mounted) return;
    try {
      await api.fn('feeCancel', {'fee_id': fee['id'], 'reason': reason.trim()});
      messenger.showSnackBar(SnackBar(content: Text(s.t('pfe_cancelled'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return _error != null ? ErrorState(_error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    final types = jsonList(d['types']);
    final fees = jsonList(d['fees']);
    final names = {for (final p in jsonList(d['producers'])) '${p['user_id']}': '${p['display_name'] ?? p['farm_name'] ?? '—'}'};
    final chargeable = types.any((x) => x['active'] == true && (x['trigger'] == 'manual' || x['trigger'] == 'subscribe'));
    return Column(
      key: const Key('fe-admin'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          s.t('pfe_catalog'),
          trailing: TextButton.icon(key: const Key('fe-new'), onPressed: () => _edit(null), icon: const Icon(Icons.add), label: Text(s.t('pfe_newFee'))),
        ),
        Text(s.t('pfe_catalogHint')),
        ListGroup(children: [
          for (final f in types)
            CompactTile(
              key: Key('fe-type-${f['code']}'),
              icon: f['active'] == true ? Icons.toggle_on_outlined : Icons.toggle_off_outlined,
              title: '${f['label']} · ${f['code']}',
              subtitle: [feeRule(context, f), if (f['active'] != true) s.t('pfe_inactive')].join(' · '),
              onTap: () => _edit(f),
            ),
        ]),
        SectionTitle(
          s.t('pfe_register'),
          trailing: chargeable
              ? TextButton.icon(key: const Key('fe-charge'), onPressed: _charge, icon: const Icon(Icons.add_card), label: Text(s.t('pfe_charge')))
              : null,
        ),
        if (fees.isEmpty) Text(s.t('pfe_none')),
        for (final f in fees)
          _feeTile(
            context,
            f,
            who: names['${f['producer_id']}'] ?? '—',
            action: f['status'] == 'due'
                ? TextButton(key: Key('fe-cancel-${f['id']}'), onPressed: () => _cancel(f), child: Text(s.t('pfe_cancel')))
                : null,
          ),
      ],
    );
  }
}

class _FeeFormSheet extends StatefulWidget {
  const _FeeFormSheet({this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<_FeeFormSheet> createState() => _FeeFormSheetState();
}

class _FeeFormSheetState extends State<_FeeFormSheet> {
  late final Map<String, dynamic> _f = {
    'kind': 'platform',
    'trigger': 'manual',
    'calc': 'fixed',
    'base': 'ht',
    'period': 'month',
    'active': false,
    'categories': <String>[],
    ...?widget.initial,
  };
  late final _c = {
    for (final k in ['code', 'label', 'amount_xof', 'pct', 'vat_pct', 'description'])
      k: TextEditingController(text: '${widget.initial?[k] ?? ''}'),
  };
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    for (final e in _c.entries) {
      _f[e.key] = e.value.text;
    }
    setState(() => _busy = true);
    try {
      await api.fn('feeTypeSave', feePayload(_f));
      messenger.showSnackBar(SnackBar(content: Text(s.t('pfe_saved'))));
      nav.pop(true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final editing = widget.initial?['id'] != null;
    final cats = [for (final c in (_f['categories'] as List? ?? const [])) '$c'];
    Widget text(String k, String label, {TextInputType? type, bool enabled = true}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(key: Key('fe-f-$k'), controller: _c[k], enabled: enabled, keyboardType: type, decoration: InputDecoration(labelText: s.t(label))),
    );
    Widget pick(String k, String label, List<(String, String)> items) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        isExpanded: true,
        key: Key('fe-f-$k'),
        initialValue: '${_f[k]}',
        decoration: InputDecoration(labelText: s.t(label)),
        items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l))],
        onChanged: (v) => setState(() {
          _f[k] = v;
          if (k == 'trigger' && v != 'sale' && v != 'manual') _f['calc'] = 'fixed';
        }),
      ),
    );
    final percentOk = _f['trigger'] == 'sale' || _f['trigger'] == 'manual';
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(editing ? s.t('pfe_edit') : s.t('pfe_newFee'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          text('code', 'pfe_code', enabled: !editing),
          text('label', 'pfe_label'),
          pick('kind', 'pfe_kind', [for (final k in kFeeKinds) (k, s.t('pfe_k_$k'))]),
          pick('trigger', 'pfe_trigger', [for (final k in kFeeTriggers) (k, s.t('pfe_tr_$k'))]),
          if (percentOk) pick('calc', 'pfe_calc', [('fixed', s.t('pfe_fixed')), ('percent', s.t('pfe_percent'))]),
          if (_f['calc'] == 'fixed') text('amount_xof', 'pfe_amount', type: TextInputType.number),
          if (_f['calc'] == 'percent') ...[
            text('pct', 'pfe_pct', type: const TextInputType.numberWithOptions(decimal: true)),
            pick('base', 'pfe_baseLabel', [('ht', 'HT'), ('ttc', 'TTC')]),
          ],
          if (_f['trigger'] == 'period') pick('period', 'pfe_period', [('month', s.t('pfe_per_month')), ('year', s.t('pfe_per_year'))]),
          text('vat_pct', 'pfe_vatField', type: const TextInputType.numberWithOptions(decimal: true)),
          Text(s.t('pfe_cats')),
          Wrap(spacing: 6, children: [
            for (final c in kFeeCats)
              FilterChip(
                label: Text(s.t('pfe_cat_$c')),
                selected: cats.contains(c),
                onSelected: (on) => setState(() => _f['categories'] = on ? [...cats, c] : cats.where((x) => x != c).toList()),
              ),
          ]),
          text('description', 'pfe_description'),
          SwitchListTile(
            key: const Key('fe-f-active'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('pfe_active')),
            value: _f['active'] == true,
            onChanged: (v) => setState(() => _f['active'] = v),
          ),
          FilledButton(key: const Key('fe-f-save'), onPressed: _busy ? null : _save, child: Text(s.t('pfe_save'))),
        ]),
      ),
    );
  }
}

class _ChargeSheet extends StatefulWidget {
  const _ChargeSheet({required this.types, required this.producers});
  final List<Map<String, dynamic>> types;
  final List<Map<String, dynamic>> producers;
  @override
  State<_ChargeSheet> createState() => _ChargeSheetState();
}

class _ChargeSheetState extends State<_ChargeSheet> {
  late final _types = widget.types.where((x) => x['active'] == true && (x['trigger'] == 'manual' || x['trigger'] == 'subscribe')).toList();
  late String? _producer = widget.producers.isEmpty ? null : '${widget.producers.first['user_id']}';
  late String? _type = _types.isEmpty ? null : '${_types.first['id']}';
  final _base = TextEditingController();
  final _note = TextEditingController();
  final _ref = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _base.dispose();
    _note.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final type = _types.firstWhere((x) => '${x['id']}' == _type);
    setState(() => _busy = true);
    try {
      await api.fn('feeCharge', {
        'producer_id': _producer,
        'fee_type_id': _type,
        'note': _note.text.trim(),
        if (type['calc'] == 'percent') 'base_xof': int.tryParse(_base.text.trim()) ?? 0,
        if (_ref.text.trim().isNotEmpty) 'reference': _ref.text.trim(),
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('pfe_charged'))));
      nav.pop(true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final type = _types.where((x) => '${x['id']}' == _type).firstOrNull;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('pfe_charge'), style: Theme.of(context).textTheme.titleMedium),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('fe-c-producer'),
            initialValue: _producer,
            decoration: InputDecoration(labelText: s.t('pfe_producer')),
            items: [for (final p in widget.producers) DropdownMenuItem(value: '${p['user_id']}', child: Text('${p['display_name'] ?? p['farm_name'] ?? '—'}'))],
            onChanged: (v) => setState(() => _producer = v),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('fe-c-type'),
            initialValue: _type,
            decoration: InputDecoration(labelText: s.t('pfe_feeType')),
            items: [for (final x in _types) DropdownMenuItem(value: '${x['id']}', child: Text('${x['label']}'))],
            onChanged: (v) => setState(() => _type = v),
          ),
          if (type?['calc'] == 'percent')
            TextField(key: const Key('fe-c-base'), controller: _base, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('pfe_baseAmount'))),
          TextField(key: const Key('fe-c-ref'), controller: _ref, decoration: InputDecoration(labelText: s.t('pfe_reference'))),
          TextField(
            key: const Key('fe-c-note'),
            controller: _note,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('pfe_note')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('fe-c-ok'),
            onPressed: _busy || _producer == null || _type == null || _note.text.trim().length < 10 ? null : _send,
            child: Text(s.t('pfe_charge')),
          ),
        ]),
      ),
    );
  }
}
