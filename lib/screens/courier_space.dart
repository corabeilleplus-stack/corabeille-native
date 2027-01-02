// Espace livreur (comme /livreur du site) : Courses, Messages, Gains, Profil, et SOS.
// Règle du propriétaire (05/12/2026) : il TRAVAILLE seulement dans l'application native d'un
// téléphone (en ligne, accepter, retrait, remise). Sur tablette, ordinateur ou TV : consultation,
// et il peut seulement terminer une course déjà commencée (le client n'est jamais bloqué).
// Tout passe par les mêmes fonctions du serveur que le site (pont) ; le serveur décide toujours.
import 'notifications_screen.dart' show NotificationBell;
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'call_screen.dart';
import '../ui/chat_files.dart';
import 'courier_docs.dart';
import 'courier_payout.dart';
import 'courier_rhythm.dart' show AvailabilityCard, CourierMenu, HotspotsCard, TourCard, showDoorPay;
import '../api.dart';
import '../core/device.dart';
import '../core/tracking.dart';
import 'courier_extras.dart';
import 'route_map.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import 'chat_thread.dart';
import '../core/ids.dart';
import '../ui/dashboard.dart';
import '../core/live_sync.dart';
import 'guide_screen.dart' show HelpButton;



class CourierSpace extends StatefulWidget {
  const CourierSpace({super.key});
  @override
  State<CourierSpace> createState() => _CourierSpaceState();
}

class _CourierSpaceState extends State<CourierSpace> {
  int _tab = 0;
  CourierTracker? _tracker;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tracker ??= CourierTracker(AppScope.of(context).api);
  }

  @override
  void dispose() {
    _tracker?.stop();
    super.dispose();
  }

  Future<void> _sos() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                s.t('c_sosTitle'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final k in const [
              'sos',
              'accident',
              'agression',
              'panne',
              'autre',
            ])
              ListTile(
                leading: const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                ),
                title: Text(s.t('c_sos_$k')),
                onTap: () => Navigator.pop(context, k),
              ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    final p = _tracker?.last ?? await CourierTracker.currentPosition();
    try {
      await api.fn('courierRaiseAlert', {
        'client_id': newUuid(),
        'kind': kind,
        'lat': p?.latitude,
        'lng': p?.longitude,
      });
      if (mounted) _snack(s.t('c_sosSent'));
    } catch (e) {
      if (mounted) _snack(errorText(context, e));
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final pages = [
      _JobsTab(tracker: _tracker!),
      const _MessagesTab(),
      const _EarningsTab(),
      const _ProfileTab(),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final dests = [
      (Icons.local_shipping_outlined, s.t('c_jobs')),
      (Icons.chat_bubble_outline, s.t('c_messages')),
      (Icons.account_balance_wallet_outlined, s.t('c_earnings')),
      (Icons.person_outline, s.t('c_profile')),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('space_livreur')),
        actions: [
          const HelpButton(),
          const NotificationBell(),
          const TeamCallButton(callContext: 'courier'),
          IconButton(
            tooltip: 'SOS',
            icon: const Icon(Icons.sos, color: Colors.red),
            onPressed: _sos,
          ),
        ],
      ),
      // Téléphone : onglets en bas ; tablette et ordinateur : rail permanent à gauche.
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final (icon, label) in dests)
                      NavigationRailDestination(icon: Icon(icon), label: Text(label)),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: IndexedStack(index: _tab, children: pages)),
              ],
            )
          : IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (final (icon, label) in dests) NavigationDestination(icon: Icon(icon), label: label),
              ],
            ),
    );
  }
}

// ── Courses ──────────────────────────────────────────────────────────────────────────────────
class _JobsTab extends StatefulWidget {
  const _JobsTab({required this.tracker});
  final CourierTracker tracker;
  @override
  State<_JobsTab> createState() => _JobsTabState();
}

class _JobsTabState extends State<_JobsTab> {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _busy = false;
  Timer? _timer;
  Set<String> _seenOffers = {};

