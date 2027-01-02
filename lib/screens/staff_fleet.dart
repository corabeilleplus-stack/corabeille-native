// Livraisons et livreurs côté équipe dans l'application (propriétaire, 10/12/2026 : finir les écrans
// d'équipe encore partiels). Mêmes fonctions et mêmes règles que /admin/flotte du site :
// fleetBoard (courses, livreurs), fleetDeliveryAction (course prête, confier à un livreur,
// retirer, annuler), fleetReviewCourier (activer, suspendre), courierProfileReviews /
// courierProfileDecide (changements de profil des livreurs), courierAlertsBoard /
// courierAlertHandle (alertes : urgence, accident, agression, panne), courierPayouts /
// courierPayoutCreate / courierPayoutCancel et pawapaySend (versements par Mobile Money).
// Administration, boutique et opérations ; toutes les règles sont dans les fonctions SQL.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/phone_call.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';
import 'chat_thread.dart';
import 'staff_field.dart' show openMap;
import 'staff_fleet_more.dart';
import 'staff_order_team.dart' show PayoutRequestsSection;
import '../ui/cosign_box.dart';

const kFleetRoles = {'admin', 'shop_manager', 'operations_manager'};
const _doneDeliveries = {'delivered', 'failed', 'cancelled'};

class FleetStaffScreen extends StatefulWidget {
  const FleetStaffScreen({super.key});
  @override
  State<FleetStaffScreen> createState() => _FleetStaffScreenState();
}

