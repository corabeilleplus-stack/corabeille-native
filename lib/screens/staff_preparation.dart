// Préparation des commandes dans l'application (propriétaire, 09/12/2026 : espace équipe natif,
// rôle par rôle). Mêmes fonctions que /admin/preparation du site : listPreparableOrders,
// orderAllocation, allocateUnit (le pot scanné est rattaché à la commande : contrôles de stock,
// de lot rappelé et de produit en base), unallocateUnit, preparationShip. Rôles : administration,
// boutique, opérations (PREPARATION_ROLES) ; le serveur refait le contrôle à chaque appel.
import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/scan_target.dart' show formatSerial;
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'staff_space.dart' show AdminOnly, openOnSite;

const kPreparationRoles = {'admin', 'shop_manager', 'operations_manager'};

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];
int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

class PreparationListScreen extends StatefulWidget {
  const PreparationListScreen({super.key});
  @override
  State<PreparationListScreen> createState() => _PreparationListScreenState();
}

class _PreparationListScreenState extends State<PreparationListScreen> {
  List<Map<String, dynamic>>? _orders;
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
    setState(() => _error = null);
    try {
      final d = await AppScope.of(context).api.fn('listPreparableOrders');
      if (mounted) setState(() => _orders = _list(d));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final orders = _orders;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('prep_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : orders == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: orders.isEmpty
                  ? ListView(children: [EmptyState(s.t('prep_empty'), icon: Icons.inventory_2_outlined)])
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: orders.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final o = orders[i];
                        final preparing = o['status'] == 'preparing';
                        return Card(
                          child: ListTile(
                            key: Key('prep-${o['order_number']}'),
                            leading: Icon(
                              preparing ? Icons.inventory : Icons.inventory_2_outlined,
                              color: preparing ? Brand.gold : null,
                            ),
                            title: Text('${o['order_number']} · ${o['customer_name'] ?? ''}'),
                            subtitle: Text([
                              preparing ? s.t('prep_inProgress') : s.t('prep_toStart'),
                              if (o['delivery_mode'] == 'pickup') s.t('prep_pickup'),
                              if ('${o['delivery_zone_name'] ?? ''}'.isNotEmpty) '${o['delivery_zone_name']}',
                              dateTime(context, DateTime.tryParse('${o['created_at'] ?? ''}')),
                            ].join(' · ')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              await context.push('/equipe/preparation/${o['id']}');
                              if (mounted) unawaited(_load());
                            },
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class PreparationScreen extends StatefulWidget {
  const PreparationScreen({super.key, required this.orderId, this.camera = true});
  final String orderId;

  /// Faux dans les essais (pas de caméra).
  final bool camera;
  @override
  State<PreparationScreen> createState() => _PreparationScreenState();
}

class _PreparationScreenState extends State<PreparationScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _scanning = false;
  bool _busy = false;
  MobileScannerController? _cam;
  final _manual = TextEditingController();

  /// Dernier résultat de scan (vert : rattaché ; rouge : refusé, avec la raison du serveur).
  (bool, String)? _last;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    unawaited(_cam?.dispose());
    _manual.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = _map(await AppScope.of(context).api.fn('orderAllocation', {'order_id': widget.orderId}));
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

  Future<void> _scan(String raw) async {
    final code = raw.trim();
    if (code.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final r = _map(await AppScope.of(context).api.fn('allocateUnit', {
        'order_id': widget.orderId,
        'scanned': code,
      }));
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      final s = S.of(context);
      setState(() => _last = (
        true,
        r['replayed'] == true
            ? s.t('prep_already', {'serial': formatSerial('${r['serial']}')})
            : s.t('prep_added', {'serial': formatSerial('${r['serial']}')}),
      ));
      _manual.clear();
      await _load();
    } catch (e) {
      unawaited(HapticFeedback.heavyImpact());
      if (mounted) setState(() => _last = (false, errorText(context, e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String serial) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.t('prep_removeTitle')),
        content: Text(formatSerial(serial)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(s.t('prep_remove'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.fn('unallocateUnit', {'order_id': widget.orderId, 'serial': serial});
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  Future<void> _ship() async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn('preparationShip', {'order_id': widget.orderId});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('prep_shipped'))));
      context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  void _toggleCamera() {
    setState(() {
      _scanning = !_scanning;
      if (_scanning && widget.camera) {
        _cam ??= MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
          formats: const [BarcodeFormat.qrCode, BarcodeFormat.dataMatrix, BarcodeFormat.code128],
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final order = _map(_d?['order']);
    return Scaffold(
      appBar: AppBar(title: Text(order['order_number'] == null ? s.t('prep_title') : '${order['order_number']}')),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    if (_error != null && _d == null) return Center(child: ErrorState(_error!, onRetry: _load));
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final order = _map(d['order']);
    final items = _list(d['items']);
    final advice = _map(d['advice']);
    final lotOf = _map(d['lot_of_serial']);
    final complete = d['complete'] == true;
    final finish = '${d['finish'] ?? 'none'}';
    final cam = _cam;
    return Column(
      children: [
        if (_scanning)
          SizedBox(
            height: 220,
            child: cam == null
                ? const ColoredBox(color: Colors.black)
                : MobileScanner(
                    controller: cam,
                    onDetect: (c) {
                      for (final b in c.barcodes) {
                        final v = b.rawValue;
                        if (v != null && v.isNotEmpty) {
                          unawaited(_scan(v));
                          return;
                        }
                      }
                    },
                  ),
          ),
        if (_last != null)
          Material(
            color: _last!.$1 ? const Color(0xFFEAF6EC) : const Color(0xFFFDECEA),
            child: ListTile(
              key: const Key('prep-last'),
              dense: true,
              leading: Icon(
                _last!.$1 ? Icons.check_circle : Icons.error,
                color: _last!.$1 ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
              ),
              title: Text(_last!.$2, style: const TextStyle(color: Colors.black87)),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                Text('${order['customer_name'] ?? ''}', style: t.titleMedium),
                if ('${order['shipping_address'] ?? ''}'.isNotEmpty) Text('${order['shipping_address']}'),
                if ('${order['notes'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${s.t('prep_note')} ${order['notes']}', style: t.bodySmall),
                  ),
                const SizedBox(height: 12),
                for (final it in items) _item(context, it, _list(advice[it['product_id']]), lotOf),
                const SizedBox(height: 12),
                if (complete) _finish(context, finish) else Text(s.t('prep_scanAll'), style: t.bodySmall),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              children: [
                IconButton.filled(
                  key: const Key('prep-camera'),
                  tooltip: s.t('scanTitle'),
                  onPressed: _toggleCamera,
                  icon: Icon(_scanning ? Icons.videocam_off : Icons.qr_code_scanner),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('prep-manual'),
                    controller: _manual,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(hintText: s.t('scanManual')),
                    onSubmitted: _scan,
                  ),
                ),
                IconButton(
                  key: const Key('prep-go'),
                  tooltip: s.t('scanGo'),
                  onPressed: _busy ? null : () => _scan(_manual.text),
                  icon: const Icon(Icons.add_task),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _item(
    BuildContext context,
    Map<String, dynamic> it,
    List<Map<String, dynamic>> lots,
    Map<String, dynamic> lotOf,
  ) {
    final s = S.of(context);
    final qty = _int(it['quantity']);
    final done = _int(it['allocated']);
    final tracked = it['tracked'] == true;
    final serials = [for (final x in (it['serials'] as List? ?? const [])) '$x'];
    final full = !tracked || done >= qty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(full ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: full ? const Color(0xFF2E7D32) : null),
                const SizedBox(width: 8),
                Expanded(child: Text('${it['product_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600))),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(tracked ? '$done / $qty' : '× $qty'),
                ),
              ],
            ),
            if (!tracked)
              Text(s.t('prep_notTracked'), style: Theme.of(context).textTheme.bodySmall),
            if (tracked && !full && lots.isNotEmpty)
              Text(
                s.t('prep_advice', {'lot': '${lots.first['code']}'}),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: goldText(context)),
              ),
            for (final serial in serials)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(formatSerial(serial)),
                subtitle: _map(lotOf[serial])['code'] == null ? null : Text('${s.t('verifyLot')} ${_map(lotOf[serial])['code']}'),
                trailing: IconButton(
                  tooltip: s.t('prep_remove'),
                  onPressed: () => _remove(serial),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _finish(BuildContext context, String finish) {
    final s = S.of(context);
    switch (finish) {
      case 'ship':
      case 'pickup':
        return FilledButton.icon(
          key: const Key('prep-ship'),
          onPressed: _ship,
          icon: Icon(finish == 'pickup' ? Icons.storefront : Icons.local_shipping),
          label: Text(finish == 'pickup' ? s.t('prep_readyPickup') : s.t('prep_ship')),
        );
      case 'courier_ready':
      case 'courier_waiting':
        return Text(s.t('prep_$finish'));
      case 'ask_shop':
        return Text(s.t('prep_ask_shop'));
      default:
        return AdminOnly(
          child: OutlinedButton.icon(
            onPressed: () => openOnSite('/admin/preparation'),
            icon: const Icon(Icons.open_in_new),
            label: Text(s.t('openOnSite')),
          ),
        );
    }
  }
}
