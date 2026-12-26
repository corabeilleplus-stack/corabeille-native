// Lot N7c (26/12/2026) : budgets des événements de CORABEILLE, catalogue des prestations et réglages des
// organisations côté équipe, mêmes fonctions serveur que le site.
// - Budgets (cas A) : corabBudgetSave (la somme des postes fait le total ; le serveur revérifie),
//   corabBudgetPublish, corabBudgetClose, corabBudgetCancel avec motif (les soutiens payés passent en
//   remboursement) ;
// - Prestations (cas B) : orgServiceSave (kit = produit de la boutique) ;
// - Réglages (administration) : grille datée des frais par place (orgFeeSave), règles de prix des outils
//   (orgToolRuleSave), formules d'abonnement (orgPlanSave), thèmes (orgThemeSave), durées et seuils
//   (orgSettingsSave, orgMoneySettingsSave). Tout part vide : un réglage vide bloque l'action liée, et
//   aucune valeur n'est proposée ou remplie d'avance ici.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

typedef StaffAct = Future<Map<String, dynamic>?> Function(String fn, Map<String, dynamic> data, {String? done});

String _digits(String v) => v.replaceAll(RegExp(r'\D'), '');
String _decimal(String v) => v.replaceAll(RegExp(r'[^\d.]'), '');
final _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Date du jour au Bénin (UTC+1), « AAAA-MM-JJ ».
String _today() => DateTime.now().toUtc().add(const Duration(hours: 1)).toIso8601String().substring(0, 10);

Widget _input(BuildContext context, String key, TextEditingController c, String label,
        {String Function(String)? clean, TextInputType? type, String? hint, int lines = 1, VoidCallback? changed, int? max}) =>
    Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(
        key: Key(key),
        controller: c,
        keyboardType: type,
        maxLines: lines,
        maxLength: max,
        onChanged: (v) {
          if (clean != null) {
            final d = clean(v);
            if (d != v) c.value = TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
          }
          changed?.call();
        },
        decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 3, counterText: ''),
      ),
    );

Widget _pick(String key, String label, String value, Map<String, String> options, ValueChanged<String> onChanged) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DropdownButtonFormField<String>(
        key: Key(key),
        isExpanded: true,
        initialValue: options.containsKey(value) ? value : null,
        decoration: InputDecoration(labelText: label),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => onChanged(v ?? ''),
      ),
    );

class _Page extends StatelessWidget {
  const _Page({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ]);
}

class _Block extends StatelessWidget {
  const _Block({required this.title, this.intro, required this.children, super.key});
  final String title;
  final String? intro;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (intro != null) Text(intro!, style: Theme.of(context).textTheme.bodySmall),
            ...children,
          ]),
        ),
      );
}

Widget _empty(BuildContext context) =>
    Padding(padding: const EdgeInsets.only(top: 8), child: Text(S.of(context).t('st_empty'), style: TextStyle(color: Theme.of(context).colorScheme.error)));

// ── Budgets des événements de CORABEILLE ────────────────────────────────────────────────────────────
class StaffBudgetsTab extends StatefulWidget {
  const StaffBudgetsTab({super.key, required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<StaffBudgetsTab> createState() => _StaffBudgetsTabState();
}

class _StaffBudgetsTabState extends State<StaffBudgetsTab> {
  Map<String, dynamic>? _editing;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final can = jsonMap(widget.board['can']);
    final budgets = jsonList(widget.board['budgets']);
    return _Page(children: [
      Text(s.t('sb_intro'), style: Theme.of(context).textTheme.bodySmall),
      if (_editing != null)
        _BudgetForm(key: ValueKey(_editing!['id'] ?? 'new'), initial: _editing!, act: widget.act, onDone: () => setState(() => _editing = null))
      else if (can['budgets'] == true)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(key: const Key('sb-new'), icon: const Icon(Icons.add), onPressed: () => setState(() => _editing = {}), label: Text(s.t('sb_new'))),
          ),
        ),
      if (budgets.isEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('sb_none'))),
      for (final b in budgets) _BudgetCard(key: ValueKey(b['id']), b: b, can: can, act: widget.act, onEdit: () => setState(() => _editing = b)),
    ]);
  }
}

class _BudgetCard extends StatefulWidget {
  const _BudgetCard({super.key, required this.b, required this.can, required this.act, required this.onEdit});
  final Map<String, dynamic> b;
  final Map<String, dynamic> can;
  final StaffAct act;
  final VoidCallback onEdit;
  @override
  State<_BudgetCard> createState() => _BudgetCardState();
}

