// Taxes retenues sur les ventes des producteurs : préparer les reversements du mois, annuler avant
// paiement, déposer la quittance de l'administration. Réservé à l'administration et au comptable.
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';
import '../ui/doc_view.dart';

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');
const _types = {'application/pdf', 'image/jpeg', 'image/png', 'image/webp'};

String _who(Map<String, dynamic> r) {
  final p = jsonMap(r['producer']);
  return '${jsonMap(p['fiscal'])['legal_name'] ?? p['name'] ?? '—'}';
}

class ProducerTaxesBoardScreen extends StatefulWidget {
  const ProducerTaxesBoardScreen({super.key});
  @override
  State<ProducerTaxesBoardScreen> createState() => _ProducerTaxesBoardScreenState();
}

class _ProducerTaxesBoardScreenState extends State<ProducerTaxesBoardScreen> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now().toUtc().add(const Duration(hours: 1));
    _month = DateTime.utc(n.year, n.month);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final key = DateFormat('yyyy-MM').format(_month);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ptb_title'))),
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(tooltip: s.t('chi_prev'), onPressed: () => setState(() => _month = DateTime.utc(_month.year, _month.month - 1)), icon: const Icon(Icons.chevron_left)),
              Flexible(child: Text(DateFormat.yMMMM(s.lang).format(_month), style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center)),
              IconButton(tooltip: s.t('chi_nextMonth'), onPressed: () => setState(() => _month = DateTime.utc(_month.year, _month.month + 1)), icon: const Icon(Icons.chevron_right)),
            ],
          ),
          Expanded(
            child: RemotePage<Map<String, dynamic>>(
              key: ValueKey(key),
              load: (api) async => jsonMap(await api.fn('ptaxBoard', {'month': key})),
              builder: (context, d, reload) {
                final due = jsonList(d['to_remit']);
                final missed = jsonList(d['not_withheld']);
                final list = jsonList(d['remittances']);
                Future<void> prepare([String? producer]) async {
                  if (await runAction(context, (api) => api.fn('ptaxPrepare', {'month': key, 'producer_id': ?producer}), done: s.t('rs_done'))) await reload();
                }

                return [
                  Text(s.t('ptb_help')),
                  SectionTitle(
                    s.t('ptb_due'),
                    trailing: due.isEmpty ? null : ActionButton(key: const Key('ptb-all'), label: s.t('ptb_all'), onPressed: prepare),
                  ),
                  if (due.isEmpty) Text(s.t('ptb_nothing')),
                  for (final r in due)
                    Card(
                      child: ListTile(
                        title: Text(_who(r)),
                        subtitle: Text(fcfa(context, asInt(r['total_xof']))),
                        trailing: ActionButton(key: Key('ptb-prepare-${r['producer_id']}'), label: s.t('ptb_prepare'), onPressed: () => prepare('${r['producer_id']}')),
                      ),
                    ),
                  if (missed.isNotEmpty) ...[
                    SectionTitle(s.t('ptx_notWithheld')),
                    for (final r in missed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_who(r)),
                        subtitle: Text([
                          for (final e in jsonMap(r['counts']).entries) '${s.has('ptx_reason_${e.key}') ? s.t('ptx_reason_${e.key}') : e.key} (${e.value})',
                        ].join(' ; ')),
                      ),
                  ],
                  SectionTitle(s.t('ptx_remittances')),
                  if (list.isEmpty) Text(s.t('ptx_noRemittance')),
                  for (final r in list) _remittance(context, r, reload),
                ];
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _remittance(BuildContext context, Map<String, dynamic> r, Future<void> Function() reload) {
    final s = S.of(context);
    final id = '${r['id']}';
    return Card(
      key: Key('ptb-$id'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${_who(r)} · ${fcfa(context, asInt(r['total_xof']))}', style: Theme.of(context).textTheme.titleMedium),
            Text(s.has('ptx_st_${r['status']}') ? s.t('ptx_st_${r['status']}') : '${r['status']}'),
            Text([for (final l in jsonList(r['lines'])) '${l['label']} ${fcfa(context, asInt(l['amount_xof']))}'].join(' · ')),
            if (r['status'] == 'paid') Text(s.t('ptb_paidOn', {'d': dateTime(context, _date(r['paid_at']), time: false), 'r': '${r['paid_reference'] ?? '—'}'})),
            if (r['status'] == 'cancelled' && '${r['cancel_reason'] ?? ''}'.isNotEmpty) Text('${r['cancel_reason']}'),
            Wrap(
              spacing: 8,
              children: [
                if (r['has_receipt'] == true)
                  ActionButton(
                    label: s.t('ptx_receipt'),
                    icon: Icons.description_outlined,
                    onPressed: () => runAction(context, (api) async {
                      final u = jsonMap(await api.fn('ptaxReceiptUrl', {'id': id}));
                      if (context.mounted) await openDoc(context, '${u['url']}');
                    }),
                  ),
                if (r['status'] == 'prepared') ...[
                  ActionButton(key: Key('ptb-paid-$id'), label: s.t('ptb_markPaid'), style: ActionStyle.filled, onPressed: () => _pay(context, id, reload)),
                  ActionButton(
                    key: Key('ptb-cancel-$id'),
                    label: s.t('cancel'),
                    style: ActionStyle.text,
                    onPressed: () async {
                      final v = await askSheet(context, title: s.t('ptb_cancel'), danger: true, confirm: s.t('rs_confirm'), fields: [AskField('reason', s.t('qt_reason'), min: 3, max: 300)]);
                      if (v == null || !context.mounted) return;
                      if (await runAction(context, (api) => api.fn('ptaxCancel', {'id': id, ...v}), done: s.t('rs_done'))) await reload();
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pay(BuildContext context, String id, Future<void> Function() reload) async {
    final s = S.of(context);
    final v = await askSheet(context, title: s.t('ptb_markPaid'), intro: s.t('ptb_payHelp'), confirm: s.t('ptb_chooseReceipt'), fields: [
      AskField('via', s.t('ptb_via'), kind: AskKind.choice, initial: 'bank', options: [for (final x in const ['bank', 'momo', 'cash']) (x, s.t('ptb_via_$x'))]),
      AskField('reference', s.t('ptb_ref'), min: 3, max: 120),
    ]);
    if (v == null || !context.mounted) return;
    final m = await pickMedia(context, allowed: _types, maxBytes: 10 * 1024 * 1024);
    if (m == null || !context.mounted) return;
    final ok = await runAction(context, (api) async {
      final slot = jsonMap(await api.fn('ptaxReceiptSlot', {'id': id, 'content_type': m.type}));
      await uploadToSlot(api, slot, m);
      await api.fn('ptaxMarkPaid', {'id': id, 'receipt': '${slot['uri']}', ...v});
    }, done: s.t('ptb_paidOk'));
    if (ok) await reload();
  }
}
