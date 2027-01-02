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

import '../core/capabilities.dart';
import '../ui/scan_panel.dart';
import '../core/scan_target.dart' show formatSerial;
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'staff_prep.dart';
import '../core/json.dart';
import '../core/live_sync.dart';
import '../ui/dashboard.dart';
import 'staff_order_team.dart';

const kPreparationRoles = {'admin', 'shop_manager', 'operations_manager'};


class PreparationListScreen extends StatefulWidget {
  const PreparationListScreen({super.key});
  @override
  State<PreparationListScreen> createState() => _PreparationListScreenState();
}

class _PreparationListScreenState extends State<PreparationListScreen>
    with SyncRefresh {
  bool _syncStarted = false;
  List<Map<String, dynamic>>? _orders;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncStarted) {
      _syncStarted = true;
      listenSync(() => _load(), scopes: {'orders'});
    }
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await AppScope.of(context).api.fn('listPreparableOrders');
      if (mounted) setState(() => _orders = jsonList(d));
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
                  ? ListView(padding: const EdgeInsets.all(12), children: [EmptyState(s.t('prep_empty'), icon: Icons.inventory_2_outlined), const DepotReceptionSection()])
                  : ListView(
 padding: const EdgeInsets.all(12),
 children: [AdaptiveListGroup(children: [for (var i = 0; i < orders.length; i++) Builder(builder: (context) {
                        final o = orders[i];
                        final preparing = o['status'] == 'preparing';
                        return ListTile(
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
                          );
                      })]), const DepotReceptionSection()],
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
  int _traced = 0;
  bool _busy = false;
  MobileScannerController? _cam;
  final _manual = TextEditingController();
  final _focus = FocusNode();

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
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('orderAllocation', {'order_id': widget.orderId}));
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
    // Lot ou référence : produit sans pots numérotés, la quantité est demandée.
    final (kind, value) = classifyScan(code);
    if (kind != 'unit') {
      final ok = await pickTraced(context, orderId: widget.orderId, kind: kind, code: value);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (ok) _traced++;
      });
      _manual.clear();
      if (ok) await _load();
      return;
    }
    if (!mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('allocateUnit', {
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
      if (mounted) setState(() => _busy = false);  // Douchette : le champ se vide et garde la main pour le pot suivant.
      if (mounted && !DeviceCaps.of(context).cameraScan) {
        _manual.clear();
        _focus.requestFocus();
      }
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
    final order = jsonMap(_d?['order']);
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
    final order = jsonMap(d['order']);
    final items = jsonList(d['items']);
    final advice = jsonMap(d['advice']);
    final lotOf = jsonMap(d['lot_of_serial']);
    final complete = d['complete'] == true;
    final finish = '${d['finish'] ?? 'none'}';
    final cam = _cam;
    final caps = DeviceCaps.of(context);
    return Column(
      children: [
        if (!caps.cameraScan && !_scanning)
          DeskScanPanel(
            caps: caps,
            compact: true,
            onExternalCamera: widget.camera ? _toggleCamera : null,
            onCode: (c) => unawaited(_scan(c)),
          ),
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
            color: toneColor(context, _last!.$1 ? Tone.ok : Tone.bad),
            child: ListTile(
              key: const Key('prep-last'),
              dense: true,
              leading: Icon(
                _last!.$1 ? Icons.check_circle : Icons.error,
                color: _last!.$1 ? Status.success(context) : Status.danger(context),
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
                PrepSection(key: ValueKey(_traced), orderId: widget.orderId),
                const SizedBox(height: 8),
                Text('${order['customer_name'] ?? ''}', style: t.titleMedium),
                if ('${order['shipping_address'] ?? ''}'.isNotEmpty) Text('${order['shipping_address']}'),
                if ('${order['notes'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${s.t('prep_note')} ${order['notes']}', style: t.bodySmall),
                  ),
                const SizedBox(height: 12),
                for (final it in items) _item(context, it, jsonList(advice[it['product_id']]), lotOf),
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
                if (caps.cameraScan || _scanning) ...[
                  IconButton.filled(
                    key: const Key('prep-camera'),
                    tooltip: s.t('scanTitle'),
                    onPressed: _toggleCamera,
                    icon: Icon(_scanning ? Icons.videocam_off : Icons.qr_code_scanner),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: TextField(
                    key: const Key('prep-manual'),
                    controller: _manual,
                    focusNode: _focus,
                    autofocus: !caps.cameraScan,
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
    final qty = asInt(it['quantity']);
    final done = asInt(it['allocated']);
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
                    color: full ? Status.success(context) : null),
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
                subtitle: jsonMap(lotOf[serial])['code'] == null ? null : Text('${s.t('verifyLot')} ${jsonMap(lotOf[serial])['code']}'),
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
        // « none » : la commande n'est plus confirmée ni en préparation (rien à remettre).
        return Text(s.t('prep_none'), key: const Key('prep-none'));
    }
  }
}
