// Commandes de la boutique dans l'application (propriétaire, 08/12/2026 : back-office natif,
// en commençant par l'administrateur, et d'abord les commandes). Mêmes fonctions et mêmes
// règles que la page Commandes du site (ordersList, orderEvents, changeOrderStatus) : le serveur
// vérifie le rôle (administration et boutique), ne propose que les étapes permises
// (next_states) et refuse un passage non autorisé (paiement non vérifié, livreur en charge…).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'chat_thread.dart';
import 'staff_prep.dart';
import '../core/json.dart';
import '../core/live_sync.dart';
import '../ui/dashboard.dart';
import '../ui/sectioned_list.dart';
import 'staff_order_team.dart';

/// Filtres de la liste (ORDER_FILTERS du site).
const kOrderFilters = [
  'all',
  'received',
  'confirmed',
  'preparing',
  'shipped',
  'delivered',
  'unpaid',
  'to_refund',
  'cancelled',
];

int? orderTotal(Map<String, dynamic> o) =>
    asIntOrNull(o['total_xof']) ?? asIntOrNull(o['total']);

class StaffOrdersScreen extends StatefulWidget {
  const StaffOrdersScreen({super.key, this.query});

  /// Recherche demandée de l'extérieur (partage vers CORABEILLE, commande vocale).
  final String? query;
  @override
  State<StaffOrdersScreen> createState() => _StaffOrdersScreenState();
}