class _BudgetCardState extends State<_BudgetCard> {
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _do(String fn, Map<String, dynamic> data) async {
    setState(() => _busy = true);
    await widget.act(fn, data);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = widget.b, can = widget.can, id = b['id'];
    final status = '${b['status'] ?? 'draft'}';
    return Card(
      key: Key('sb-$id'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${b['title'] ?? ''}', style: Theme.of(context).textTheme.titleSmall)),
            Chip(label: Text(s.t('sb_status_$status'))),
          ]),
          Text([
            s.t('om_raised', {'raised': fcfa(context, asIntOrNull(b['raised_xof']) ?? 0), 'total': fcfa(context, asIntOrNull(b['total_xof']) ?? 0)}),
            if (b['deadline'] != null) s.t('sb_until', {'date': dateTime(context, DateTime.tryParse('${b['deadline']}'), time: false)}),
          ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
          if (b['cancel_reason'] != null) Text('${b['cancel_reason']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          Wrap(spacing: 8, children: [
            if (status == 'draft' && can['budgets'] == true) ...[
              OutlinedButton(key: Key('sb-edit-$id'), onPressed: widget.onEdit, child: Text(s.t('ox_edit'))),
              FilledButton(key: Key('sb-publish-$id'), onPressed: _busy ? null : () => _do('corabBudgetPublish', {'id': id}), child: Text(s.t('sb_publish'))),
            ],
            if (status == 'published' && (can['money'] == true || can['budgetCancel'] == true))
              OutlinedButton(key: Key('sb-close-$id'), onPressed: _busy ? null : () => _do('corabBudgetClose', {'id': id}), child: Text(s.t('sb_close'))),
          ]),
          if (['draft', 'published'].contains(status) && can['budgetCancel'] == true) ...[
            _input(context, 'sb-reason-$id', _reason, s.t('sb_cancelReason'), max: 300, changed: () => setState(() {})),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: Key('sb-cancel-$id'),
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error, foregroundColor: Theme.of(context).colorScheme.onError),
                onPressed: _busy || _reason.text.trim().length < 3 ? null : () => _do('corabBudgetCancel', {'id': id, 'reason': _reason.text.trim()}),
                child: Text(s.t('sb_cancel')),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm({super.key, required this.initial, required this.act, required this.onDone});
  final Map<String, dynamic> initial;
  final StaffAct act;
  final VoidCallback onDone;
  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  late final i = widget.initial;
  late String _kind = '${i['target_kind'] ?? 'event'}';
  late final _ref = TextEditingController(text: '${(_kind == 'event' ? i['evenement_id'] : i['formation_id']) ?? ''}');
  late final _title = TextEditingController(text: '${i['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${i['description'] ?? ''}');
  late final _deadline = TextEditingController(text: '${i['deadline'] ?? ''}'.length >= 10 ? '${i['deadline']}'.substring(0, 10) : '');
  late final List<(TextEditingController, TextEditingController)> _lines = [
    for (final l in jsonList(i['lines'])) (TextEditingController(text: '${l['label'] ?? ''}'), TextEditingController(text: '${l['amount_xof'] ?? ''}')),
    if (jsonList(i['lines']).isEmpty) (TextEditingController(), TextEditingController()),
  ];
  late final List<List<TextEditingController>> _tiers = [
    for (final t in jsonList(i['tiers']))
      [
        TextEditingController(text: '${t['code'] ?? ''}'),
        TextEditingController(text: '${t['label'] ?? ''}'),
        TextEditingController(text: '${t['min_xof'] ?? ''}'),
        TextEditingController(text: [for (final p in (t['perks'] as List?) ?? const []) '$p'].join('\n')),
      ],
  ];
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_ref, _title, _desc, _deadline, for (final l in _lines) ...[l.$1, l.$2], for (final t in _tiers) ...t]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _total => _lines.fold(0, (a, l) => a + (int.tryParse(l.$2.text) ?? 0));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void r() => setState(() {});
    final lines = _lines.where((l) => l.$1.text.trim().length >= 2 && (int.tryParse(l.$2.text) ?? 0) > 0).toList();
    final tiers = _tiers.where((t) => RegExp(r'^[a-z][a-z0-9_]{1,29}$').hasMatch(t[0].text) && (int.tryParse(t[2].text) ?? 0) > 0).toList();
    final deadlineOk = _deadline.text.isEmpty || _dateRe.hasMatch(_deadline.text);
    final ready = _title.text.trim().length >= 3 && _ref.text.trim().isNotEmpty && lines.isNotEmpty && _total > 0 && deadlineOk;
    return Card(
      key: const Key('sb-form'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _pick('sb-f-kind', s.t('sb_kind'), _kind, {'event': s.t('ox_kind_event'), 'formation': s.t('ox_kind_formation')}, (v) => setState(() => _kind = v)),
          _input(context, 'sb-f-ref', _ref, s.t('sb_ref'), hint: s.t('sb_refHint'), max: 80, changed: r),
          _input(context, 'sb-f-title', _title, s.t('sb_title'), max: 160, changed: r),
          _input(context, 'sb-f-deadline', _deadline, s.t('sb_deadline'), hint: s.t('st_dateHint'), max: 10, changed: r),
          _input(context, 'sb-f-desc', _desc, s.t('sb_description'), lines: 3, max: 4000),
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('sb_lines'), style: Theme.of(context).textTheme.titleSmall)),
          for (var n = 0; n < _lines.length; n++)
            Row(children: [
              Expanded(flex: 3, child: _input(context, 'sb-f-line-$n', _lines[n].$1, s.t('sb_lineLabel', {'n': '${n + 1}'}), max: 120, changed: r)),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: _input(context, 'sb-f-amount-$n', _lines[n].$2, s.t('sm_amount'), clean: _digits, type: TextInputType.number, changed: r)),
            ]),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('sb-f-addline'),
              icon: const Icon(Icons.add),
              onPressed: _lines.length >= 50 ? null : () => setState(() => _lines.add((TextEditingController(), TextEditingController()))),
              label: Text(s.t('sb_addLine')),
            ),
          ),
          Text(s.t('sb_total', {'amount': fcfa(context, _total)}), key: const Key('sb-f-total')),
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('sb_tiers'), style: Theme.of(context).textTheme.titleSmall)),
          for (var n = 0; n < _tiers.length; n++) ...[
            Row(children: [
              Expanded(child: _input(context, 'sb-f-tcode-$n', _tiers[n][0], s.t('sb_tierCode'), clean: (v) => v.toLowerCase().replaceAll(RegExp('[^a-z0-9_]'), ''), max: 30, changed: r)),
              const SizedBox(width: 8),
              Expanded(child: _input(context, 'sb-f-tlabel-$n', _tiers[n][1], s.t('sb_tierLabel'), max: 80)),
              const SizedBox(width: 8),
              Expanded(child: _input(context, 'sb-f-tmin-$n', _tiers[n][2], s.t('sb_tierMin'), clean: _digits, type: TextInputType.number, changed: r)),
            ]),
            _input(context, 'sb-f-tperks-$n', _tiers[n][3], s.t('sb_perks'), lines: 2),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('sb-f-addtier'),
              icon: const Icon(Icons.add),
              onPressed: _tiers.length >= 10 ? null : () => setState(() => _tiers.add([for (var k = 0; k < 4; k++) TextEditingController()])),
              label: Text(s.t('sb_addTier')),
            ),
          ),
          Wrap(spacing: 8, children: [
            FilledButton(
              key: const Key('sb-f-save'),
              onPressed: !ready || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final res = await widget.act('corabBudgetSave', {
                        if (i['id'] != null) 'id': i['id'],
                        'target_kind': _kind,
                        if (_kind == 'event') 'evenement_id': _ref.text.trim() else 'formation_id': _ref.text.trim(),
                        'title': _title.text.trim(),
                        if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
                        'total_xof': _total,
                        'lines': [for (final l in lines) {'label': l.$1.text.trim(), 'amount_xof': int.parse(l.$2.text)}],
                        'tiers': [
                          for (final t in tiers)
                            {
                              'code': t[0].text,
                              'label': t[1].text.trim(),
                              'min_xof': int.parse(t[2].text),
                              'perks': t[3].text.split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).take(10).toList(),
                            },
                        ],
                        if (_deadline.text.isNotEmpty) 'deadline': '${_deadline.text}T23:59:00+01:00',
                      }, done: s.t('st_saved'));
                      if (!mounted) return;
                      setState(() => _busy = false);
                      if (res != null) widget.onDone();
                    },
              child: Text(s.t('ox_save')),
            ),
            OutlinedButton(onPressed: widget.onDone, child: Text(s.t('ox_cancel'))),
          ]),
        ]),
      ),
    );
  }
}

