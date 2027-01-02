// Devis des services (0189) dans l'application : mêmes fonctions et mêmes règles que /admin/devis
// du site. quotesBoard (liste, échéances, droits) ; quoteSave (brouillon : client, lignes,
// échéancier qui fait exactement le total) ; quoteSend / quoteRelink (lien personnel au client) ;
// quoteMarkPaid (virement ou espèces, administration ou comptable) ; quotePlanSave et
// quoteReportSave (technicien compris) ; quoteClose (service rendu ou annulé).
// Le contrat de prestation et l'allumage restent dans Réglages du site (administrateur) : texte
// juridique long, à faire relire. Le serveur et la base refont le contrôle à chaque appel.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

const kQuoteRoles = {
  'admin',
  'commercial_manager',
  'operations_manager',
  'academic_manager',
  'field_technician',
  'accountant',
};
const _kKinds = ['diagnostic', 'fieldwork', 'emergency', 'training'];
const _kOpen = {'draft', 'sent', 'accepted', 'in_progress'};

/// Message lisible d'un refus du serveur (codes des devis), sinon message général.
String quoteError(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('qt_err_${e.message}')) return s.t('qt_err_${e.message}');
  return errorText(context, e);
}

int lineTotal(List<Map<String, dynamic>> lines) =>
    lines.fold(0, (a, l) => a + ((asDouble(l['qty']) * asInt(l['unit_xof'])).round()));

double asDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('$v'.replaceAll(',', '.')) ?? 0;

class QuotesScreen extends StatefulWidget {
  const QuotesScreen({super.key});
  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  String _filter = 'open';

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
      final d = jsonMap(await AppScope.of(context).api.fn('quotesBoard'));
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([Map<String, dynamic>? q]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => QuoteFormScreen(initial: q)),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('qt_title'))),
      floatingActionButton: d != null && d['can_edit'] == true && jsonMap(d['settings'])['enabled'] == true
          ? FloatingActionButton.extended(
              key: const Key('qt-new'),
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: Text(s.t('qt_new')),
            )
          : null,
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _list(context, d)),
    );
  }

  Widget _list(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final all = jsonList(d['quotes']);
    final shown = all.where((q) {
      final st = '${q['status']}';
      return _filter == 'all' || (_filter == 'open' ? _kOpen.contains(st) : st == _filter);
    }).toList();
    final enabled = jsonMap(d['settings'])['enabled'] == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        if (!enabled)
          Card(
            color: toneColor(context, Tone.warn),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(s.t(d['is_admin'] == true ? 'qt_offAdmin' : 'qt_off'), key: const Key('qt-off')),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in ['open', 'all', 'draft', 'sent', 'accepted', 'in_progress', 'done', 'cancelled'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('qt-filter-$f'),
                    label: Text(s.t('qt_st_$f')),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty) EmptyState(s.t('qt_none'), icon: Icons.request_quote_outlined),
        for (final q in shown)
          Card(
            key: Key('qt-${q['id']}'),
            child: ListTile(
              title: Text('${q['title'] ?? ''}'),
              subtitle: Text(
                [
                  '${q['number'] ?? s.t('qt_draftNo')}',
                  s.t('qt_kind_${q['kind']}'),
                  '${q['client_company'] ?? q['client_name'] ?? ''}',
                  s.t('qt_st_${q['status']}'),
                ].where((x) => x.isNotEmpty).join(' · '),
              ),
              trailing: Text(fcfa(context, asInt(q['total_xof']))),
              onTap: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => QuoteDetailScreen(quoteId: '${q['id']}', board: d, onEdit: _edit)),
                );
                await _load();
              },
            ),
          ),
      ],
    );
  }
}

class QuoteDetailScreen extends StatefulWidget {
  const QuoteDetailScreen({super.key, required this.quoteId, required this.board, this.onEdit});
  final String quoteId;
  final Map<String, dynamic> board;
  final Future<void> Function(Map<String, dynamic> q)? onEdit;
  @override
  State<QuoteDetailScreen> createState() => _QuoteDetailScreenState();
}

