// Livreur, parties du site encore absentes de l'application (30/12/2026, « tout ce qui est sur le
// site doit être dans l'application native ») :
// - collectes chez les producteurs (src/components/courier/Collections.jsx) : courierCollectionsList,
//   courierCollectionAct (prendre, rendre), code à montrer au producteur puis au dépôt ;
// - collègue en difficulté près du livreur (src/components/courier/SosNearby.jsx) : courierSosNearby.
// Mêmes fonctions et mêmes règles que le site ; le serveur refait chaque contrôle.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/live_sync.dart';
import '../core/tracking.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/qr_view.dart';
import 'route_map.dart';
import '../theme.dart';

Future<void> _guide(Object? lat, Object? lng) => launchUrl(
  Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
  mode: LaunchMode.externalApplication,
);

/// Collectes chez les producteurs : en cours (étapes et codes) et proposées.
class CourierCollections extends StatefulWidget {
  const CourierCollections({super.key, required this.canAccept, this.tracker, this.poll = true});
  final bool canAccept;
  final CourierTracker? tracker;
  final bool poll;
  @override
  State<CourierCollections> createState() => _CourierCollectionsState();
}

class _CourierCollectionsState extends State<CourierCollections> {
  Map<String, dynamic>? _data;
  bool _busy = false;
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      if (widget.poll) {
        _timer = Timer.periodic(const Duration(seconds: 20), (_) {
          if (appInForeground()) unawaited(_load());
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('courierCollectionsList', {}));
      if (mounted) setState(() => _data = d);
    } catch (_) {
      // Sans réseau ou base pas encore à jour : la partie reste masquée, comme sur le site.
    }
  }

  Future<void> _act(String id, String action) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final p = widget.tracker?.last;
      await AppScope.of(context).api.fn('courierCollectionAct', {
        'run_id': id,
        'action': action,
        'lat': p?.latitude,
        'lng': p?.longitude,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.t(action == 'accept' ? 'col_accepted' : 'col_released'))),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _code(BuildContext context, String code, String title, String help) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.m)),
    child: Column(
      children: [
        Text(title, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600)),
        Semantics(
          label: code.split('').join(' '),
          child: Text(
            code,
            style: const TextStyle(color: Colors.black, fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: 8),
          ),
        ),
        QrView(code, size: 160),
        Text(help, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 12)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _data;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final active = jsonList(d['active']);
    final offers = jsonList(d['offers']);
    if (active.isEmpty && offers.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Column(
      key: const Key('c-collections'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(s.t('col_title'), style: t.titleLarge),
        for (final r in active) ...[
          Builder(builder: (context) {
            final toDepot = r['status'] == 'collected';
            final lat = toDepot ? r['depot_lat'] : r['pickup_lat'];
            final lng = toDepot ? r['depot_lng'] : r['pickup_lng'];
            final place = toDepot
                ? ('${r['depot_label'] ?? ''}'.isEmpty ? s.t('col_depot') : '${r['depot_label']}')
                : '${r['pickup_label'] ?? ''}';
            return Card(
              key: Key('col-${r['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${s.t(toDepot ? 'col_stepDepot' : 'col_stepProducer')} · ${r['order_number'] ?? ''}', style: t.labelMedium),
                    Text(place, style: t.titleMedium),
                    Text(s.t('col_earning', {'amount': fcfa(context, asIntOrNull(r['earning_xof']) ?? 0)}), style: t.bodySmall),
                    const SizedBox(height: 8),
                    if (lat != null && lng != null)
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                          onPressed: () => _guide(lat, lng),
                          icon: const Icon(Icons.navigation_outlined),
                          label: Text(s.t('col_route')),
                        ),
                        RouteMapButton(lat: lat, lng: lng, label: place),
                      ]),
                    if (!toDepot && '${r['producer_code'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _code(context, '${r['producer_code']}', s.t('col_showProducer'), s.t('col_showProducerHelp')),
                    ],
                    if (toDepot && '${r['depot_code'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _code(context, '${r['depot_code']}', s.t('col_showDepot'), s.t('col_showDepotHelp')),
                    ],
                    if (!toDepot)
                      TextButton(
                        key: Key('col-release-${r['id']}'),
                        onPressed: _busy ? null : () => _act('${r['id']}', 'release'),
                        child: Text(s.t('col_release')),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
        for (final o in offers)
          Card(
            child: ListTile(
              title: Text(s.t('col_offer', {'place': '${o['pickup_label'] ?? s.t('col_producer')}'})),
              subtitle: Text(s.t('col_offerMeta', {
                'km': '${o['to_pickup_km'] ?? '?'}',
                'trip': '${o['trip_km'] ?? 0}',
                'amount': fcfa(context, asIntOrNull(o['earning_xof']) ?? 0),
              })),
              trailing: FilledButton(
                key: Key('col-accept-${o['id']}'),
                onPressed: _busy || !widget.canAccept ? null : () => _act('${o['id']}', 'accept'),
                child: Text(s.t('col_accept')),
              ),
            ),
          ),
      ],
    );
  }
}

/// Collègue en difficulté près du livreur : prénom, distance, itinéraire et carte.
class SosNearbyBanner extends StatefulWidget {
  const SosNearbyBanner({super.key, this.poll = true});
  final bool poll;
  @override
  State<SosNearbyBanner> createState() => _SosNearbyBannerState();
}

class _SosNearbyBannerState extends State<SosNearbyBanner> {
  List<Map<String, dynamic>> _alerts = const [];
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      if (widget.poll) {
        _timer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (appInForeground()) unawaited(_load());
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('courierSosNearby', {}));
      if (mounted) setState(() => _alerts = jsonList(d['alerts']));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_alerts.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    return Card(
      key: const Key('c-sos-nearby'),
      color: const Color(0xFFFFEBEE),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.l),
        side: const BorderSide(color: Status.dangerFill, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final a in _alerts) ...[
              Text(
                s.t('sosn_line', {
                  'kind': s.t('c_sos_${a['kind'] == 'sos' || !s.has('c_sos_${a['kind']}') ? 'autre' : a['kind']}'),
                  'name': '${a['name'] ?? ''}'.isEmpty ? s.t('sosn_colleague') : '${a['name']}',
                  'km': '${a['km'] ?? '?'}',
                }),
                style: const TextStyle(color: Color(0xFF7F1D1D), fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (a['lat'] != null && a['lng'] != null)
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Status.dangerFill),
                    onPressed: () => _guide(a['lat'], a['lng']),
                    icon: const Icon(Icons.navigation_outlined),
                    label: Text(s.t('sosn_goHelp')),
                  ),
                  RouteMapButton(
                    lat: a['lat'],
                    lng: a['lng'],
                    label: '${a['name'] ?? ''}'.isEmpty ? s.t('sosn_colleague') : '${a['name']}',
                  ),
                ]),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}