class _FleetStaffScreenState extends State<FleetStaffScreen> {
  String _tab = 'courses';
  Map<String, dynamic>? _board;
  List<Map<String, dynamic>> _reviews = const [];
  Map<String, dynamic> _alerts = const {};
  List<Map<String, dynamic>> _payouts = const [];
  List<Map<String, dynamic>> _docs = const [];
  Map<String, dynamic> _docsBoard = const {};
  List<Map<String, dynamic>> _threads = const [];
  Object? _error;
  bool _started = false;
  bool _busy = false;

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
      final b = jsonMap(await api.fn('fleetBoard', {}));
      Map<String, dynamic> rev = const {}, al = const {};
      Object? pay;
      Map<String, dynamic> docs = const {}, threads = const {};
      try {
        threads = jsonMap(await api.fn('staffCourierThreads', {}));
      } catch (_) {}
      try {
        docs = jsonMap(await api.fn('staffCourierDocs', {}));
      } catch (_) {}
      try {
        rev = jsonMap(await api.fn('courierProfileReviews', {}));
      } catch (_) {}
      try {
        al = jsonMap(await api.fn('courierAlertsBoard', {}));
      } catch (_) {}
      try {
        pay = await api.fn('courierPayouts', {});
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _board = b;
        _reviews = jsonList(rev['items']);
        _alerts = al;
        _payouts = jsonList(pay);
        _docs = jsonList(docs['pending']);
        _docsBoard = docs;
        _threads = jsonList(threads['threads']);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _run(String fn, Map<String, dynamic> body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _say(S.of(context).t('fl_saved'));
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _reason(String title, {bool optional = false}) => showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(title: title, optional: optional, keyPrefix: 'fl'),
      );

  Future<void> _assign(Map<String, dynamic> d, List<Map<String, dynamic>> couriers) async {
    final s = S.of(context);
    final active = couriers.where((c) => c['status'] == 'active').toList();
    if (active.isEmpty) return _say(s.t('fl_noActive'));
    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(s.t('fl_assignTo'), style: Theme.of(sheet).textTheme.titleMedium)),
            for (final c in active)
              ListTile(
                key: Key('fl-pick-${c['user_id']}'),
                leading: const Icon(Icons.delivery_dining),
                title: Text('${c['full_name'] ?? ''}'),
                subtitle: Text('${c['vehicle'] ?? ''}'),
                onTap: () => Navigator.pop(sheet, '${c['user_id']}'),
              ),
          ],
        ),
      ),
    );
    if (id == null || !mounted) return;
    await _run('fleetDeliveryAction', {'delivery_id': d['id'], 'action': 'assign', 'courier_id': id});
  }

  Future<void> _cancel(Map<String, dynamic> d) async {
    final note = await _reason(S.of(context).t('fl_cancel'));
    if (note == null || note.isEmpty || !mounted) return;
    await _run('fleetDeliveryAction', {'delivery_id': d['id'], 'action': 'cancel', 'note': note});
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    if (b == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('fl_title'))),
        body: Center(child: _error != null ? ErrorState(_error!, onRetry: _load) : const CircularProgressIndicator()),
      );
    }
    final alerts = jsonList(_alerts['alerts']).where((a) => a['handled_at'] == null).toList();
    final tabs = ['courses', 'livreurs', 'messages', 'pieces', 'alertes', 'versements', 'stats', 'notes'];
    final unread = _threads.where((t) => t['unread'] == 'courier').length;
    final Widget body = switch (_tab) {
      'messages' => _threadsView(context),
      'pieces' => _docsView(context),
      'livreurs' => _couriers(context, jsonList(b['couriers'])),
      'alertes' => _alertsView(context, alerts),
      'versements' => _payoutsView(context),
      'stats' => const CourierStatsView(),
      'notes' => const CourierRatingsView(),
      _ => _deliveries(context, jsonList(b['deliveries']), jsonList(b['couriers'])),
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.t('fl_title'))),
      body: Column(
        children: [
          SizedBox(
            height: 64,
            // Tous les onglets construits (défilement horizontal) : aucun onglet n'est hors d'atteinte.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                for (final t in tabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('fl-tab-$t'),
                      label: Text(t == 'alertes' && alerts.isNotEmpty
                          ? '${s.t('fl_tab_$t')} (${alerts.length})'
                          : t == 'livreurs' && _reviews.isNotEmpty
                              ? '${s.t('fl_tab_$t')} (${_reviews.length})'
                              : t == 'messages' && unread > 0
                                  ? '${s.t('fl_tab_$t')} ($unread)'
                                  : t == 'pieces' && _docs.isNotEmpty
                                  ? '${s.t('fl_tab_$t')} (${_docs.length})'
                                  : s.t('fl_tab_$t')),
                      selected: _tab == t,
                      onSelected: (_) => setState(() => _tab = t),
                    ),
                  ),
              ]),
            ),
          ),
          Expanded(child: RefreshIndicator(onRefresh: _load, child: body)),
        ],
      ),
    );
  }

  /// Messages avec chaque livreur (photos jointes) : même discussion que sur le site.
  Widget _threadsView(BuildContext context) {
    final s = S.of(context);
    if (_threads.isEmpty) return ListView(children: [EmptyState(s.t('fl_noThreads'))]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      children: [
        ListGroup(
          children: [
            for (final t in _threads)
              CompactTile(
                key: Key('fl-thread-${t['courier_id']}'),
                icon: t['unread'] == 'courier' ? Icons.mark_chat_unread_outlined : Icons.chat_outlined,
                title: '${t['name'] ?? ''}',
                subtitle: [
                  if ('${t['preview'] ?? ''}'.isNotEmpty) '${t['preview']}',
                  dateTime(context, DateTime.tryParse('${t['last_message_at'] ?? ''}')),
                ].where((x) => x.isNotEmpty).join(' · '),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ChatThreadScreen(kind: ChatKind.courierStaff, id: '${t['courier_id']}', label: '${t['name'] ?? ''}'),
                  ));
                  await _load();
                },
              ),
          ],
        ),
      ],
    );
  }

  /// Pièces des livreurs à vérifier : lecture (photo ou PDF), validation ou refus motivé.
  Widget _docsView(BuildContext context) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      children: [
        if (_docsBoard.containsKey('grace_days'))
          FleetNumberSetting(
            key: ValueKey('grace-${_docsBoard['grace_days']}'),
            label: s.t('fl_grace'),
            value: _docsBoard['grace_days'] as num?,
            min: 0,
            max: 180,
            fn: 'staffCourierDocSettings',
            field: 'grace_days',
            onSaved: _load,
          ),
        if (_docs.isEmpty) EmptyState(s.t('fl_noDocs')),
        for (final d in _docs)
          Card(
            key: Key('fl-doc-${d['id']}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${d['courier_name'] ?? ''} · ${s.has('cd_k_${d['kind']}') ? s.t('cd_k_${d['kind']}') : d['kind']}',
                      style: Theme.of(context).textTheme.titleSmall),
                  Text([
                    if ('${d['doc_number'] ?? ''}'.isNotEmpty) '${d['doc_number']}',
                    if ('${d['holder_name'] ?? ''}'.isNotEmpty) '${d['holder_name']}',
                    if (d['expires_on'] != null) s.t('cd_until', {'date': '${d['expires_on']}'}),
                    if (d['no_expiry'] == true) s.t('cd_noExpiry'),
                  ].join(' · ')),
                  Wrap(
                    spacing: 8,
                    children: [
                      if ('${d['url'] ?? ''}'.startsWith('https://'))
                        TextButton.icon(
                          key: Key('fl-doc-open-${d['id']}'),
                          onPressed: () => openDoc(context, '${d['url']}'),
                          icon: const Icon(Icons.visibility_outlined),
                          label: Text(s.t('fl_docOpen')),
                        ),
                      FilledButton.tonal(
                        key: Key('fl-doc-ok-${d['id']}'),
                        onPressed: _busy ? null : () => _run('staffCourierDocReview', {'id': d['id'], 'status': 'validated'}),
                        child: Text(s.t('fl_docValidate')),
                      ),
                      TextButton(
                        key: Key('fl-doc-no-${d['id']}'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final note = await _reason(s.t('fl_docReject'));
                                if (note == null || note.isEmpty || !mounted) return;
                                await _run('staffCourierDocReview', {'id': d['id'], 'status': 'rejected', 'note': note});
                              },
                        child: Text(s.t('fl_docReject')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _deliveries(BuildContext context, List<Map<String, dynamic>> list, List<Map<String, dynamic>> couriers) {
    final s = S.of(context);
    final open = list.where((d) => !_doneDeliveries.contains(d['status'])).toList();
    if (open.isEmpty) return ListView(children: [EmptyState(s.t('fl_noDeliveries'))]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      children: [
        for (final d in open)
          Card(
            key: Key('fl-del-${d['id']}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${d['order_number'] ?? ''} · ${d['customer_name'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
                  Text([
                    s.has('fl_ds_${d['status']}') ? s.t('fl_ds_${d['status']}') : '${d['status']}',
                    if (d['distance_km'] != null) '${d['distance_km']} km',
                    if (d['fee_xof'] != null) fcfa(context, (d['fee_xof'] as num).toInt()),
                    if ('${d['courier_name'] ?? ''}'.isNotEmpty) '${d['courier_name']}',
                  ].join(' · ')),
                  if ('${d['dropoff_address'] ?? ''}'.isNotEmpty) Text('${d['dropoff_address']}', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (d['status'] == 'preparing')
                        FilledButton(key: Key('fl-ready-${d['id']}'), onPressed: _busy ? null : () => _run('fleetDeliveryAction', {'delivery_id': d['id'], 'action': 'ready'}), child: Text(s.t('fl_ready'))),
                      if (['preparing', 'awaiting_courier'].contains(d['status']))
                        OutlinedButton(key: Key('fl-assign-${d['id']}'), onPressed: _busy ? null : () => _assign(d, couriers), child: Text(s.t('fl_assign'))),
                      if (d['status'] == 'assigned')
                        OutlinedButton(onPressed: _busy ? null : () => _run('fleetDeliveryAction', {'delivery_id': d['id'], 'action': 'unassign'}), child: Text(s.t('fl_unassign'))),
                      if (d['status'] != 'picked_up')
                        TextButton(onPressed: _busy ? null : () => _cancel(d), child: Text(s.t('fl_cancel'))),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _couriers(BuildContext context, List<Map<String, dynamic>> couriers) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      children: [
        if (_reviews.isNotEmpty)
          ListGroup(
            title: s.t('fl_reviews'),
            children: [
              for (final r in _reviews)
                CompactTile(
                  key: Key('fl-rev-${r['user_id']}'),
                  icon: Icons.badge_outlined,
                  title: '${r['full_name'] ?? ''}',
                  subtitle: '${jsonMap(r['pending'])['bio'] ?? s.t('fl_profileChange')}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('fl-rev-ok-${r['user_id']}'),
                        tooltip: s.t('fl_accept'),
                        onPressed: _busy ? null : () => _run('courierProfileDecide', {'user_id': r['user_id'], 'accept': true}),
                        icon: const Icon(Icons.check),
                      ),
                      IconButton(
                        tooltip: s.t('fl_refuse'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final note = await _reason(s.t('fl_refuse'), optional: true);
                                if (note == null || !mounted) return;
                                await _run('courierProfileDecide', {'user_id': r['user_id'], 'accept': false, if (note.isNotEmpty) 'note': note});
                              },
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (couriers.isEmpty)
          EmptyState(s.t('fl_noCouriers'))
        else
          ListGroup(
            title: s.t('fl_couriers'),
            children: [
              for (final c in couriers)
                CompactTile(
                  key: Key('fl-cou-${c['user_id']}'),
                  onTap: () => showCourierSignupDocs(context, '${c['user_id']}', '${c['full_name'] ?? ''}'),
                  icon: Icons.delivery_dining,
                  title: '${c['full_name'] ?? ''}',
                  subtitle: [
                    s.has('fl_cs_${c['status']}') ? s.t('fl_cs_${c['status']}') : '${c['status']}',
                    if ('${c['vehicle'] ?? ''}'.isNotEmpty) '${c['vehicle']}',
                  ].join(' · '),
                  trailing: c['status'] == 'active'
                      ? TextButton(
                          key: Key('fl-suspend-${c['user_id']}'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  final note = await _reason(s.t('fl_suspend'));
                                  if (note == null || note.isEmpty || !mounted) return;
                                  await _run('fleetReviewCourier', {'user_id': c['user_id'], 'status': 'suspended', 'note': note});
                                },
                          child: Text(s.t('fl_suspend')),
                        )
                      : TextButton(
                          key: Key('fl-activate-${c['user_id']}'),
                          onPressed: _busy ? null : () => _run('fleetReviewCourier', {'user_id': c['user_id'], 'status': 'active'}),
                          child: Text(s.t('fl_activate')),
                        ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _alertsView(BuildContext context, List<Map<String, dynamic>> alerts) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      children: [
        if (_alerts['can_set'] == true)
          FleetNumberSetting(
            key: ValueKey('sos-${_alerts['radius_km']}'),
            label: s.t('fl_sosRadius'),
            value: _alerts['radius_km'] as num?,
            min: 0.5,
            max: 50,
            decimal: true,
            fn: 'courierSosSettings',
            field: 'radius_km',
            onSaved: _load,
          ),
        if (alerts.isEmpty) EmptyState(s.t('fl_noAlerts')),
        for (final a in alerts)
          Card(
            key: Key('fl-alert-${a['id']}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${s.has('fl_ak_${a['kind']}') ? s.t('fl_ak_${a['kind']}') : a['kind']} · ${a['courier_name'] ?? ''}',
                      style: Theme.of(context).textTheme.titleSmall),
                  Text('${dateTime(context, DateTime.tryParse('${a['created_at']}'))}${'${a['body'] ?? ''}'.isEmpty ? '' : ' · ${a['body']}'}'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if ('${a['courier_phone'] ?? ''}'.isNotEmpty)
                        OutlinedButton.icon(onPressed: () => callNumber(context, '${a['courier_phone']}'), icon: const Icon(Icons.call), label: Text(s.t('fl_call'))),
                      if (a['lat'] is num && a['lng'] is num)
                        OutlinedButton.icon(onPressed: () => openMap(a['lat'] as num, a['lng'] as num), icon: const Icon(Icons.map_outlined), label: Text(s.t('fl_map'))),
                      FilledButton(
                        key: Key('fl-handle-${a['id']}'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final note = await _reason(s.t('fl_handled'), optional: true);
                                if (note == null || !mounted) return;
                                await _run('courierAlertHandle', {'alert_id': a['id'], if (note.isNotEmpty) 'note': note});
                              },
                        child: Text(s.t('fl_handled')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _payoutsView(BuildContext context) {
    final s = S.of(context);
    if (_payouts.isEmpty) return ListView(padding: const EdgeInsets.all(12), children: [const PayoutRequestsSection(), EmptyState(s.t('fl_noPayouts'))]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      children: [
        PayoutRequestsSection(onChanged: _load),
        for (final c in _payouts)
          Card(
            key: Key('fl-pay-${c['courier_id']}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${c['name'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
                  Text(s.t('fl_balance', {
                    'due': fcfa(context, (c['balance_xof'] as num?)?.toInt()),
                    'paid': fcfa(context, (c['paid_xof'] as num?)?.toInt()),
                  })),
                  const SizedBox(height: 8),
                  if (c['open'] is Map)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: Key('fl-send-${c['courier_id']}'),
                          onPressed: _busy ? null : () => _run('pawapaySend', {'source': 'courier', 'ref': '${jsonMap(c['open'])['id']}'}),
                          icon: const Icon(Icons.send_to_mobile),
                          label: Text(s.t('fl_send', {'amount': fcfa(context, (jsonMap(c['open'])['amount_xof'] as num?)?.toInt())})),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _run('courierPayoutCancel', {'id': jsonMap(c['open'])['id']}),
                          child: Text(s.t('fl_payCancel')),
                        ),
                        CosignBox(source: 'courier', refId: '${jsonMap(c['open'])['id']}'),
                      ],
                    )
                  else if (((c['balance_xof'] as num?) ?? 0) > 0)
                    OutlinedButton(
                      key: Key('fl-prepare-${c['courier_id']}'),
                      onPressed: _busy ? null : () => _run('courierPayoutCreate', {'courier_id': c['courier_id']}),
                      child: Text(s.t('fl_prepare')),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