class _QuoteDetailScreenState extends State<QuoteDetailScreen> {
  late Map<String, dynamic> _board = widget.board;
  bool _busy = false;

  Map<String, dynamic> get _q =>
      jsonList(_board['quotes']).firstWhere((x) => '${x['id']}' == widget.quoteId, orElse: () => {});

  Future<void> _reload() async {
    final d = jsonMap(await AppScope.of(context).api.fn('quotesBoard'));
    if (mounted) setState(() => _board = d);
  }

  Future<void> _act(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, data);
      messenger.showSnackBar(SnackBar(content: Text(s.t(done))));
      await _reload();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(quoteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close(String outcome) async {
    final s = S.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: s.t(outcome == 'done' ? 'qt_markDone' : 'qt_cancelQuote'),
        help: s.t('qt_closeHelp_$outcome'),
        label: s.t('qt_reason'),
        required: outcome == 'cancelled',
        fieldKey: const Key('qt-close-note'),
      ),
    );
    if (note == null) return;
    await _act('quoteClose', {'id': widget.quoteId, 'outcome': outcome, if (note.isNotEmpty) 'note': note},
        'qt_closed_$outcome');
  }

  Future<void> _markPaid(Map<String, dynamic> inst) async {
    final r = await showDialog<(String, String)>(context: context, builder: (_) => const _PaidDialog());
    if (r == null) return;
    await _act('quoteMarkPaid', {'installment_id': inst['id'], 'via': r.$1, 'reference': r.$2}, 'qt_paidOk');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final q = _q;
    if (q.isEmpty) return Scaffold(appBar: AppBar(), body: Center(child: Text(s.t('qt_err_not_found'))));
    final st = '${q['status']}';
    final active = _kOpen.contains(st);
    final canEdit = _board['can_edit'] == true;
    final canField = _board['can_field'] == true;
    final canCash = _board['can_cash'] == true;
    final t = Theme.of(context).textTheme;
    final lines = jsonList(q['lines']);
    final inst = jsonList(q['installments']);
    String day(Object? v) {
      final d = DateTime.tryParse('${v ?? ''}');
      return d == null ? '' : dateTime(context, d, time: false);
    }

    return Scaffold(
      appBar: AppBar(title: Text('${q['number'] ?? s.t('qt_draftNo')}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${q['title'] ?? ''}', style: t.titleLarge),
          const SizedBox(height: 4),
          Text([s.t('qt_kind_${q['kind']}'), s.t('qt_st_$st')].join(' · '), style: t.bodySmall),
          if (q['valid_until'] != null) Text(s.t('qt_validTo', {'date': day(q['valid_until'])}), style: t.bodySmall),
          if (q['accepted_at'] != null)
            Text(s.t('qt_acceptedBy', {'name': '${q['accepted_name'] ?? ''}', 'date': day(q['accepted_at'])}),
                style: t.bodySmall),
          const SizedBox(height: 12),
          Text(
            [q['client_company'], q['client_name'], q['client_email'], q['client_phone']]
                .where((x) => x != null && '$x'.isNotEmpty)
                .join(' · '),
          ),
          if ('${q['scope'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 8), Text('${q['scope']}')],
          const Divider(height: 24),
          for (final l in lines)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${l['label'] ?? ''}'),
              subtitle: Text('${l['qty']} × ${fcfa(context, asInt(l['unit_xof']))}'),
              trailing: Text(fcfa(context, (asDouble(l['qty']) * asInt(l['unit_xof'])).round())),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Text('${s.t('qt_total')} ${fcfa(context, asInt(q['total_xof']))}', style: t.titleMedium),
          ),
          const Divider(height: 24),
          Text(s.t('qt_schedule'), style: t.titleMedium),
          for (final i in inst)
            ListTile(
              key: Key('qt-inst-${i['id']}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${i['label'] ?? ''} · ${fcfa(context, asInt(i['amount_xof']))}'),
              subtitle: Text(i['paid_at'] != null
                  ? s.t('qt_paidOn', {'date': day(i['paid_at'])})
                  : [s.t('qt_unpaid'), if (i['due_on'] != null) s.t('qt_before', {'date': day(i['due_on'])})].join(' · ')),
              trailing: i['paid_at'] == null && canCash && active
                  ? TextButton(
                      key: Key('qt-pay-${i['id']}'),
                      onPressed: _busy ? null : () => _markPaid(i),
                      child: Text(s.t('qt_markPaidShort')),
                    )
                  : null,
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canEdit && st == 'draft') ...[
                OutlinedButton(
                  key: const Key('qt-edit'),
                  onPressed: _busy ? null : () => widget.onEdit?.call(q).then((_) => _reload()),
                  child: Text(s.t('qt_edit')),
                ),
                FilledButton(
                  key: const Key('qt-send'),
                  onPressed: _busy ? null : () => _act('quoteSend', {'id': widget.quoteId}, 'qt_sentOk'),
                  child: Text(s.t('qt_send')),
                ),
              ],
              if (canEdit && {'sent', 'accepted', 'in_progress', 'done'}.contains(st))
                OutlinedButton(
                  key: const Key('qt-relink'),
                  onPressed: _busy ? null : () => _act('quoteRelink', {'id': widget.quoteId}, 'qt_relinked'),
                  child: Text(s.t('qt_relink')),
                ),
              if (canEdit && active && st != 'draft')
                FilledButton.tonal(
                  key: const Key('qt-done'),
                  onPressed: _busy ? null : () => _close('done'),
                  child: Text(s.t('qt_markDone')),
                ),
              if (canEdit && !{'done', 'cancelled'}.contains(st))
                TextButton(
                  key: const Key('qt-cancel'),
                  style: TextButton.styleFrom(foregroundColor: Status.danger(context)),
                  onPressed: _busy ? null : () => _close('cancelled'),
                  child: Text(s.t('qt_cancelQuote')),
                ),
            ],
          ),
          if (canField && active) ...[
            const Divider(height: 32),
            _PlanEditor(quote: q, onSaved: _reload),
            const Divider(height: 32),
            _ReportEditor(quote: q, onSaved: _reload),
          ],
        ],
      ),
    );
  }
}

