// Commandes, travail de l'équipe : vue d'ensemble, personne chargée, notes internes, acompte et
// reste à payer, traçabilité par lot ou référence, réception au dépôt, retraits des livreurs.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';
import 'order_delivery.dart' show DeliveryProofs;

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');

/// Nombre de commandes par étape et ventes encaissées.
class OrdersOverviewCard extends StatelessWidget {
  const OrdersOverviewCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async => jsonMap(await api.fn('ordersOverview')),
      builder: (context, d, _) {
        final counts = jsonMap(d['counts']);
        final sales = jsonMap(d['sales']);
        if (counts.isEmpty && sales.isEmpty) return const [];
        return [
          KpiGrid(items: [
            for (final k in const ['received', 'confirmed', 'preparing', 'shipped'])
              if (counts[k] != null) Kpi(id: 'oo-$k', label: s.t('st_$k'), value: '${asInt(counts[k])}', icon: Icons.receipt_long_outlined),
            if (sales.isNotEmpty) ...[
              Kpi(id: 'oo-today', label: s.t('oo_today', {'n': '${asInt(sales['today_orders'])}'}), value: fcfa(context, asInt(sales['today'])), icon: Icons.today),
              Kpi(id: 'oo-week', label: s.t('oo_week', {'n': '${asInt(sales['week_orders'])}'}), value: fcfa(context, asInt(sales['week'])), icon: Icons.date_range),
            ],
          ]),
          const SizedBox(height: 8),
        ];
      },
    );
  }
}

/// Fiche d'une commande : personne chargée, notes internes, reste à payer et photos du livreur.
class OrderTeamSection extends StatelessWidget {
  const OrderTeamSection({super.key, required this.order, this.onChanged});
  final Map<String, dynamic> order;
  final VoidCallback? onChanged;

