// Formations côté équipe dans l'application (propriétaire, 09/12/2026 : espace équipe natif rôle
// par rôle). Mêmes fonctions et mêmes règles que /admin/formations du site : formationStaffList,
// formationStaffBoard (sessions, places restantes, inscriptions, total encaissé),
// formationRecordPayment (paiement reçu sur place ou par virement, au plus le reste à payer,
// journalisé). Administration et responsable académique ; la base refait le contrôle.
// Fiche et sessions : staff_formation_edit.dart (dans l'application, 10/12/2026).
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/phone_call.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../ui/dashboard.dart';
import '../ui/sectioned_list.dart';
import 'staff_formation_edit.dart';
import 'staff_formation_manage.dart';

const kFormationRoles = {'admin', 'academic_manager'};


class FormationsStaffScreen extends StatefulWidget {
  const FormationsStaffScreen({super.key});
  @override
  State<FormationsStaffScreen> createState() => _FormationsStaffScreenState();
}

class _FormationsStaffScreenState extends State<FormationsStaffScreen> {
  List<Map<String, dynamic>>? _items;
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
      final d = await AppScope.of(context).api.fn('formationStaffList');
      if (mounted) setState(() => _items = jsonList(d));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('frm_title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('frm-new'),
        onPressed: () async {
          final changed = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const FormationEditor()),
          );
          if (changed == true) await _load();
        },
        icon: const Icon(Icons.add),
        label: Text(s.t('fe_new')),
      ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: items.isEmpty
                  ? ListView(children: [EmptyState(s.t('frm_empty'), icon: Icons.school_outlined)])
                  : ListView(
 padding: const EdgeInsets.all(12),
 children: [AdaptiveListGroup(children: [for (var i = 0; i < items.length; i++) Builder(builder: (context) {
                        final f = items[i];
                        final r = jsonMap(f['registrations']);
                        final active = r.entries
                            .where((e) => e.key != 'cancelled')
                            .fold<int>(0, (a, e) => a + asInt(e.value));
                        return ListTile(
                            key: Key('frm-${f['id']}'),
                            leading: const Icon(Icons.school, color: Brand.gold),
                            title: Text('${f['title']}'),
                            subtitle: Text([
                              if (f['is_published'] != true) s.t('stk_unpublished'),
                              s.t('frm_regs', {'n': '$active'}),
                              if (asInt(r['paid']) > 0) s.t('frm_paidCount', {'n': '${asInt(r['paid'])}'}),
                            ].join(' · ')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push(
                              '/equipe/formations/${Uri.encodeComponent('${f['id']}')}',
                              extra: '${f['title']}',
                            ),
                          );
                      })])],
),
            ),
    );
  }
}

class FormationBoardScreen extends StatefulWidget {
  const FormationBoardScreen({super.key, required this.formationId, this.title});
  final String formationId;
  final String? title;
  @override
  State<FormationBoardScreen> createState() => _FormationBoardScreenState();
}