class _PlanEditor extends StatefulWidget {
  const _PlanEditor({required this.quote, required this.onSaved});
  final Map<String, dynamic> quote;
  final Future<void> Function() onSaved;
  @override
  State<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<_PlanEditor> {
  late final Map<String, dynamic> _p = jsonMap(widget.quote['plan']);
  late final _tasks = TextEditingController(text: '${_p['tasks'] ?? ''}');
  late final _means = TextEditingController(text: '${_p['means'] ?? ''}');
  late final _method = TextEditingController(text: '${_p['method'] ?? ''}');
  late final _duration = TextEditingController(text: '${_p['duration'] ?? ''}');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_tasks, _means, _method, _duration]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('quotePlanSave', {
        'id': widget.quote['id'],
        'plan': {
          'tasks': _tasks.text.trim(),
          if (_means.text.trim().isNotEmpty) 'means': _means.text.trim(),
          if (_method.text.trim().isNotEmpty) 'method': _method.text.trim(),
          if (_duration.text.trim().isNotEmpty) 'duration': _duration.text.trim(),
          if (_p['schedule'] is List) 'schedule': _p['schedule'],
        },
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('qt_planSent'))));
      await widget.onSaved();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(quoteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('qt_plan'), style: Theme.of(context).textTheme.titleMedium),
        TextField(
          key: const Key('qt-plan-tasks'),
          controller: _tasks,
          minLines: 2,
          maxLines: 6,
          maxLength: 3000,
          decoration: InputDecoration(labelText: s.t('qt_planTasks')),
          onChanged: (_) => setState(() {}),
        ),
        TextField(controller: _means, maxLength: 2000, decoration: InputDecoration(labelText: s.t('qt_planMeans'))),
        TextField(controller: _method, maxLength: 2000, decoration: InputDecoration(labelText: s.t('qt_planMethod'))),
        TextField(controller: _duration, maxLength: 200, decoration: InputDecoration(labelText: s.t('qt_planDuration'))),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('qt-plan-save'),
            onPressed: _busy || _tasks.text.trim().length < 3 ? null : _save,
            child: Text(s.t('qt_sendPlan')),
          ),
        ),
      ],
    );
  }
}