// ── Catalogue des prestations ───────────────────────────────────────────────────────────────────────
class StaffServicesTab extends StatefulWidget {
  const StaffServicesTab({super.key, required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<StaffServicesTab> createState() => _StaffServicesTabState();
}

class _StaffServicesTabState extends State<StaffServicesTab> {
  Map<String, dynamic>? _editing;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final list = jsonList(widget.board['services']);
    return _Page(children: [
      Text(s.t('ss_intro'), style: Theme.of(context).textTheme.bodySmall),
      if (_editing != null)
        _ServiceForm(key: ValueKey(_editing!['id'] ?? 'new'), initial: _editing!, act: widget.act, onDone: () => setState(() => _editing = null))
      else
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(key: const Key('ss-new'), icon: const Icon(Icons.add), onPressed: () => setState(() => _editing = {}), label: Text(s.t('ss_add'))),
          ),
        ),
      if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('ss_empty'))),
      for (final x in list)
        Card(
          key: Key('ss-${x['id']}'),
          margin: const EdgeInsets.only(top: 8),
          child: ListTile(
            title: Text('${x['label'] ?? ''}'),
            subtitle: Text([
              s.t('ss_kind_${x['kind']}'),
              '${fcfa(context, asIntOrNull(x['price_xof']))} ${s.t('ox_unit_${x['unit']}')}',
              if (x['active'] != true) s.t('ss_inactive'),
            ].join(' · ')),
            trailing: IconButton(key: Key('ss-edit-${x['id']}'), tooltip: s.t('ox_edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => setState(() => _editing = x)),
          ),
        ),
    ]);
  }
}