  Api get _api => AppScope.of(context).api;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null && _error == null) {
      _load();
      // Nouvelles courses et état de la course : rafraîchis toutes les 20 s, comme le site.
      _timer ??= Timer.periodic(const Duration(seconds: 20), (_) {
          if (appInForeground()) _load();
        });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await _api.fn('courierJobs'));
      if (!mounted) return;
      final offers = {for (final o in jsonList(d['offers'])) '${o['id']}'};
      // Nouvelle course proposée : vibration et son de l'appareil (sonnerie complète avec les
      // notifications natives, lot suivant).
      if (offers.difference(_seenOffers).isNotEmpty && _seenOffers.isNotEmpty) {
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
      }
      _seenOffers = offers;
      final profile = jsonMap(d['profile']);
      widget.tracker.busy = jsonList(d['active']).isNotEmpty;
      if (profile['is_online'] == true && canWorkOnThisDevice(context)) {
        final s = S.of(context);
        widget.tracker.start(
          title: s.t('c_trackTitle'),
          text: s.t('c_trackText'),
        );
      }
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setOnline(bool on) => _run(() async {
    final s = S.of(context);
    if (!on) {
      await _api.fn('courierPresence', {'online': false});
      await widget.tracker.stop();
      return;
    }
    final p = await CourierTracker.currentPosition();
    if (p == null) throw ApiError(0, s.t('c_needLocation'));
    await _api.fn('courierPresence', {
      'online': true,
      'lat': p.latitude,
      'lng': p.longitude,
      'accuracy': p.accuracy,
    });
    widget.tracker.start(title: s.t('c_trackTitle'), text: s.t('c_trackText'));
  });

  Future<void> _action(String id, String action, {String? code}) =>
      _run(() async {
        final p = widget.tracker.last ?? await CourierTracker.currentPosition();
        await _api.fn('courierAction', {
          'delivery_id': id,
          'action': action,
          'code': ?code,
          'lat': p?.latitude,
          'lng': p?.longitude,
        });
      });

  Future<void> _withCode(String id, String action) async {
    final code = await showDialog<String>(
      context: context,
      builder: (context) => _CodeDialog(pickup: action == 'pickup'),
    );
    if (code != null && RegExp(r'^\d{6}$').hasMatch(code)) {
      await _action(id, action, code: code);
    }
  }

  /// Échec de livraison : photo de preuve OBLIGATOIRE (comme le site), envoyée sur l'emplacement
  /// signé du serveur, enregistrée (courierProofAdd), puis l'échec est signalé (courierAction).
  Future<void> _fail(String id) async {
    final r = await showDialog<(String, XFile)>(
      context: context,
      builder: (context) => const _FailDialog(),
    );
    if (r == null) return;
    final (note, photo) = r;
    await _run(() async {
      final bytes = await photo.readAsBytes();
      final type = photo.name.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      final slot = jsonMap(
        await _api.fn('courierProofUpload', {
          'delivery_id': id,
          'kind': 'fail',
          'type': type,
          'size': bytes.length,
        }),
      );
      await _api.uploadSigned(
        bucket: '${slot['bucket']}',
        path: '${slot['path']}',
        token: '${slot['token']}',
        bytes: bytes,
        contentType: type,
      );
      final p = widget.tracker.last ?? await CourierTracker.currentPosition();
      await _api.fn('courierProofAdd', {
        'delivery_id': id,
        'kind': 'fail',
        'path': '${slot['path']}',
        'lat': p?.latitude,
        'lng': p?.longitude,
        'taken_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _api.fn('courierAction', {
        'delivery_id': id,
        'action': 'fail',
        if (note.isNotEmpty) 'note': note,
        'lat': p?.latitude,
        'lng': p?.longitude,
      });
    });
  }

  Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null && _data == null) {
      return ErrorState(_error!, onRetry: _load);
    }
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['profile'] == null) {
      return EmptyState(
        s.t(d['is_courier'] == true ? 'c_noProfile' : 'c_notCourier'),
        icon: Icons.badge_outlined,
      );
    }
    final profile = jsonMap(d['profile']);
    final active = jsonList(d['active']);
    final offers = jsonList(d['offers']);
    final canWork = canWorkOnThisDevice(context);
    final online = profile['is_online'] == true;
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!canWork)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.smartphone),
                title: Text(s.t('c_phoneOnly')),
              ),
            ),
          const SosNearbyBanner(),
          if (profile['status'] != 'active')
            Card(
              child: ListTile(
                leading: const Icon(Icons.hourglass_top),
                title: Text(s.t('c_notActive')),
              ),
            ),
          SwitchListTile(
            key: const Key('c-online'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.l),
              side: BorderSide(color: online ? Brand.gold : Theme.of(context).colorScheme.outlineVariant),
            ),
            value: online,
            title: Text(
              online ? s.t('c_online') : s.t('c_offline'),
              style: t.titleMedium,
            ),
            subtitle: Text(online ? s.t('c_onlineHelp') : s.t('c_offlineHelp')),
            onChanged: _busy || !canWork || profile['status'] != 'active'
                ? null
                : _setOnline,
          ),
          AvailabilityCard(availability: jsonMap(d['availability']), online: online, onChanged: _load),
          if (online && d['position_fresh'] != true)
            Text(
              s.t('c_positionOld'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          KpiGrid(
            items: [
              Kpi(id: 'c-active', label: s.t('c_active'), value: '${active.length}', icon: Icons.local_shipping_outlined, urgent: active.isNotEmpty),
              Kpi(id: 'c-offers', label: s.t('c_offers'), value: online && canWork ? '${offers.length}' : '—', icon: Icons.near_me_outlined),
            ],
          ),
          if (active.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(s.t('c_active'), style: t.titleLarge),
            TourCard(jobs: active, saved: d['tour']),
            for (final j in active) _activeCard(j),
          ],
          if (online && canWork) const HotspotsCard(),
          CourierCollections(canAccept: canWork, tracker: widget.tracker),
          const SizedBox(height: 12),
          Text(s.t('c_offers'), style: t.titleLarge),
          if (!online || !canWork)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(s.t('c_offersOffline')),
            )
          else if (offers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(s.t('c_noOffers')),
            )
          else
            for (final o in offers)
              Card(
                child: ListTile(
                  title: Text('${o['pickup_label'] ?? ''}'),
                  subtitle: Text(
                    s.t('c_offerLine', {
                      'pickup': '${o['to_pickup_km'] ?? '?'}',
                      'trip': '${o['trip_km'] ?? '?'}',
                    }),
                  ),
                  trailing: FilledButton(
                    onPressed: _busy || d['can_take'] != true
                        ? null
                        : () => _action('${o['id']}', 'accept'),
                    child: Text(
                      '${s.t('c_accept')}\n${fcfa(context, asIntOrNull(o['earning_xof']))}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  bool _calling = false;
  Future<void> _maskedCall(String id) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _calling = true);
    try {
      await _api.fn('courierCallCustomer', {'delivery_id': id});
      messenger.showSnackBar(SnackBar(content: Text(s.t('c_maskedCallComing'))));
    } on ApiError catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(s.t(e.status == 429 ? 'c_maskedCallTooMany' : 'c_maskedCallFailed')),
      ));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('c_maskedCallFailed'))));
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Widget _activeCard(Map<String, dynamic> j) {
    final s = S.of(context);
    final id = '${j['id']}';
    final picked = j['status'] == 'picked_up';
    final lat = picked ? j['dropoff_lat'] : j['pickup_lat'];
    final lng = picked ? j['dropoff_lng'] : j['pickup_lng'];
    final balance = asIntOrNull(j['balance_due_xof']) ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t('order', {'n': '${j['order_number'] ?? ''}'}),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              picked ? s.t('c_stepDeliver') : s.t('c_stepPickup'),
              style: TextStyle(color: goldText(context)),
            ),
            const SizedBox(height: 6),
            Text('${s.t('c_from')} : ${j['pickup_label'] ?? ''}'),
            Text('${s.t('c_to')} : ${j['dropoff_address'] ?? ''}'),
            if (j['customer_name'] != null) Text('${j['customer_name']}'),
            if ((j['notes'] ?? '').toString().isNotEmpty)
              Text(
                '${j['notes']}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (balance > 0)
              Text(
                s.t('c_balanceDue', {'amount': fcfa(context, balance)}),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            if (balance > 0 && picked)
              FilledButton.tonalIcon(
                key: Key('c-doorpay-$id'),
                onPressed: () async {
                  if (await showDoorPay(context, deliveryId: id, due: balance)) await _load();
                },
                icon: const Icon(Icons.qr_code_2),
                label: Text(s.t('dp_show')),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: Key('c-chat-${j['id']}'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ChatThreadScreen(kind: ChatKind.deliveryCourier, id: '${j['id']}', label: '${j['order_number'] ?? ''}'),
                  )),
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(s.t('ch_customer')),
                ),
                if (lat != null && lng != null)
                  OutlinedButton.icon(
                    onPressed: () => _open(
                      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
                    ),
                    icon: const Icon(Icons.navigation_outlined),
                    label: Text(s.t('c_navigate')),
                  ),
                if (lat != null && lng != null)
                  RouteMapButton(key: Key('c-map-${j['id']}'), lat: lat, lng: lng, label: picked ? s.t('c_to') : s.t('c_from')),
                // 0232 : le livreur ne voit plus le numéro du client (décision du 26/11/2026) ; il lui
                // écrit avec le bouton « Client » ci-dessus, même depuis une ancienne copie hors ligne.
                // Appel masqué (29/12/2026) : CORABEILLE appelle le livreur puis le relie au client.
                if (picked && _data?['masked_call'] == true)
                  OutlinedButton.icon(
                    key: Key('c-masked-call-$id'),
                    onPressed: _calling ? null : () => _maskedCall(id),
                    icon: const Icon(Icons.call_outlined),
                    label: Text(s.t('c_maskedCall')),
                  ),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _withCode(id, picked ? 'deliver' : 'pickup'),
                  icon: Icon(
                    picked
                        ? Icons.check_circle_outline
                        : Icons.inventory_2_outlined,
                  ),
                  label: Text(picked ? s.t('c_deliver') : s.t('c_pickup')),
                ),
                if (!picked)
                  TextButton(
                    onPressed: _busy ? null : () => _action(id, 'release'),
                    child: Text(s.t('c_release')),
                  ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _fail(id),
                  icon: const Icon(Icons.report_problem_outlined),
                  label: Text(s.t('c_fail')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Messages avec l'équipe ───────────────────────────────────────────────────────────────────
class _MessagesTab extends StatefulWidget {
  const _MessagesTab();
  @override
  State<_MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<_MessagesTab> {
  List<Map<String, dynamic>> _messages = [];
  Object? _error;
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_messages.isEmpty && _error == null) _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('courierTeamRead'));
      if (mounted) setState(() => _messages = jsonList(d['messages']));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _send({List<String> files = const []}) async {
    final body = _text.text.trim();
    if (body.isEmpty && files.isEmpty) return;
    setState(() => _sending = true);
    try {
      await AppScope.of(context).api.fn('courierTeamPost', {'body': body, if (files.isNotEmpty) 'files': files});
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null && _messages.isEmpty) {
      return ErrorState(_error!, onRetry: _load);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _messages.isEmpty
                ? ListView(
                    children: [
                      EmptyState(
                        s.t('c_noMessages'),
                        icon: Icons.chat_bubble_outline,
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) {
                      final m = _messages[i];
                      final mine = m['mine'] == true;
                      return Align(
                        alignment: mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(10),
                          constraints: const BoxConstraints(maxWidth: 320),
                          decoration: BoxDecoration(
                            color: mine
                                ? Brand.gold.withValues(alpha: 0.25)
                                : scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(Radii.m),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!mine && m['author'] != null)
                                Text(
                                  '${m['author']}',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              if ('${m['body'] ?? ''}'.isNotEmpty) Text('${m['body']}'),
                              ChatFiles(jsonList(m['files'])),
                              Text(
                                dateTime(
                                  context,
                                  DateTime.tryParse('${m['created_at'] ?? ''}'),
                                ),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                IconButton(
                  key: const Key('c-attach'),
                  tooltip: s.t('up_addPhoto'),
                  onPressed: _sending
                      ? null
                      : () async {
                          final api = AppScope.of(context).api;
                          try {
                            final path = await attachChatPhoto(context, api, 'courierTeamUpload');
                            if (path != null) await _send(files: [path]);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
                            }
                          }
                        },
                  icon: const Icon(Icons.add_a_photo_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(hintText: s.t('c_writeTeam')),
                  ),
                ),
                IconButton(
                  tooltip: s.t('c_send'),
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send, color: Brand.gold),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Gains ────────────────────────────────────────────────────────────────────────────────────
class _EarningsTab extends StatefulWidget {
  const _EarningsTab();
  @override
  State<_EarningsTab> createState() => _EarningsTabState();
}

class _EarningsTabState extends State<_EarningsTab> {
  Future<dynamic>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.fn('courierEarnings');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return FutureBuilder<dynamic>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorState(
            snap.error!,
            onRetry: () => setState(
              () => _future = AppScope.of(context).api.fn('courierEarnings'),
            ),
          );
        }
        final d = jsonMap(snap.data);
        final t = Theme.of(context).textTheme;
        Widget box(String label, dynamic v) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(label, style: t.labelMedium),
                  Text(
                    fcfa(context, asIntOrNull(v) ?? 0),
                    style: t.titleMedium?.copyWith(color: goldText(context)),
                  ),
                ],
              ),
            ),
          ),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                box(s.t('c_earned'), d['earned']),
                box(s.t('c_paid'), d['paid']),
                box(s.t('c_balance'), d['balance']),
              ],
            ),
            const SizedBox(height: 12),
            PayoutRequestCard(
              onChanged: () => setState(() {
                _future = AppScope.of(context).api.fn('courierEarnings');
              }),
            ),
            const SizedBox(height: 12),
            for (final e in jsonList(d['entries']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${e['note'] ?? e['kind'] ?? ''}'),
                subtitle: Text(
                  dateTime(context, DateTime.tryParse('${e['at'] ?? ''}')),
                ),
                trailing: Text(fcfa(context, asIntOrNull(e['amount_xof']))),
              ),
          ],
        );
      },
    );
  }
}