class _ReportEditor extends StatefulWidget {
  const _ReportEditor({required this.quote, required this.onSaved});
  final Map<String, dynamic> quote;
  final Future<void> Function() onSaved;
  @override
  State<_ReportEditor> createState() => _ReportEditorState();
}

class _ReportEditorState extends State<_ReportEditor> {
  late final _c = TextEditingController(text: '${widget.quote['report'] ?? ''}');
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('quoteReportSave', {'id': widget.quote['id'], 'report': _c.text.trim()});
      messenger.showSnackBar(SnackBar(content: Text(s.t('qt_reportSent'))));
      await widget.onSaved();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(quoteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('qt_report'), style: Theme.of(context).textTheme.titleMedium),
        TextField(
          key: const Key('qt-report'),
          controller: _c,
          minLines: 4,
          maxLines: 12,
          maxLength: 12000,
          decoration: InputDecoration(labelText: s.t('qt_reportHelp')),
          onChanged: (_) => setState(() {}),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('qt-report-save'),
            onPressed: _busy || _c.text.trim().length < 20 ? null : _save,
            child: Text(s.t('qt_sendReport')),
          ),
        ),
      ],
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.help, required this.label, required this.required, this.fieldKey});
  final String title;
  final String help;
  final String label;
  final bool required;
  final Key? fieldKey;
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
    final ok = !widget.required || _c.text.trim().length >= 3;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.help),
          TextField(
            key: widget.fieldKey,
            controller: _c,
            maxLength: 500,
            decoration: InputDecoration(labelText: widget.label),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('qt-dialog-ok'),
          onPressed: ok ? () => Navigator.pop(context, _c.text.trim()) : null,
          child: Text(s.t('qt_confirm')),
        ),
      ],
    );
  }
}

class _PaidDialog extends StatefulWidget {
  const _PaidDialog();
  @override
  State<_PaidDialog> createState() => _PaidDialogState();
}

class _PaidDialogState extends State<_PaidDialog> {
  String _via = 'bank';
  final _ref = TextEditingController();
  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('qt_markPaid')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'bank', label: Text(s.t('qt_viaBank'))),
              ButtonSegment(value: 'cash', label: Text(s.t('qt_viaCash'))),
            ],
            selected: {_via},
            onSelectionChanged: (v) => setState(() => _via = v.first),
          ),
          TextField(
            key: const Key('qt-paid-ref'),
            controller: _ref,
            maxLength: 100,
            decoration: InputDecoration(labelText: s.t('qt_reference')),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('qt-paid-ok'),
          onPressed: _ref.text.trim().length >= 3 ? () => Navigator.pop(context, (_via, _ref.text.trim())) : null,
          child: Text(s.t('qt_confirm')),
        ),
      ],
    );
  }
}