  String get _id => '${order['id']}';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _balance(context),
      RemoteSection<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('orderTeam', {'id': _id})),
        builder: (context, d, reload) => d['ready'] == true ? _team(context, d, reload) : const [],
      ),
      DeliveryProofs(call: 'deliveryProofsStaff', orderId: _id),
    ],
  );

  List<Widget> _team(BuildContext context, Map<String, dynamic> d, Future<void> Function() reload) {
    final s = S.of(context);
    final people = jsonList(d['assignees']);
    final who = people.where((p) => p['id'] == d['assigned_to']).map((p) => '${p['name']}').firstOrNull;
    return [
      ListGroup(
        title: s.t('ot_title'),
        children: [
          CompactTile(
            key: const Key('ot-assign'),
            icon: Icons.assignment_ind_outlined,
            title: s.t('ot_assigned'),
            subtitle: who ?? s.t('ot_nobody'),
            onTap: () async {
              final v = await askSheet(context, title: s.t('ot_assigned'), fields: [
                AskField('who', s.t('ot_person'), kind: AskKind.choice, initial: d['assigned_to'] ?? '', options: [
                  ('', s.t('ot_nobody')),
                  for (final p in people) ('${p['id']}', p['me'] == true ? s.t('ot_me', {'n': '${p['name']}'}) : '${p['name']}'),
                ]),
              ]);
              if (v == null || !context.mounted) return;
              final a = '${v['who'] ?? ''}';
              if (await runAction(context, (api) => api.fn('orderAssign', {'id': _id, 'assignee': a.isEmpty ? null : a}), done: s.t('rs_done'))) await reload();
            },
          ),
          for (final n in jsonList(d['notes']))
            CompactTile(
              icon: Icons.sticky_note_2_outlined,
              title: '${n['body'] ?? ''}',
              subtitle: '${n['author'] ?? ''} · ${dateTime(context, _date(n['created_at']))}',
            ),
          CompactTile(
            key: const Key('ot-note'),
            icon: Icons.add_comment_outlined,
            title: s.t('ot_addNote'),
            subtitle: s.t('ot_private'),
            onTap: () async {
              final v = await askSheet(context, title: s.t('ot_addNote'), intro: s.t('ot_private'), fields: [AskField('body', s.t('ot_note'), kind: AskKind.lines, max: 2000)]);
              if (v == null || !context.mounted) return;
              if (await runAction(context, (api) => api.fn('orderNoteAdd', {'id': _id, 'body': v['body']}), done: s.t('rs_done'))) await reload();
            },
          ),
        ],
      ),
    ];
  }

  Widget _balance(BuildContext context) {
    final s = S.of(context);
    final due = asInt(order['balance_xof']);
    if (due <= 0) return const SizedBox.shrink();
    final paid = order['balance_paid_at'] != null;
    final verified = order['payment_verified'] == true;
    final status = '${order['status']}';
    return ListGroup(
      title: s.t('ob_title'),
      children: [
        CompactTile(
          icon: paid ? Icons.check_circle_outline : Icons.account_balance_wallet_outlined,
          title: s.t('ob_summary', {'a': fcfa(context, asInt(order['deposit_xof'])), 'b': fcfa(context, due)}),
          subtitle: paid
              ? s.t('ob_paid')
              : order['balance_due_at'] != null
                  ? s.t('ob_askedUntil', {'d': dateTime(context, _date(order['balance_due_at']))})
                  : order['balance_requested_at'] != null
                      ? s.t('ob_asked')
                      : null,
        ),
        if (!paid && verified && order['balance_requested_at'] == null && const {'confirmed', 'preparing'}.contains(status))
          Padding(
            padding: const EdgeInsets.all(8),
            child: ActionButton(
              key: const Key('ob-request'),
              label: s.t('ob_request'),
              icon: Icons.send_outlined,
              onPressed: () async {
                if (await runAction(context, (api) => api.fn('orderBalanceRequest', {'order_id': _id}), done: s.t('rs_sent'))) onChanged?.call();
              },
            ),
          ),
        if (!paid && verified && status != 'cancelled')
          Padding(
            padding: const EdgeInsets.all(8),
            child: ActionButton(
              key: const Key('ob-collect'),
              label: s.t('ob_collect'),
              icon: Icons.point_of_sale,
              style: ActionStyle.filled,
              onPressed: () async {
                final v = await askSheet(context, title: s.t('ob_collect'), confirm: s.t('rs_confirm'), fields: [
                  AskField('method', s.t('ob_method'), kind: AskKind.choice, initial: 'cash', options: [('cash', s.t('ob_cash')), ('mobile_money', s.t('ob_momo'))]),
                  AskField('reference', s.t('ob_ref'), required: false, max: 120, help: s.t('ob_refHelp')),
                ]);
                if (v == null || !context.mounted) return;
                if (v['method'] == 'mobile_money' && v['reference'] == null) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('ob_refHelp'))));
                  return;
                }
                if (await runAction(context, (api) => api.fn('orderBalanceCollect', {'order_id': _id, ...v}), done: s.t('rs_done'))) onChanged?.call();
              },
            ),
          ),
      ],
    );
  }
}

// ── Préparation : lot ou référence ───────────────────────────────────────────────────────────

final _lotCode = RegExp(r'^L\d{6}-[A-Z0-9]{2,12}-\d{3,}$', caseSensitive: false);

/// Nature d'un code scanné : 'unit' (pot numéroté), 'lot' ou 'ref' (référence du produit).
(String, String) classifyScan(String raw) {
  final v = raw.trim();
  if (_lotCode.hasMatch(v)) return ('lot', v.toUpperCase());
  if (RegExp(r'^REF:', caseSensitive: false).hasMatch(v)) return ('ref', v.substring(4).trim());
  final m = RegExp(r'/boutique/([^/?#]+)').firstMatch(v);
  if (m != null) return ('ref', Uri.decodeComponent(m.group(1)!));
  return ('unit', v);
}