// ── Profil ───────────────────────────────────────────────────────────────────────────────────
class _ProfileTab extends StatefulWidget {
  const _ProfileTab();
  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  Future<dynamic>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.fn('courierMyProfile', {});
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return FutureBuilder<dynamic>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorState(
            snap.error!,
            onRetry: () => setState(
              () =>
                  _future = AppScope.of(context).api.fn('courierMyProfile', {}),
            ),
          );
        }
        final d = jsonMap(snap.data);
        final p = d['profile'] is Map ? jsonMap(d['profile']) : d;
        String v(String k) => '${p[k] ?? '—'}';
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CourierPhotoTile(
              url: '${p['photo_url'] ?? ''}',
              pending: '${p['pending_photo_url'] ?? ''}'.isNotEmpty,
              onChanged: () => setState(
                () => _future = AppScope.of(context).api.fn('courierMyProfile', {}),
              ),
            ),
            ListTile(
              title: Text(s.t('c_vehicle')),
              subtitle: Text(v('vehicle')),
            ),
            ListTile(title: Text(s.t('c_status')), subtitle: Text(v('status'))),
            ListTile(
              title: Text(s.t('c_capacity')),
              subtitle: Text('${v('max_kg')} kg'),
            ),
            CourierMenu(
              profile: p,
              onChanged: () => setState(() => _future = AppScope.of(context).api.fn('courierMyProfile', {})),
            ),
            const SizedBox(height: 8),
            // Pièces du livreur (identité, permis, assurance, visite technique) : envoyées d'ici.
            const CourierDocsSection(),
          ],
        );
      },
    );
  }
}