/// Création ou modification d'un brouillon : client, lignes, échéancier (doit faire le total).
class QuoteFormScreen extends StatefulWidget {
  const QuoteFormScreen({super.key, this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<QuoteFormScreen> createState() => _QuoteFormScreenState();
}

class _QuoteFormScreenState extends State<QuoteFormScreen> {
  late final Map<String, dynamic> _i = widget.initial ?? {};
  late String _kind = '${_i['kind'] ?? 'diagnostic'}';
  late String _clientKind = '${_i['client_kind'] ?? 'person'}';
  late final _name = TextEditingController(text: '${_i['client_name'] ?? ''}');
  late final _company = TextEditingController(text: '${_i['client_company'] ?? ''}');
  late final _ifu = TextEditingController(text: '${_i['client_ifu'] ?? ''}');
  late final _email = TextEditingController(text: '${_i['client_email'] ?? ''}');
  late final _phone = TextEditingController(text: '${_i['client_phone'] ?? ''}');
  late final _title = TextEditingController(text: '${_i['title'] ?? ''}');
  late final _scope = TextEditingController(text: '${_i['scope'] ?? ''}');
  late final _valid = TextEditingController(text: '${_i['valid_until'] ?? ''}');
  late final List<Map<String, TextEditingController>> _lines = [
    for (final l in (jsonList(_i['lines']).isEmpty ? [<String, dynamic>{}] : jsonList(_i['lines'])))
      {
        'label': TextEditingController(text: '${l['label'] ?? ''}'),
        'qty': TextEditingController(text: '${l['qty'] ?? '1'}'),
        'unit': TextEditingController(text: '${l['unit_xof'] ?? ''}'),
      },
  ];
  late final List<Map<String, TextEditingController>> _inst = [
    for (final x in jsonList(_i['installments']))
      {
        'label': TextEditingController(text: '${x['label'] ?? ''}'),
        'amount': TextEditingController(text: '${x['amount_xof'] ?? ''}'),
        'due': TextEditingController(text: '${x['due_on'] ?? ''}'),
      },
  ];
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _company, _ifu, _email, _phone, _title, _scope, _valid]) {
      c.dispose();
    }
    for (final m in [..._lines, ..._inst]) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get _lineValues => [
    for (final l in _lines)
      {
        'label': l['label']!.text.trim(),
        'qty': asDouble(l['qty']!.text.trim()),
        'unit_xof': int.tryParse(l['unit']!.text.trim().replaceAll(' ', '')) ?? -1,
      },
  ];

  int get _total => lineTotal(_lineValues.where((l) => asInt(l['unit_xof']) >= 0).toList());

  List<Map<String, dynamic>> get _instValues => _inst.isEmpty
      ? [
          {'label': S.of(context).t('qt_single'), 'amount_xof': _total},
        ]
      : [
          for (final x in _inst)
            {
              'label': x['label']!.text.trim(),
              'amount_xof': int.tryParse(x['amount']!.text.trim().replaceAll(' ', '')) ?? 0,
              if (x['due']!.text.trim().isNotEmpty) 'due_on': x['due']!.text.trim(),
            },
        ];

  int get _instSum => _instValues.fold(0, (a, x) => a + asInt(x['amount_xof']));