int traceRemaining(Map<String, dynamic> it) {
  final q = asInt(it['quantity']);
  if (it['mode'] == 'lot') return q - jsonList(it['picks']).fold<int>(0, (n, k) => n + asInt(k['quantity']));
  if (it['mode'] == 'reference') return q - asInt(it['checked']);
  return 0;
}

/// Lignes préparées par lot ou par référence, avec retrait d'un prélèvement et décision sur un
/// problème signalé. `state` est la réponse de prepState.
class PrepTrace extends StatelessWidget {
  const PrepTrace({super.key, required this.state, required this.onChanged, this.canResolve = false});
  final Map<String, dynamic> state;

  /// Décider d'un problème signalé : gestionnaires de la traçabilité seulement.
  final bool canResolve;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final lines = [for (final i in jsonList(state['items'])) if (i['mode'] == 'lot' || i['mode'] == 'reference') i];
    final issues = [for (final x in jsonList(state['issues'])) if (x['resolved_at'] == null) x];
    final resolve = canResolve;
    if (lines.isEmpty && (issues.isEmpty || !resolve)) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lines.isNotEmpty)
          ListGroup(
            title: s.t('ptc_title'),
            children: [
              for (final i in lines) ...[
                CompactTile(
                  icon: traceRemaining(i) <= 0 ? Icons.check_circle_outline : Icons.qr_code_scanner,
                  title: '${i['product_name'] ?? i['name'] ?? i['sku'] ?? ''}',
                  subtitle: s.t('ptc_${i['mode']}'),
                  trailing: Text('${asInt(i['quantity']) - traceRemaining(i)} / ${asInt(i['quantity'])}'),
                ),
                for (final k in jsonList(i['picks']))
                  CompactTile(
                    icon: Icons.subdirectory_arrow_right,
                    title: '${k['code']} × ${asInt(k['quantity'])}',
                    subtitle: k['best_before'] == null ? null : s.t('ptc_before', {'d': dateTime(context, _date(k['best_before']), time: false)}),
                    trailing: IconButton(
                      key: Key('pt-unpick-${k['id']}'),
                      tooltip: s.t('ptc_unpick', {'c': '${k['code']}'}),
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () async {
                        if (await runAction(context, (api) => api.fn('prepUnpickLot', {'pick_id': '${k['id']}'}))) await onChanged();
                      },
                    ),
                  ),
              ],
            ],
          ),
        if (resolve)
          for (final x in issues)
            ActionButton(
              key: Key('pt-resolve-${x['id']}'),
              label: '${s.t('ptc_resolve')} · ${s.t('pp_r_${x['reason']}')}',
              icon: Icons.gavel_outlined,
              onPressed: () async {
                final v = await askSheet(context, title: s.t('ptc_resolve'), fields: [AskField('resolution', s.t('ptc_decision'), kind: AskKind.lines, min: 3, max: 1000)]);
                if (v == null || !context.mounted) return;
                if (await runAction(context, (api) => api.fn('prepResolveIssue', {'issue_id': '${x['id']}', ...v}), done: s.t('rs_done'))) await onChanged();
              },
            ),
      ],
    );
  }
}

/// Demande la quantité puis enregistre le lot ou la référence scannée. Vrai si le serveur accepte.
Future<bool> pickTraced(BuildContext context, {required String orderId, required String kind, required String code}) async {
  final s = S.of(context);
  final v = await askSheet(context, title: s.t(kind == 'lot' ? 'ptc_lotScanned' : 'ptc_refScanned', {'c': code}), confirm: s.t('rs_confirm'), fields: [
    AskField('quantity', s.t('ptc_qty'), kind: AskKind.number, initial: 1, min: 1, max: 10000),
  ]);
  if (v == null || !context.mounted) return false;
  return runAction(context, (api) => api.fn(kind == 'lot' ? 'prepPickLot' : 'prepCheckRef', {'order_id': orderId, 'code': code, 'quantity': v['quantity']}), done: s.t('rs_done'));
}