class _FormationBoardScreenState extends State<FormationBoardScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  String _filter = 'all';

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
      final d = jsonMap(await AppScope.of(context).api.fn('formationStaffBoard', {'formation_id': widget.formationId}));
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pay(Map<String, dynamic> r) async {
    final s = S.of(context);
    final rest = asInt(r['total_xof']) - asInt(r['paid_xof']);
    final v = await showDialog<(int, String, String)>(
      context: context,
      builder: (_) => _PaymentDialog(rest: rest),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('formationRecordPayment', {
        'registration_id': r['id'],
        'amount_xof': v.$1,
        'method': v.$2,
        if (v.$3.isNotEmpty) 'note': v.$3,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('frm_paymentDone'))));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? s.t('frm_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : _d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d!;
    final sessions = jsonList(d['sessions']);
    final regs = jsonList(d['registrations']);
    final shown = regs.where((r) {
      switch (_filter) {
        case 'owing':
          return r['status'] != 'cancelled' && asInt(r['paid_xof']) < asInt(r['total_xof']);
        case 'paid':
          return r['status'] == 'paid';
        default:
          return r['status'] != 'cancelled';
      }
    }).toList();
    return SectionedList(
      splitOnTitles: true,
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.payments, color: Brand.gold),
            title: Text(fcfa(context, asInt(d['collected_xof'])), key: const Key('frm-collected')),
            subtitle: Text(s.t('frm_collected')),
          ),
        ),
        const SizedBox(height: 12),
        Text(s.t('frm_sessions'), style: t.titleMedium),
        if (sessions.isEmpty) Text(s.t('frm_noSessions')),
        for (final x in sessions)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(x['status'] == 'cancelled' ? Icons.event_busy : Icons.event),
            title: Text('${x['title'] ?? s.t('frm_mode_${x['mode']}')}'),
            subtitle: Text([
              dateTime(context, DateTime.tryParse('${x['starts_at'] ?? ''}')),
              if ('${x['location'] ?? ''}'.isNotEmpty) '${x['location']}',
              if (x['seats_left'] != null) s.t('frm_seatsLeft', {'n': '${asInt(x['seats_left'])}'}),
            ].join(' · ')),
          ),
        const SizedBox(height: 12),
        Text(s.t('frm_registrations'), style: t.titleMedium),
        Wrap(
          spacing: 8,
          children: [
            for (final f in const ['all', 'owing', 'paid'])
              ChoiceChip(
                key: Key('frm-filter-$f'),
                label: Text(s.t('frm_f_$f')),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              ),
          ],
        ),
        if (shown.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(s.t('frm_noRegs'))),
        for (final r in shown)
          Card(
            child: ExpansionTile(
              key: Key('frm-reg-${r['id']}'),
              title: Text('${r['full_name'] ?? ''}'),
              subtitle: Text([
                s.t('frm_status_${r['status']}'),
                '${fcfa(context, asInt(r['paid_xof']))} / ${fcfa(context, asInt(r['total_xof']))}',
              ].join(' · ')),
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.phone),
                  title: Text('${r['phone'] ?? ''}'),
                  onTap: () => callNumber(context, '${r['phone'] ?? ''}'),
                ),
                ListTile(dense: true, leading: const Icon(Icons.email_outlined), title: Text('${r['email'] ?? ''}')),
                ListTile(dense: true, leading: const Icon(Icons.payments_outlined), title: Text(s.t('frm_plan_${r['plan']}'))),
                if (r['status'] != 'cancelled' && asInt(r['paid_xof']) < asInt(r['total_xof']))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: FilledButton.icon(
                      key: Key('frm-pay-${r['id']}'),
                      onPressed: () => _pay(r),
                      icon: const Icon(Icons.add_card),
                      label: Text(s.t('frm_recordPayment')),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: RegistrationActions(registration: r, onChanged: _load),
                ),
              ],
            ),
          ),
        FormationCodesSection(formationId: widget.formationId, codes: jsonList(d['codes']), onChanged: _load),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('frm-attestations'),
          onPressed: () => context.push('/equipe/formations/${Uri.encodeComponent(widget.formationId)}/attestations'),
          icon: const Icon(Icons.workspace_premium_outlined),
          label: Text(s.t('fat_title')),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('frm-edit'),
                onPressed: () async {
                  final changed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(builder: (_) => FormationEditor(id: widget.formationId)),
                  );
                  if (changed == true) await _load();
                },
                icon: const Icon(Icons.edit_outlined),
                label: Text(s.t('fe_edit')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('frm-sessions'),
                onPressed: () async {
                  final changed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => SessionsEditor(formationId: widget.formationId, sessions: sessions),
                    ),
                  );
                  if (changed == true) await _load();
                },
                icon: const Icon(Icons.event_note),
                label: Text(s.t('se_edit')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.rest});
  final int rest;
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  late final _amount = TextEditingController(text: widget.rest > 0 ? '${widget.rest}' : '');
  final _note = TextEditingController();
  String _method = 'on_site';
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('frm_recordPayment')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(s.t('frm_rest', {'amount': fcfa(context, widget.rest)})),
          TextField(
            key: const Key('frm-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('frm_amount')),
          ),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'on_site', label: Text(s.t('frm_onSite'))),
              ButtonSegment(value: 'transfer', label: Text(s.t('frm_transfer'))),
            ],
            selected: {_method},
            onSelectionChanged: (v) => setState(() => _method = v.first),
          ),
          TextField(
            controller: _note,
            maxLength: 500,
            decoration: InputDecoration(labelText: s.t('frm_note')),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('frm-amount-ok'),
          onPressed: () {
            final n = int.tryParse(_amount.text.replaceAll(RegExp(r'\s'), ''));
            if (n == null || n < 1 || n > widget.rest) {
              setState(() => _error = s.t('frm_amountRule'));
              return;
            }
            Navigator.pop(context, (n, _method, _note.text.trim()));
          },
          child: Text(s.t('confirm')),
        ),
      ],
    );
  }
}