/// Photo du profil public (vue par le client) : prise ou choisie, envoyée sur l'emplacement signé
/// (seau courier-photos), puis proposée à l'équipe (contrôle automatique puis validation).
class CourierPhotoTile extends StatefulWidget {
  const CourierPhotoTile({super.key, required this.url, required this.pending, required this.onChanged});
  final String url;
  final bool pending;
  final VoidCallback onChanged;
  @override
  State<CourierPhotoTile> createState() => _CourierPhotoTileState();
}

class _CourierPhotoTileState extends State<CourierPhotoTile> {
  bool _busy = false;

  Future<void> _change() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/png', 'image/webp'}, maxBytes: 8 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('courierPhotoSlot', {'content_type': m.type}));
      final path = await uploadToSlot(api, {'bucket': 'courier-photos', 'path': slot['path'], 'token': slot['token']}, m);
      await api.fn('courierProfileSubmit', {'photo_path': path});
      messenger.showSnackBar(SnackBar(content: Text(s.t('c_photoSent'))));
      widget.onChanged();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final has = widget.url.startsWith('https://');
    return ListTile(
      leading: CircleAvatar(
        radius: 28,
        backgroundImage: has ? NetworkImage(widget.url) : null,
        child: has ? null : const Icon(Icons.person_outline),
      ),
      title: Text(s.t('c_photo')),
      subtitle: Text(widget.pending ? s.t('c_photoPending') : s.t('c_photoHint')),
      trailing: TextButton(
        key: const Key('c-photo'),
        onPressed: _busy ? null : _change,
        child: Text(s.t(has ? 'c_photoChange' : 'c_photoAdd')),
      ),
    );
  }
}

