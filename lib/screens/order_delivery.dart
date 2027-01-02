// Livraison d'une commande vue par le client : étapes, carte en direct, rang dans la tournée, QR de
// remise, photos du livreur, note du livreur et rendez-vous des services achetés.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/place_map.dart';
import '../ui/qr_view.dart';
import '../ui/remote.dart';

const _steps = ['preparing', 'awaiting_courier', 'assigned', 'picked_up', 'delivered'];

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

class OrderDeliverySection extends StatefulWidget {
  const OrderDeliverySection({super.key, required this.orderId});
  final String orderId;
  @override
  State<OrderDeliverySection> createState() => _OrderDeliverySectionState();
}

class _OrderDeliverySectionState extends State<OrderDeliverySection> {
  bool _qr = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async => jsonMap(await api.fn('deliveryForCustomer', {'order_id': widget.orderId})),
      every: (d) => const {'delivered', 'failed', 'cancelled'}.contains(d['status']) || d['status'] == null
          ? null
          : Duration(seconds: d['status'] == 'picked_up' ? 20 : 60),
      builder: (context, d, _) {
        final status = '${d['status'] ?? ''}';
        if (status.isEmpty) return const [];
        final at = _steps.indexOf(status);
        final who = ['${d['courier_first_name'] ?? ''}', _vehicle(s, d['courier_vehicle'])].where((v) => v.isNotEmpty).join(' · ');
        final live = d['id'] != null && (status == 'assigned' || status == 'picked_up');
        return [
          SectionTitle(s.t('dt_title')),
          if (at < 0)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.error_outline, color: Status.danger(context)),
              title: Text(s.t('dt_interrupted')),
            )
          else
            for (final (i, k) in _steps.indexed)
              ListTile(
                key: Key('dt-$k'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                selected: i == at,
                leading: Icon(i < at || status == 'delivered' ? Icons.check_circle : i == at ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(s.t('dt_$k')),
                subtitle: i == at && who.isNotEmpty ? Text(who) : null,
              ),
          if (live) ...[
            _TourRank(orderId: widget.orderId),
            DeliveryLiveMap(deliveryId: '${d['id']}'),
          ],
          if (live && '${d['delivery_code'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('dt-qr'),
              onPressed: () => setState(() => _qr = !_qr),
              icon: const Icon(Icons.qr_code_2),
              label: Text(s.t(_qr ? 'dt_hideQr' : 'dt_showQr')),
            ),
            if (_qr) ...[
              const SizedBox(height: 8),
              Center(child: QrView('CBL:${d['id']}:${d['delivery_code']}')),
              const SizedBox(height: 4),
              Text('${d['delivery_code']}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
              Text(s.t('dt_qrHelp'), textAlign: TextAlign.center),
            ],
          ],
          _Proofs(orderId: widget.orderId),
          if (status == 'delivered') CourierRatingCard(orderId: widget.orderId),
        ];
      },
    );
  }

  static String _vehicle(S s, Object? v) => s.has('dt_v_$v') ? s.t('dt_v_$v') : '';
}

class _TourRank extends StatelessWidget {
  const _TourRank({required this.orderId});
  final String orderId;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async => jsonMap(jsonMap(await api.fn('deliveryTourMember', {'id': orderId}))['position']),
      every: (_) => const Duration(seconds: 30),
      builder: (context, p, _) => [
        if (p.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.route_outlined),
            title: Text(asInt(p['stops_before']) > 0 ? s.t('dt_rank', {'n': '${asInt(p['rank'])}'}) : s.t('dt_next')),
            subtitle: asInt(p['eta_minutes']) > 0 ? Text(s.t('dt_eta', {'n': '${asInt(p['eta_minutes'])}'})) : null,
          ),
      ],
    );
  }
}

/// Carte en direct d'une livraison : lieux, livreur, chemin parcouru et itinéraire par la route.
class DeliveryLiveMap extends StatefulWidget {
  const DeliveryLiveMap({super.key, required this.deliveryId});
  final String deliveryId;
  @override
  State<DeliveryLiveMap> createState() => _DeliveryLiveMapState();
}