class _ServiceForm extends StatefulWidget {
  const _ServiceForm({super.key, required this.initial, required this.act, required this.onDone});
  final Map<String, dynamic> initial;
  final StaffAct act;
  final VoidCallback onDone;
  @override
  State<_ServiceForm> createState() => _ServiceFormState();
}

class _ServiceFormState extends State<_ServiceForm> {
  late final i = widget.initial;
  late String _kind = '${i['kind'] ?? 'service'}', _unit = '${i['unit'] ?? 'per_seat'}';
  late bool _active = i['active'] != false;
  late final _label = TextEditingController(text: '${i['label'] ?? ''}'),
      _desc = TextEditingController(text: '${i['description'] ?? ''}'),
      _price = TextEditingController(text: '${i['price_xof'] ?? ''}'),
      _product = TextEditingController(text: '${i['product_id'] ?? ''}');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_label, _desc, _price, _product]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void r() => setState(() {});
    final ready = _label.text.trim().length >= 2 && _price.text.isNotEmpty && (_kind == 'service' || _product.text.trim().isNotEmpty);
    return Card(
      key: const Key('ss-form'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _pick('ss-f-kind', s.t('ss_kindLabel'), _kind, {'service': s.t('ss_kind_service'), 'kit': s.t('ss_kind_kit')}, (v) => setState(() => _kind = v)),
          _input(context, 'ss-f-label', _label, s.t('ss_label'), max: 120, changed: r),
          _pick('ss-f-unit', s.t('ss_unit'), _unit, {'per_seat': s.t('ox_unit_per_seat'), 'per_program': s.t('ox_unit_per_program')}, (v) => setState(() => _unit = v)),
          _input(context, 'ss-f-price', _price, s.t('ss_price'), clean: _digits, type: TextInputType.number, changed: r),
          if (_kind == 'kit') _input(context, 'ss-f-product', _product, s.t('ss_product'), hint: s.t('ss_productHint'), max: 80, changed: r),
          _input(context, 'ss-f-desc', _desc, s.t('ss_description'), lines: 2, max: 600),
          SwitchListTile(key: const Key('ss-f-active'), contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('ss_active'))),
          Wrap(spacing: 8, children: [
            FilledButton(
              key: const Key('ss-f-save'),
              onPressed: !ready || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final res = await widget.act('orgServiceSave', {
                        if (i['id'] != null) 'id': i['id'],
                        'kind': _kind,
                        'label': _label.text.trim(),
                        if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
                        'unit': _unit,
                        'price_xof': int.parse(_price.text),
                        if (_kind == 'kit') 'product_id': _product.text.trim(),
                        'active': _active,
                      }, done: s.t('st_saved'));
                      if (!mounted) return;
                      setState(() => _busy = false);
                      if (res != null) widget.onDone();
                    },
              child: Text(s.t('ox_save')),
            ),
            OutlinedButton(onPressed: widget.onDone, child: Text(s.t('ox_cancel'))),
          ]),
        ]),
      ),
    );
  }
}