class _StaffOrdersScreenState extends State<StaffOrdersScreen>
    with SyncRefresh {
  bool _syncStarted = false;
  String _filter = 'all';
  late String _q = widget.query ?? '';
  late final _search = TextEditingController(text: widget.query ?? '');
  Timer? _debounce;
  final _items = <Map<String, dynamic>>[];
  int _page = 0;
  bool _more = false;
  bool _loading = false;
  int _total = 0;
  int _toRefund = 0;
  Object? _error;
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncStarted) {
      _syncStarted = true;
      listenSync(() => _load(reset: true), scopes: {'orders'});
    }
    if (_generation == 0) unawaited(_load(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final gen = reset ? ++_generation : _generation;
    if (reset) {
      _page = 0;
      _items.clear();
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = jsonMap(
        await AppScope.of(context).api.fn('ordersList', {
          'status': _filter,
          if (_q.trim().length >= 2) 'q': _q.trim(),
          'page': _page,
        }),
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        _items.addAll(jsonList(d['items']));
        _more = d['has_more'] == true;
        _total = asIntOrNull(d['total']) ?? _items.length;
        _toRefund = asIntOrNull(d['to_refund']) ?? 0;
        _page++;
      });
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _q = v;
      unawaited(_load(reset: true));
    });
  }

  Future<void> _open(Map<String, dynamic> o) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => StaffOrderDetail(order: o)),
    );
    if (changed == true && mounted) unawaited(_load(reset: true));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('staffOrders'))),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            const OrdersOverviewCard(),
            TextField(
              key: const Key('orders-search'),
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: s.t('ordersSearch'),
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in kOrderFilters)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        key: Key('orders-filter-$f'),
                        selected: _filter == f,
                        label: Text(
                          f == 'to_refund' && _toRefund > 0
                              ? '${s.t('of_$f')} ($_toRefund)'
                              : s.t('of_$f'),
                        ),
                        onSelected: (_) {
                          setState(() => _filter = f);
                          unawaited(_load(reset: true));
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_error != null && _items.isEmpty)
              ErrorState(_error!, onRetry: () => _load(reset: true))
            else ...[
              if (!_loading || _items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    s.t('ordersCount', {'n': '$_total'}),
                    key: const Key('orders-count'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (!_loading && _items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(s.t('ordersEmpty'), textAlign: TextAlign.center),
                ),
              if (_items.isNotEmpty)
                AdaptiveListGroup(children: [for (final o in _items) _OrderTile(order: o, onTap: () => _open(o))]),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_more)
                TextButton(
                  key: const Key('orders-more'),
                  onPressed: _load,
                  child: Text(s.t('loadMore')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order, required this.onTap});
  final Map<String, dynamic> order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final o = order;
    final paid = o['payment_verified'] == true;
    return ListTile(
        key: Key('order-${o['id']}'),
        onTap: onTap,
        title: Text(
          '${o['order_number'] ?? o['id']} · ${o['customer_name'] ?? ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Badge(s.t('st_${o['status'] ?? 'received'}')),
            _Badge(
              paid ? s.t('paidVerified') : s.t('paidNot'),
              warn: !paid && o['status'] != 'cancelled',
            ),
            if (o['stage_late'] == true) _Badge(s.t('orderLate'), warn: true),
            if (o['payment_issue'] != null && o['refund_done_at'] == null)
              _Badge(s.t('of_to_refund'), warn: true),
            Text(
              dateTime(context, DateTime.tryParse('${o['created_at'] ?? ''}')),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        trailing: Text(
          fcfa(context, orderTotal(o)),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.warn = false});
  final String text;
  final bool warn;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: warn
          ? Theme.of(context).colorScheme.errorContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(Radii.m),
    ),
    child: Text(text, style: Theme.of(context).textTheme.labelSmall),
  );
}

/// Fiche d'une commande : client, articles, montants, journal, étapes permises.
class StaffOrderDetail extends StatefulWidget {
  const StaffOrderDetail({super.key, required this.order});
  final Map<String, dynamic> order;
  @override
  State<StaffOrderDetail> createState() => _StaffOrderDetailState();
}

class _StaffOrderDetailState extends State<StaffOrderDetail> {
  Future<List<Map<String, dynamic>>>? _events;
  bool _busy = false;
  bool _changed = false;
  late Map<String, dynamic> _o = widget.order;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _events ??= _loadEvents();
  }

  Future<List<Map<String, dynamic>>> _loadEvents() async => jsonList(
    await AppScope.of(context).api.fn('orderEvents', {'id': '${_o['id']}'}),
  );

  Future<void> _move(String next) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('orderMoveTitle', {'state': s.t('st_$next')})),
        content: Text(s.t('orderMoveText')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            key: const Key('order-move-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(s.t('confirm')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await AppScope.of(context).api.fn('changeOrderStatus', {
        'id': '${_o['id']}',
        'status': next,
      });
      _changed = true;
      if (!mounted) return;
      setState(() {
        _o = {..._o, 'status': next, 'next_states': const []};
        _events = _loadEvents();
      });
      messenger?.showSnackBar(
        SnackBar(content: Text(s.t('orderMoved', {'state': s.t('st_$next')}))),
      );
    } catch (e) {
      if (mounted) {
        messenger?.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final o = _o;
    final lines = jsonList(o['lines']);
    final next = [for (final x in (o['next_states'] as List? ?? const [])) '$x'];
    final address = jsonMap(o['shipping_address']);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${o['order_number'] ?? s.t('staffOrders')}')),
        body: SectionedList(
          splitOnTitles: true,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Badge(s.t('st_${o['status'] ?? 'received'}')),
                _Badge(
                  o['payment_verified'] == true ? s.t('paidVerified') : s.t('paidNot'),
                  warn: o['payment_verified'] != true,
                ),
                if (o['stage_late'] == true) _Badge(s.t('orderLate'), warn: true),
                if (o['units_ready'] == false) _Badge(s.t('unitsToScan'), warn: true),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, kind) in const [('order', ChatKind.orderStaff), ('delivery', ChatKind.deliveryStaff)])
                  OutlinedButton.icon(
                    key: Key('order-chat-$k'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ChatThreadScreen(kind: kind, id: '${o['id']}', label: '${o['order_number'] ?? ''}'),
                    )),
                    icon: Icon(k == 'order' ? Icons.forum_outlined : Icons.delivery_dining_outlined),
                    label: Text(s.t('ch_$k')),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            PrepSection(orderId: '${o['id']}'),
            OrderTeamSection(order: o, onChanged: () => Navigator.pop(context, true)),
            const SizedBox(height: 16),
            Text(s.t('customer'), style: t.titleMedium),
            Text('${o['customer_name'] ?? ''}', key: const Key('order-customer')),
            if ('${o['customer_phone'] ?? ''}'.isNotEmpty) Text('${o['customer_phone']}'),
            if ('${o['customer_email'] ?? ''}'.isNotEmpty) Text('${o['customer_email']}'),
            const SizedBox(height: 12),
            Text(s.t('deliveryMode'), style: t.titleMedium),
            Text(
              [
                s.t('dm_${o['delivery_mode'] ?? 'delivery'}'),
                if ('${o['delivery_zone_name'] ?? ''}'.isNotEmpty) '${o['delivery_zone_name']}',
                if (o['delivery_status'] != null) s.t('courierInCharge'),
              ].join(' · '),
            ),
            for (final k in ['address', 'city', 'district', 'landmark'])
              if ('${address[k] ?? ''}'.isNotEmpty) Text('${address[k]}'),
            const SizedBox(height: 12),
            Text(s.t('items'), style: t.titleMedium),
            for (final l in lines)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${l['product_name'] ?? l['name'] ?? ''}'),
                subtitle: Text('× ${l['quantity'] ?? 1}'),
                trailing: Text(
                  fcfa(context, asIntOrNull(l['line_total_xof']) ?? asIntOrNull(l['unit_price_xof'])),
                ),
              ),
            const Divider(),
            _Line(s.t('subtotal'), fcfa(context, asIntOrNull(o['subtotal_xof']))),
            _Line(s.t('shipping'), fcfa(context, asIntOrNull(o['shipping_xof']) ?? asIntOrNull(o['delivery_fee_xof']))),
            _Line(s.t('total'), fcfa(context, orderTotal(o)), bold: true),
            if ('${o['notes'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(s.t('orderNotes'), style: t.titleMedium),
              Text('${o['notes']}'),
            ],
            const SizedBox(height: 20),
            if (next.isNotEmpty) ...[
              Text(s.t('orderNext'), style: t.titleMedium),
              const SizedBox(height: 8),
              for (final n in next)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: n == 'cancelled'
                      ? OutlinedButton(
                          key: Key('order-move-$n'),
                          onPressed: _busy ? null : () => _move(n),
                          child: Text(s.t('orderCancel')),
                        )
                      : FilledButton(
                          key: Key('order-move-$n'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _busy ? null : () => _move(n),
                          child: Text(s.t('orderMoveTo', {'state': s.t('st_$n')})),
                        ),
                ),
            ] else if (o['status'] != 'delivered' && o['status'] != 'cancelled')
              Text(s.t('orderNoMove'), style: t.bodySmall),
            const SizedBox(height: 20),
            Text(s.t('orderHistory'), style: t.titleMedium),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _events,
              builder: (context, snap) {
                if (snap.hasError) return Text(errorText(context, snap.error!));
                final ev = snap.data;
                if (ev == null) return const LinearProgressIndicator();
                if (ev.isEmpty) return Text(s.t('orderNoHistory'));
                return Column(
                  children: [
                    for (final e in ev)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history, color: Brand.gold),
                        title: Text(
                          '${e['previous_status'] == null ? '' : '${s.t('st_${e['previous_status']}')} → '}${s.t('st_${e['next_status']}')}',
                        ),
                        subtitle: Text(
                          [
                            dateTime(context, DateTime.tryParse('${e['created_at'] ?? ''}')),
                            if ('${e['reason'] ?? ''}'.isNotEmpty) '${e['reason']}',
                          ].join(' · '),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;
  @override
  Widget build(BuildContext context) {
    final style = bold ? const TextStyle(fontWeight: FontWeight.bold) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}