class _DeliveryLiveMapState extends State<DeliveryLiveMap> {
  Map<String, dynamic> _route = const {};
  DateTime? _routedAt;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async {
        final d = jsonMap(await api.fn('deliveryLive', {'delivery_id': widget.deliveryId}));
        final c = jsonMap(d['courier']);
        final to = jsonMap(d[d['status'] == 'assigned' ? 'pickup' : 'dropoff']);
        final now = DateTime.now();
        final stale = _routedAt == null || now.difference(_routedAt!) > const Duration(minutes: 1);
        if (stale && _num(c['lat']) != null && _num(to['lat']) != null) {
          _routedAt = now;
          try {
            _route = jsonMap(await api.fn('routeLine', {
              'from': [_num(c['lat']), _num(c['lng'])],
              'to': [_num(to['lat']), _num(to['lng'])],
            }));
          } catch (_) {
            _route = const {};
          }
        }
        return d;
      },
      every: (d) => const {'assigned', 'picked_up'}.contains(d['status']) ? const Duration(seconds: 10) : null,
      builder: (context, d, _) {
        final cs = Theme.of(context).colorScheme;
        MapPoint? point(String id, Object? v, Color color, String label, {bool square = true}) {
          final m = jsonMap(v);
          final la = _num(m['lat']);
          final lo = _num(m['lng']);
          return la == null || lo == null ? null : MapPoint(id: id, lat: la, lng: lo, color: color, label: label, square: square);
        }

        List<(double, double)> line(Object? v) => [
          for (final x in (v as List? ?? const []))
            if (x is List && x.length >= 2 && _num(x[0]) != null && _num(x[1]) != null) (_num(x[0])!, _num(x[1])!),
        ];
        final courier = jsonMap(d['courier']);
        final points = [
          if (d['status'] == 'assigned') ?point('pickup', d['pickup'], cs.tertiary, s.t('dt_pickup')),
          ?point('dropoff', d['dropoff'], cs.error, s.t('dt_dropoff')),
          ?point('courier', courier, Brand.gold, s.t('dt_courier'), square: false),
        ];
        if (points.isEmpty) return const [];
        final track = line(d['track']);
        final road = line(_route['line']);
        final eta = asIntOrNull(_route['duration_min'] ?? d['eta_minutes']);
        final km = _num(_route['distance_km'] ?? d['remaining_km']);
        return [
          SizedBox(
            height: 260,
            child: PlaceMap(
              points: points,
              lines: [
                if (track.length > 1) MapLine(track, color: cs.primary),
                if (road.length > 1) MapLine(road, color: cs.primary, dashed: true),
              ],
              semanticLabel: s.t('dt_map'),
            ),
          ),
          if (d['status'] == 'picked_up' && eta != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text([
                  s.t('dt_eta', {'n': '$eta'}),
                  if (km != null) s.t('dt_km', {'n': km.toStringAsFixed(1)}),
                  if (courier['fresh'] == false) s.t('dt_stale'),
                ].join(' · ')),
              ),
            ),
        ];
      },
    );
  }
}

class _Proofs extends StatelessWidget {
  const _Proofs({required this.orderId});
  final String orderId;
  @override
  Widget build(BuildContext context) => DeliveryProofs(call: 'deliveryProofsMember', orderId: orderId);
}

/// Photos prises par le livreur (remise ou échec) ; les adresses signées expirent côté serveur.
class DeliveryProofs extends StatelessWidget {
  const DeliveryProofs({super.key, required this.call, required this.orderId});