// ── Réglages (administration) ───────────────────────────────────────────────────────────────────────
class StaffOrgSettingsTab extends StatelessWidget {
  const StaffOrgSettingsTab({super.key, required this.board, required this.act, this.themesOnly = false});
  final Map<String, dynamic> board;
  final StaffAct act;

  /// Sans le droit `settings`, seuls les thèmes (droit `themes`).
  final bool themesOnly;

  @override
  Widget build(BuildContext context) => _Page(children: [
        if (!themesOnly) ...[
          _FeeGrid(board: board, act: act),
          _ToolRules(board: board, act: act),
          _Plans(board: board, act: act),
        ],
        _Themes(board: board, act: act),
        if (!themesOnly) _Durations(key: ValueKey(jsonMap(board['settings']).toString()), board: board, act: act),
      ]);
}

class _FeeGrid extends StatefulWidget {
  const _FeeGrid({required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<_FeeGrid> createState() => _FeeGridState();
}

class _FeeGridState extends State<_FeeGrid> {
  String _kind = 'event';
  final _pct = TextEditingController(), _fixed = TextEditingController(), _from = TextEditingController(text: _today());
  @override
  void dispose() {
    for (final c in [_pct, _fixed, _from]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final grid = jsonList(widget.board['fee_grid']);
    final pct = num.tryParse(_pct.text);
    final ready = pct != null && pct <= 50 && _fixed.text.isNotEmpty && _dateRe.hasMatch(_from.text);
    void r() => setState(() {});
    return _Block(key: const Key('st-fee'), title: s.t('st_feeTitle'), intro: s.t('st_feeIntro'), children: [
      if (grid.isEmpty) _empty(context),
      for (final g in grid)
        Text('${s.t('ox_kind_${g['target_kind']}')} · ${g['pct']} % + ${fcfa(context, asIntOrNull(g['fixed_xof']))} · ${s.t('st_from', {'date': '${g['effective_from']}'})}'),
      _pick('st-fee-kind', s.t('sb_kind'), _kind, {'event': s.t('ox_kind_event'), 'formation': s.t('ox_kind_formation')}, (v) => setState(() => _kind = v)),
      _input(context, 'st-fee-pct', _pct, s.t('st_pct'), clean: _decimal, type: const TextInputType.numberWithOptions(decimal: true), changed: r),
      _input(context, 'st-fee-fixed', _fixed, s.t('st_fixed'), clean: _digits, type: TextInputType.number, changed: r),
      _input(context, 'st-fee-from', _from, s.t('st_effective'), hint: s.t('st_dateHint'), max: 10, changed: r),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          key: const Key('st-fee-save'),
          onPressed: !ready ? null : () => widget.act('orgFeeSave', {'target_kind': _kind, 'pct': pct, 'fixed_xof': int.parse(_fixed.text), 'effective_from': _from.text}, done: s.t('st_saved')),
          child: Text(s.t('ox_save')),
        ),
      ),
    ]);
  }
}

class _ToolRules extends StatefulWidget {
  const _ToolRules({required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<_ToolRules> createState() => _ToolRulesState();
}

class _ToolRulesState extends State<_ToolRules> {
  final _label = TextEditingController(), _amount = TextEditingController(), _pct = TextEditingController();
  final _starts = TextEditingController(text: _today()), _ends = TextEditingController();
  String _basis = 'per_event', _timing = 'before', _runner = '', _kind = '', _nature = '', _tier = '', _subscribed = '', _tool = '', _channel = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_label, _amount, _pct, _starts, _ends]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    for (final c in [_label, _amount, _pct, _ends]) {
      c.clear();
    }
    _starts.text = _today();
    _basis = 'per_event';
    _timing = 'before';
    _runner = _kind = _nature = _tier = _subscribed = _tool = _channel = '';
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rules = jsonList(widget.board['rules']);
    final pctBasis = _basis == 'pct_collected';
    final pct = num.tryParse(_pct.text);
    final ready = _label.text.trim().length >= 2 &&
        (pctBasis ? pct != null && pct <= 50 : _amount.text.isNotEmpty) &&
        _dateRe.hasMatch(_starts.text) &&
        (_ends.text.isEmpty || _dateRe.hasMatch(_ends.text));
    void r() => setState(() {});
    Map<String, String> any(Map<String, String> m) => {'': s.t('st_any'), ...m};
    return _Block(key: const Key('st-rules'), title: s.t('st_rulesTitle'), intro: s.t('st_rulesIntro'), children: [
      if (rules.isEmpty) _empty(context),
      for (final x in rules)
        ListTile(
          key: Key('st-rule-${x['id']}'),
          contentPadding: EdgeInsets.zero,
          title: Text('${x['label'] ?? ''}'),
          subtitle: Text([
            s.t('st_basis_${x['basis']}'),
            x['pct'] != null ? '${x['pct']} %' : fcfa(context, asIntOrNull(x['amount_xof'])),
            s.t('ox_timing_${x['timing']}'),
            if (x['tool'] != null) s.t('ox_tool_${x['tool']}'),
            if (x['active'] != true) s.t('st_off'),
          ].join(' · ')),
          trailing: TextButton(
            key: Key('st-rule-toggle-${x['id']}'),
            onPressed: () => widget.act('orgToolRuleSave', {'id': x['id'], 'active': x['active'] != true, 'ends_on': x['ends_on'], 'note': x['note']}, done: s.t('st_saved')),
            child: Text(x['active'] == true ? s.t('st_disable') : s.t('st_enable')),
          ),
        ),
      _input(context, 'st-rule-label', _label, s.t('st_label'), max: 120, changed: r),
      _pick('st-rule-basis', s.t('st_basis'), _basis, {for (final b in ['per_event', 'per_participant', 'per_ticket', 'pct_collected', 'per_tool', 'per_message']) b: s.t('st_basis_$b')},
          (v) => setState(() => _basis = v)),
      if (pctBasis)
        _input(context, 'st-rule-pct', _pct, s.t('st_pct'), clean: _decimal, type: const TextInputType.numberWithOptions(decimal: true), changed: r)
      else
        _input(context, 'st-rule-amount', _amount, s.t('sm_amount'), clean: _digits, type: TextInputType.number, changed: r),
      _pick('st-rule-timing', s.t('st_timing'), _timing, {for (final t in ['before', 'after', 'deducted']) t: s.t('ox_timing_$t')}, (v) => setState(() => _timing = v)),
      _pick('st-rule-runner', s.t('ox_runner'), _runner, any({'self': s.t('ox_runner_self'), 'corabeille': s.t('ox_runner_corabeille')}), (v) => setState(() => _runner = v)),
      _pick('st-rule-kind', s.t('sb_kind'), _kind, any({'event': s.t('ox_kind_event'), 'formation': s.t('ox_kind_formation')}), (v) => setState(() => _kind = v)),
      _pick('st-rule-nature', s.t('ox_offerNature'), _nature, any({for (final n in ['free', 'sponsored', 'paid']) n: s.t('ox_offerNature_$n')}), (v) => setState(() => _nature = v)),
      _pick('st-rule-tier', s.t('st_tier'), _tier, any({'temporary': s.t('os_temporary'), 'ambassador': s.t('so_ambassador')}), (v) => setState(() => _tier = v)),
      _pick('st-rule-sub', s.t('st_subscribed'), _subscribed, any({'yes': s.t('st_yes'), 'no': s.t('st_no')}), (v) => setState(() => _subscribed = v)),
      if (_basis == 'per_tool')
        _pick('st-rule-tool', s.t('st_tool'), _tool, any({for (final t in ['page', 'tickets', 'door_qr', 'attestations', 'live', 'video_hosting']) t: s.t('ox_tool_$t')}), (v) => setState(() => _tool = v)),
      if (_basis == 'per_message')
        _pick('st-rule-channel', s.t('st_channel'), _channel, any({'whatsapp': s.t('ox_whatsapp'), 'sms': s.t('ox_sms')}), (v) => setState(() => _channel = v)),
      _input(context, 'st-rule-starts', _starts, s.t('st_effective'), hint: s.t('st_dateHint'), max: 10, changed: r),
      _input(context, 'st-rule-ends', _ends, s.t('st_until'), hint: s.t('st_dateHint'), max: 10, changed: r),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          key: const Key('st-rule-save'),
          onPressed: !ready || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final res = await widget.act('orgToolRuleSave', {
                    'label': _label.text.trim(),
                    'runner': _runner.isEmpty ? null : _runner,
                    'target_kind': _kind.isEmpty ? null : _kind,
                    'nature': _nature.isEmpty ? null : _nature,
                    'tier': _tier.isEmpty ? null : _tier,
                    'subscribed': _subscribed.isEmpty ? null : _subscribed == 'yes',
                    'basis': _basis,
                    'tool': _basis == 'per_tool' && _tool.isNotEmpty ? _tool : null,
                    'channel': _basis == 'per_message' && _channel.isNotEmpty ? _channel : null,
                    'amount_xof': pctBasis ? null : int.parse(_amount.text),
                    'pct': pctBasis ? pct : null,
                    'timing': _timing,
                    'starts_on': _starts.text,
                    'ends_on': _ends.text.isEmpty ? null : _ends.text,
                    'active': true,
                  }, done: s.t('st_saved'));
                  if (!mounted) return;
                  if (res != null) _reset();
                  setState(() => _busy = false);
                },
          child: Text(s.t('st_addRule')),
        ),
      ),
    ]);
  }
}