/// Saisie du code à 6 chiffres (retrait ou livraison) ; la fenêtre gère elle-même sa zone de
/// saisie, libérée seulement quand la fenêtre a fini de se fermer.
class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.pickup});
  final bool pickup;
  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(widget.pickup ? s.t('c_pickupCode') : s.t('c_deliveryCode')),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        autofillHints: const [AutofillHints.oneTimeCode],
        decoration: InputDecoration(
          helperText: widget.pickup
              ? s.t('c_pickupHelp')
              : s.t('c_deliveryHelp'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('back')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: Text(s.t('confirm')),
        ),
      ],
    );
  }
}

/// Échec : motif et photo de preuve (appareil photo du téléphone ; fichier sur ordinateur).
class _FailDialog extends StatefulWidget {
  const _FailDialog();
  @override
  State<_FailDialog> createState() => _FailDialogState();
}

class _FailDialogState extends State<_FailDialog> {
  final _note = TextEditingController();
  XFile? _photo;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _take() async {
    final picker = ImagePicker();
    XFile? f;
    try {
      f = await picker.pickImage(
        source: picker.supportsImageSource(ImageSource.camera)
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 70,
        maxWidth: 1600,
      );
    } catch (_) {
      f = null;
    }
    if (f != null && mounted) setState(() => _photo = f);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('c_failTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _note,
            maxLength: 500,
            maxLines: 3,
            decoration: InputDecoration(labelText: s.t('c_failReason')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _take,
            icon: Icon(
              _photo == null ? Icons.photo_camera_outlined : Icons.check_circle,
              color: Brand.gold,
            ),
            label: Text(
              _photo == null ? s.t('c_failPhoto') : s.t('c_failPhotoOk'),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            s.t('c_failPhotoHelp'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('back')),
        ),
        FilledButton(
          onPressed: _photo == null
              ? null
              : () => Navigator.pop(context, (_note.text.trim(), _photo!)),
          child: Text(s.t('c_failSend')),
        ),
      ],
    );
  }
}