  /// `deliveryProofsMember` pour le client, `deliveryProofsStaff` pour l'équipe.
  final String call;
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(jsonMap(await api.fn(call, {'id': orderId}))['proofs']),
      builder: (context, list, _) => [
        if (list.isNotEmpty) SectionTitle(s.t('dt_photos')),
        if (list.isNotEmpty)
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final p in list)
                SizedBox(
                  width: 120,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (p['url'] != null) NetImage('${p['url']}', width: 120, height: 120),
                      Text(s.t(p['kind'] == 'fail' ? 'dt_photo_fail' : 'dt_photo_handover')),
                      Text(dateTime(context, DateTime.tryParse('${p['taken_at'] ?? ''}')), style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Note du livreur par le client, une seule fois (le serveur vérifie la commande livrée).
class CourierRatingCard extends StatefulWidget {
  const CourierRatingCard({super.key, required this.orderId});
  final String orderId;
  @override
  State<CourierRatingCard> createState() => _CourierRatingCardState();
}

class _CourierRatingCardState extends State<CourierRatingCard> {
  final _comment = TextEditingController();
  int _stars = 0;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async => jsonMap(await api.fn('courierRatingStateMember', {'id': widget.orderId})),
      builder: (context, d, reload) {
        if (d['rated'] == true) {
          return [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.star, color: Brand.gold),
              title: Text(s.t('dt_rated', {'n': '${asInt(d['stars'])}'})),
            ),
          ];
        }
        if (d['can_rate'] != true) return const [];
        final name = '${jsonMap(d['courier'])['name'] ?? ''}';
        return [
          SectionTitle(name.isEmpty ? s.t('dt_rate') : s.t('dt_rateName', {'n': name})),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: Key('dt-star-$i'),
                  tooltip: s.t('dt_star', {'n': '$i'}),
                  isSelected: i <= _stars,
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(i <= _stars ? Icons.star : Icons.star_border, color: Brand.gold),
                ),
            ],
          ),
          TextField(
            controller: _comment,
            maxLength: 300,
            maxLines: 2,
            decoration: InputDecoration(labelText: s.t('dt_comment'), border: const OutlineInputBorder()),
          ),
          ActionButton(
            key: const Key('dt-rate-send'),
            label: s.t('dt_sendRate'),
            icon: Icons.send_outlined,
            style: ActionStyle.filled,
            onPressed: _stars == 0
                ? null
                : () async {
                    final ok = await runAction(
                      context,
                      (api) => api.fn('courierRateMember', {
                        'id': widget.orderId,
                        'stars': _stars,
                        if (_comment.text.trim().isNotEmpty) 'comment': _comment.text.trim(),
                      }),
                    );
                    if (ok) await reload();
                  },
          ),
        ];
      },
    );
  }
}

/// Rendez-vous des services d'une commande : confirmer ou demander un autre créneau.
class ServiceAppointments extends StatelessWidget {
  const ServiceAppointments({super.key, required this.orderId});
  final String orderId;

  Future<void> _answer(BuildContext context, String item, Future<void> Function() reload, {String? reschedule}) async {
    final s = S.of(context);
    final ok = await runAction(
      context,
      (api) => api.fn('svcClientAnswer', {'order_item_id': item, 'reschedule': ?reschedule}),
      done: s.t(reschedule == null ? 'sap_confirmed' : 'rs_sent'),
    );
    if (ok) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async {
        final r = await api.fn('svcClientView', {'order_ids': [orderId]});
        return jsonList(r is Map ? r['items'] : r);
      },
      builder: (context, list, reload) => [
        if (list.isNotEmpty) SectionTitle(s.t('sap_title')),
        for (final a in list)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${a['service'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                  Text(s.t('sap_when', {
                    'd': dateTime(context, DateTime.tryParse('${a['scheduled_at'] ?? ''}')),
                    'p': '${a['place'] ?? '—'}',
                    'n': '${a['intervener'] ?? '—'}',
                  })),
                  if ('${a['client_code'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(s.t('sap_code')),
                    Text('${a['client_code']}', style: Theme.of(context).textTheme.headlineSmall),
                  ],
                  if ('${a['reschedule_request'] ?? ''}'.isNotEmpty)
                    Text(s.t('sap_pending', {'t': '${a['reschedule_request']}'}))
                  else if (a['confirmed'] == true)
                    Text(s.t('sap_confirmed'))
                  else
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionButton(
                          key: Key('sap-ok-${a['order_item_id']}'),
                          label: s.t('sap_confirm'),
                          icon: Icons.check,
                          style: ActionStyle.filled,
                          onPressed: () => _answer(context, '${a['order_item_id']}', reload),
                        ),
                        TextButton(
                          key: Key('sap-other-${a['order_item_id']}'),
                          onPressed: () async {
                            final v = await askSheet(
                              context,
                              title: s.t('sap_other'),
                              confirm: s.t('sap_send'),
                              fields: [AskField('text', s.t('sap_otherHelp'), kind: AskKind.lines, min: 3)],
                            );
                            if (v != null && context.mounted) {
                              await _answer(context, '${a['order_item_id']}', reload, reschedule: '${v['text']}');
                            }
                          },
                          child: Text(s.t('sap_other')),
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
}