class _Plans extends StatefulWidget {
  const _Plans({required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<_Plans> createState() => _PlansState();
}

class _PlansState extends State<_Plans> {
  final _label = TextEditingController(), _price = TextEditingController();
  String _period = 'month';
  @override
  void dispose() {
    _label.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final plans = jsonList(widget.board['plans']);
    final ready = _label.text.trim().length >= 2 && (int.tryParse(_price.text) ?? 0) > 0;
    void r() => setState(() {});
    return _Block(key: const Key('st-plans'), title: s.t('st_plansTitle'), children: [
      if (plans.isEmpty) _empty(context),
      for (final p in plans)
        ListTile(
          key: Key('st-plan-${p['id']}'),
          contentPadding: EdgeInsets.zero,
          title: Text('${p['label'] ?? ''}'),
          subtitle: Text('${fcfa(context, asIntOrNull(p['price_xof']))} ${s.t('om_period_${p['period']}')}${p['active'] == true ? '' : ' · ${s.t('st_off')}'}'),
          trailing: TextButton(
            key: Key('st-plan-toggle-${p['id']}'),
            onPressed: () => widget.act('orgPlanSave', {'id': p['id'], 'active': p['active'] != true, if (p['note'] != null) 'note': p['note']}, done: s.t('st_saved')),
            child: Text(p['active'] == true ? s.t('st_disable') : s.t('st_enable')),
          ),
        ),
      _input(context, 'st-plan-label', _label, s.t('st_label'), max: 80, changed: r),
      _pick('st-plan-period', s.t('st_period'), _period, {'month': s.t('om_period_month'), 'year': s.t('om_period_year')}, (v) => setState(() => _period = v)),
      _input(context, 'st-plan-price', _price, s.t('sm_amount'), clean: _digits, type: TextInputType.number, changed: r),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          key: const Key('st-plan-save'),
          onPressed: !ready
              ? null
              : () async {
                  final res = await widget.act('orgPlanSave', {'label': _label.text.trim(), 'period': _period, 'price_xof': int.parse(_price.text), 'active': true}, done: s.t('st_saved'));
                  if (res != null && mounted) {
                    _label.clear();
                    _price.clear();
                    setState(() {});
                  }
                },
          child: Text(s.t('st_addPlan')),
        ),
      ),
    ]);
  }
}