  bool get _valid0 {
    final lines = _lineValues;
    final linesOk = lines.isNotEmpty &&
        lines.every((l) => '${l['label']}'.length >= 2 && asDouble(l['qty']) > 0 && asInt(l['unit_xof']) >= 0);
    final reachable = _email.text.trim().isNotEmpty || _phone.text.trim().isNotEmpty;
    final companyOk = _clientKind == 'person' || _company.text.trim().isNotEmpty;
    return linesOk &&
        reachable &&
        companyOk &&
        _name.text.trim().length >= 2 &&
        _title.text.trim().length >= 3 &&
        _total > 0 &&
        _instSum == _total;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('quoteSave', {
        if (_i['id'] != null) 'id': _i['id'],
        'kind': _kind,
        'client_kind': _clientKind,
        'client_name': _name.text.trim(),
        if (_clientKind == 'organisation') 'client_company': _company.text.trim(),
        'client_ifu': _ifu.text.trim(),
        'client_email': _email.text.trim(),
        'client_phone': _phone.text.trim(),
        'title': _title.text.trim(),
        if (_scope.text.trim().isNotEmpty) 'scope': _scope.text.trim(),
        'valid_until': _valid.text.trim(),
        'lines': _lineValues,
        'installments': _instValues,
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('qt_saved'))));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(quoteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {Key? key, TextInputType? type, int maxLines = 1, int? max}) =>
      TextField(
        key: key,
        controller: c,
        keyboardType: type,
        maxLines: maxLines,
        maxLength: max,
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final left = _total - _instSum;
    return Scaffold(
      appBar: AppBar(title: Text(s.t(_i['id'] == null ? 'qt_new' : 'qt_edit'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('qt-kind'),
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.t('qt_kindLabel')),
            items: [for (final k in _kKinds) DropdownMenuItem(value: k, child: Text(s.t('qt_kind_$k')))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'person', label: Text(s.t('qt_person'))),
              ButtonSegment(value: 'organisation', label: Text(s.t('qt_organisation'))),
            ],
            selected: {_clientKind},
            onSelectionChanged: (v) => setState(() => _clientKind = v.first),
          ),
          _field(_name, s.t('qt_clientName'), key: const Key('qt-name'), max: 160),
          if (_clientKind == 'organisation') ...[
            _field(_company, s.t('qt_company'), key: const Key('qt-company'), max: 160),
            _field(_ifu, s.t('qt_ifu'), type: TextInputType.number, max: 13),
          ],
          _field(_email, s.t('qt_email'), key: const Key('qt-email'), type: TextInputType.emailAddress),
          _field(_phone, s.t('qt_phone'), key: const Key('qt-phone'), type: TextInputType.phone),
          _field(_title, s.t('qt_titleField'), key: const Key('qt-title'), max: 200),
          _field(_scope, s.t('qt_scope'), maxLines: 4, max: 4000),
          _field(_valid, s.t('qt_validUntil'), type: TextInputType.datetime),
          const SizedBox(height: 12),
          Text(s.t('qt_lines'), style: t.titleMedium),
          for (var i = 0; i < _lines.length; i++)
            Row(
              children: [
                Expanded(flex: 4, child: _field(_lines[i]['label']!, s.t('qt_lineLabel'), key: Key('qt-line-label-$i'))),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _field(_lines[i]['qty']!, s.t('qt_qty'), key: Key('qt-line-qty-$i'), type: TextInputType.number),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: _field(_lines[i]['unit']!, s.t('qt_unit'), key: Key('qt-line-unit-$i'), type: TextInputType.number),
                ),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: s.t('delete'),
                    onPressed: () => setState(() => _lines.removeAt(i)),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
              ],
            ),
          if (_lines.length < 40)
            TextButton.icon(
              onPressed: () => setState(() => _lines.add({
                'label': TextEditingController(),
                'qty': TextEditingController(text: '1'),
                'unit': TextEditingController(),
              })),
              icon: const Icon(Icons.add),
              label: Text(s.t('qt_addLine')),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Text('${s.t('qt_total')} ${fcfa(context, _total)}', key: const Key('qt-total'), style: t.titleMedium),
          ),
          const SizedBox(height: 12),
          Text(s.t('qt_schedule'), style: t.titleMedium),
          if (_inst.isEmpty) Text(s.t('qt_single')),
          for (var i = 0; i < _inst.length; i++)
            Row(
              children: [
                Expanded(flex: 3, child: _field(_inst[i]['label']!, s.t('qt_installmentLabel'), key: Key('qt-inst-label-$i'))),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _field(_inst[i]['amount']!, s.t('qt_amount'), key: Key('qt-inst-amount-$i'), type: TextInputType.number),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: _field(_inst[i]['due']!, s.t('qt_dueOn'), type: TextInputType.datetime)),
                IconButton(
                  tooltip: s.t('delete'),
                  onPressed: () => setState(() => _inst.removeAt(i)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
          if (_inst.length < 24)
            TextButton.icon(
              key: const Key('qt-add-inst'),
              onPressed: () => setState(() => _inst.add({
                'label': TextEditingController(),
                'amount': TextEditingController(),
                'due': TextEditingController(),
              })),
              icon: const Icon(Icons.add),
              label: Text(s.t('qt_addInstallment')),
            ),
          Text(
            left == 0 ? s.t('qt_scheduleOk') : s.t('qt_scheduleLeft', {'amount': fcfa(context, left)}),
            key: const Key('qt-schedule-state'),
            style: t.bodySmall?.copyWith(color: left == 0 ? null : Status.danger(context)),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('qt-save'),
            onPressed: _busy || !_valid0 ? null : _save,
            child: Text(s.t('qt_saveDraft')),
          ),
        ],
      ),
    );
  }
}
