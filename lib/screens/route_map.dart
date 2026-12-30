// Carte personnelle « je me vois et je vois où aller » (propriétaire, 30/12/2026), comme le site
// (src/components/map/RouteToPlace.jsx) : position en direct de la personne pendant que l'écran
// est ouvert, lieu à rejoindre, itinéraire le plus rapide par la route (routeLine : OpenRouteService,
// ligne droite annoncée tant que la clé n'est pas posée), distance, durée, moyen de déplacement,
// puis guidage par l'application de navigation du téléphone.
// La position ne sert qu'à calculer le trajet ; cet écran ne l'enregistre nulle part.
import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/place_map.dart';

const kRouteProfiles = ['driving-car', 'cycling-regular', 'foot-walking'];
const _travel = {'driving-car': 'driving', 'cycling-regular': 'bicycling', 'foot-walking': 'walking'};

String guidanceUrl(double lat, double lng, [String profile = 'driving-car']) =>
    'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=${_travel[profile] ?? 'driving'}';

/// Distance à vol d'oiseau en km (formule de haversine).
double straightKm(double la1, double lo1, double la2, double lo2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLa = rad(la2 - la1);
  final dLo = rad(lo2 - lo1);
  final a = math.pow(math.sin(dLa / 2), 2) +
      math.cos(rad(la1)) * math.cos(rad(la2)) * math.pow(math.sin(dLo / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Ouvre la carte personnelle vers un lieu.
Future<void> openRouteMap(BuildContext context, num lat, num lng, {String? label}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RouteMapScreen(lat: lat.toDouble(), lng: lng.toDouble(), label: label),
      ),
    );

/// Bouton « Voir sur la carte » prêt à poser dans une liste.
class RouteMapButton extends StatelessWidget {
  const RouteMapButton({super.key, required this.lat, required this.lng, this.label});
  final Object? lat;
  final Object? lng;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final la = num.tryParse('${lat ?? ''}');
    final lo = num.tryParse('${lng ?? ''}');
    if (la == null || lo == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: () => openRouteMap(context, la, lo, label: label),
      icon: const Icon(Icons.map_outlined),
      label: Text(S.of(context).t('rm_show')),
    );
  }
}

class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({super.key, required this.lat, required this.lng, this.label, this.positions});
  final double lat;
  final double lng;
  final String? label;

  /// Positions de l'appareil (remplaçable pour les tests).
  final Stream<(double, double)>? positions;

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  final _ctl = PlaceMapController();
  StreamSubscription<(double, double)>? _sub;
  (double, double)? _me;
  (double, double)? _routedFrom;
  String _profile = 'driving-car';
  Map<String, dynamic>? _route;
  bool _denied = false;
  bool _loading = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_locate());
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  Future<Stream<(double, double)>?> _deviceStream() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      return Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15),
      ).map((p) => (p.latitude, p.longitude));
    } catch (_) {
      return null;
    }
  }

  Future<void> _locate() async {
    final stream = widget.positions ?? await _deviceStream();
    if (!mounted) return;
    if (stream == null) {
      setState(() => _denied = true);
      return;
    }
    setState(() => _denied = false);
    _sub = stream.listen(
      (p) {
        if (!mounted) return;
        final first = _me == null;
        setState(() => _me = p);
        // Première position : la carte montre la personne ET le lieu, puis suit la personne.
        if (first) WidgetsBinding.instance.addPostFrameCallback((_) => _ctl.fit());
        // Trajet recalculé après ~100 m de déplacement (le serveur garde aussi 2 min en cache).
        final from = _routedFrom;
        if (from == null || straightKm(from.$1, from.$2, p.$1, p.$2) > 0.1) unawaited(_fetchRoute());
      },
      onError: (_) {
        if (mounted) setState(() => _denied = true);
      },
    );
  }

  Future<void> _fetchRoute() async {
    final me = _me;
    if (me == null) return;
    _routedFrom = me;
    setState(() => _loading = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('routeLine', {
        'from': [me.$1, me.$2],
        'to': [widget.lat, widget.lng],
        'profile': _profile,
      }));
      if (mounted) setState(() => _route = r);
    } catch (_) {
      if (mounted) setState(() => _route = {'road': false});
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final me = _me;
    final r = _route;
    final line = <(double, double)>[
      for (final p in (r?['line'] is List ? r!['line'] as List : const []))
        if (p is List && p.length >= 2 && p[0] is num && p[1] is num)
          ((p[0] as num).toDouble(), (p[1] as num).toDouble()),
    ];
    final target = widget.label?.isNotEmpty == true ? widget.label! : s.t('rm_target');
    final straight = me == null ? null : (straightKm(me.$1, me.$2, widget.lat, widget.lng) * 10).round() / 10;
    return Scaffold(
      appBar: AppBar(title: Text(target)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: PlaceMap(
                  controller: _ctl,
                  follow: me != null,
                  semanticLabel: s.t('rm_label'),
                  points: [
                    MapPoint(id: 'target', lat: widget.lat, lng: widget.lng, color: const Color(0xFFB91C1C), label: target, square: true),
                    if (me != null) MapPoint(id: 'me', lat: me.$1, lng: me.$2, color: const Color(0xFF2563EB), label: s.t('rm_me'), me: true),
                  ],
                  lines: [if (line.length >= 2) MapLine(line, color: const Color(0xFF2563EB), dashed: true)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in kRouteProfiles)
                        ChoiceChip(
                          key: Key('rm-$p'),
                          label: Text(s.t('rm_p_$p')),
                          selected: _profile == p,
                          onSelected: (_) {
                            setState(() => _profile = p);
                            unawaited(_fetchRoute());
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (r?['distance_km'] != null)
                    Text(
                      s.t('rm_distance', {'km': '${r!['distance_km']}', 'min': '${r['duration_min'] ?? '?'}'}),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    )
                  else if (straight != null) ...[
                    Text(s.t('rm_straightKm', {'km': '$straight'}), style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (r != null && r['road'] != true)
                      Text(s.t('rm_straight'), style: Theme.of(context).textTheme.bodySmall),
                  ] else if (_denied)
                    Text(s.t('rm_denied'))
                  else
                    Text(s.t('rm_locating')),
                  if (_loading) const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const Key('rm-guide'),
                        onPressed: () => launchUrl(
                          Uri.parse(guidanceUrl(widget.lat, widget.lng, _profile)),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(Icons.navigation_outlined),
                        label: Text(s.t('rm_start')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _ctl.fit,
                        icon: const Icon(Icons.center_focus_strong_outlined),
                        label: Text(s.t('rm_fit')),
                      ),
                      if (_denied)
                        OutlinedButton.icon(
                          onPressed: _locate,
                          icon: const Icon(Icons.my_location),
                          label: Text(s.t('rm_locate')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