class _Themes extends StatefulWidget {
  const _Themes({required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<_Themes> createState() => _ThemesState();
}

class _ThemesState extends State<_Themes> {
  final _code = TextEditingController(), _fr = TextEditingController(), _en = TextEditingController();
  @override
  void dispose() {
    for (final c in [_code, _fr, _en]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final themes = jsonList(widget.board['themes']);
    final ready = RegExp(r'^[a-z][a-z0-9_]{1,39}$').hasMatch(_code.text) && _fr.text.trim().length >= 2 && _en.text.trim().length >= 2;
    void r() => setState(() {});
    return _Block(key: const Key('st-themes'), title: s.t('st_themesTitle'), children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final t in themes)
          FilterChip(
            key: Key('st-theme-${t['code']}'),
            label: Text('${t['label_fr']} / ${t['label_en']}'),
            selected: t['active'] == true,
            onSelected: (_) => widget.act('orgThemeSave', {
              'code': t['code'],
              'label_fr': t['label_fr'],
              'label_en': t['label_en'],
              'active': t['active'] != true,
              'position': asIntOrNull(t['position']) ?? 0,
            }, done: s.t('st_saved')),
          ),
      ]),
      _input(context, 'st-theme-code', _code, s.t('st_code'), clean: (v) => v.toLowerCase().replaceAll(RegExp('[^a-z0-9_]'), ''), max: 40, changed: r),
      _input(context, 'st-theme-fr', _fr, s.t('st_labelFr'), max: 80, changed: r),
      _input(context, 'st-theme-en', _en, s.t('st_labelEn'), max: 80, changed: r),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          key: const Key('st-theme-save'),
          onPressed: !ready
              ? null
              : () async {
                  final res = await widget.act('orgThemeSave', {
                    'code': _code.text,
                    'label_fr': _fr.text.trim(),
                    'label_en': _en.text.trim(),
                    'active': true,
                    'position': (themes.length + 1) * 10,
                  }, done: s.t('st_saved'));
                  if (res != null && mounted) {
                    for (final c in [_code, _fr, _en]) {
                      c.clear();
                    }
                    setState(() {});
                  }
                },
          child: Text(s.t('st_addTheme')),
        ),
      ),
    ]);
  }
}