// ── Dépôt et livreurs ────────────────────────────────────────────────────────────────────────

/// Collectes arrivant au dépôt : le code montré par le livreur confirme la réception.
class DepotReceptionSection extends StatelessWidget {
  const DepotReceptionSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(jsonMap(await api.fn('collectionsForDepot', {}))['runs']),
      every: (_) => const Duration(seconds: 30),
      builder: (context, runs, reload) => [
        if (runs.isNotEmpty)
          ListGroup(
            title: s.t('de_title'),
            children: [
              for (final r in runs)
                CompactTile(
                  key: Key('de-${r['id']}'),
                  icon: r['status'] == 'collected' ? Icons.move_to_inbox_outlined : Icons.local_shipping_outlined,
                  title: '${r['order_number'] ?? ''} · ${r['pickup_label'] ?? ''}',
                  subtitle: [
                    s.has('de_s_${r['status']}') ? s.t('de_s_${r['status']}') : '${r['status']}',
                    if (r['courier_name'] != null) '${r['courier_name']}',
                  ].join(' · '),
                  trailing: r['status'] == 'collected' ? const Icon(Icons.pin_outlined) : null,
                  onTap: r['status'] != 'collected'
                      ? null
                      : () async {
                          final v = await askSheet(context, title: s.t('de_title'), confirm: s.t('rs_confirm'), fields: [AskField('code', s.t('de_code'), min: 6, max: 6)]);
                          if (v == null || !context.mounted) return;
                          if (await runAction(context, (api) => api.fn('collectionReceiveAtDepot', {'run_id': '${r['id']}', ...v}), done: s.t('de_done'))) await reload();
                        },
                ),
            ],
          ),
      ],
    );
  }
}

/// Retraits demandés par les livreurs : accepter, ou refuser avec une raison qu'ils verront.
class PayoutRequestsSection extends StatelessWidget {
  const PayoutRequestsSection({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(await api.fn('courierPayoutRequests', {})),
      builder: (context, list, reload) {
        Future<void> send(Map<String, dynamic> body) async {
          if (await runAction(context, (api) => api.fn('courierPayoutReview', body), done: s.t('rs_done'))) {
            await reload();
            onChanged?.call();
          }
        }

        return [
          if (list.isNotEmpty) SectionTitle(s.t('pr_title', {'n': '${list.length}'})),
          for (final r in list)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${r['name'] ?? '—'} · ${fcfa(context, asInt(r['amount_xof']))}', style: Theme.of(context).textTheme.titleMedium),
                    Text(s.t('pr_meta', {
                      'd': dateTime(context, _date(r['requested_at'])),
                      'p': '${r['phone_tail'] ?? '—'}',
                      'b': fcfa(context, asInt(r['balance_xof'])),
                    })),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionButton(
                          key: Key('pr-yes-${r['id']}'),
                          label: s.t('pr_approve'),
                          style: ActionStyle.filled,
                          onPressed: () async {
                            final ok = await askSheet(context, title: s.t('pr_approve'), intro: s.t('pr_ask', {'a': fcfa(context, asInt(r['amount_xof'])), 'n': '${r['name'] ?? ''}'}), confirm: s.t('rs_confirm'));
                            if (ok != null && context.mounted) await send({'id': '${r['id']}', 'approve': true});
                          },
                        ),
                        ActionButton(
                          key: Key('pr-no-${r['id']}'),
                          label: s.t('pr_refuse'),
                          onPressed: () async {
                            final v = await askSheet(context, title: s.t('pr_refuse'), danger: true, confirm: s.t('pr_refuse'), fields: [AskField('reason', s.t('pr_reason'), min: 3, max: 300)]);
                            if (v != null && context.mounted) await send({'id': '${r['id']}', 'approve': false, ...v});
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ];
      },
    );
  }
}