/// Durées et seuils : champ vide = réglage vide (l'action liée reste bloquée).
const kOrgMoneyNums = [
  'refund_days_before', 'late_cancel_fee_pct', 'postpone_reply_days', 'payout_delay_days', 'advance_max_pct', 'cosign_payout_xof',
  'payout_hold_hours', 'pack_valid_days', 'invite_days', 'followup_min_sessions', 'followup_min_days',
];

class _Durations extends StatefulWidget {
  const _Durations({super.key, required this.board, required this.act});
  final Map<String, dynamic> board;
  final StaffAct act;
  @override
  State<_Durations> createState() => _DurationsState();
}

class _DurationsState extends State<_Durations> {
  late final st = jsonMap(widget.board['settings']);
  late final _access = TextEditingController(text: st['access_days'] == null ? '' : '${st['access_days']}');
  late final _hours = TextEditingController(text: [for (final h in (st['reminder_hours'] as List?) ?? const []) '$h'].join(', '));
  late final Map<String, TextEditingController> _f = {for (final k in kOrgMoneyNums) k: TextEditingController(text: st[k] == null ? '' : '${st[k]}')};

  @override
  void dispose() {
    for (final c in [_access, _hours, ..._f.values]) {
      c.dispose();
    }
    super.dispose();
  }

  List<int>? get _hourList {
    final parts = _hours.text.split(RegExp(r'[,; ]+')).where((x) => x.isNotEmpty).toList();
    final out = [for (final p in parts) int.tryParse(p)];
    if (out.length > 4 || out.any((h) => h == null || h < 1 || h > 336)) return null;
    return out.cast<int>();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final hours = _hourList;
    void r() => setState(() {});
    return _Block(key: const Key('st-durations'), title: s.t('st_durationsTitle'), intro: s.t('st_durationsIntro'), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: _input(context, 'st-d-access_days', _access, s.t('st_f_access_days'), clean: _digits, type: TextInputType.number)),
        const SizedBox(width: 8),
        OutlinedButton(
          key: const Key('st-d-access-save'),
          onPressed: () => widget.act('orgSettingsSave', {'access_days': _access.text.isEmpty ? null : int.parse(_access.text)}, done: s.t('st_saved')),
          child: Text(s.t('ox_save')),
        ),
      ]),
      for (final k in kOrgMoneyNums)
        _input(context, 'st-d-$k', _f[k]!, s.t('st_f_$k'), clean: _decimal, type: const TextInputType.numberWithOptions(decimal: true), changed: r),
      _input(context, 'st-d-reminder_hours', _hours, s.t('st_f_reminder_hours'), hint: s.t('st_reminderHint'), clean: (v) => v.replaceAll(RegExp(r'[^\d, ]'), ''), changed: r),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('st-d-save'),
            onPressed: hours == null
                ? null
                : () {
                    // Seuls les champs modifiés partent (un champ absent n'est pas touché par le serveur ;
                    // vide = réglage vidé). payout_hold_hours ne peut pas être vidé.
                    final out = <String, dynamic>{};
                    for (final k in kOrgMoneyNums) {
                      final v = _f[k]!.text.trim();
                      if (v == (st[k] == null ? '' : '${st[k]}')) continue;
                      if (v.isEmpty) {
                        if (k != 'payout_hold_hours') out[k] = null;
                      } else {
                        out[k] = num.tryParse(v);
                      }
                    }
                    final before = [for (final h in (st['reminder_hours'] as List?) ?? const []) asIntOrNull(h)];
                    if (before.join(',') != hours.join(',')) out['reminder_hours'] = hours;
                    if (out.isEmpty) return;
                    widget.act('orgMoneySettingsSave', out, done: s.t('st_saved'));
                  },
            child: Text(s.t('ox_save')),
          ),
        ),
      ),
    ]);
  }
}
