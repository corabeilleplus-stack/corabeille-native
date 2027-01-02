// Carte commune de l'application native (propriétaire, 30/12/2026 : flutter_map, tuiles
// OpenStreetMap pour démarrer, comme le site). Points ronds pour ce qui bouge, carrés pour les
// lieux fixes ; tracés pleins ou en pointillés. La carte garde le cadrage choisi par la personne :
// elle ne recadre que la première fois, ou sur demande (PlaceMapController.fit).
import 'dart:io' show Platform;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';

/// Un point de la carte.
class MapPoint {
  const MapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    required this.color,
    this.label = '',
    this.square = false,
    this.me = false,
    this.onTap,
  });
  final String id;
  final double lat;
  final double lng;
  final Color color;
  final String label;

  /// Lieu fixe (carré) plutôt que personne ou matériel en mouvement (rond).
  final bool square;

  /// Position de la personne qui regarde la carte.
  final bool me;
  final VoidCallback? onTap;
}

/// Un tracé : itinéraire (pointillés) ou chemin parcouru (plein).
class MapLine {
  const MapLine(this.points, {required this.color, this.dashed = false});
  final List<(double, double)> points;
  final Color color;
  final bool dashed;
}

class PlaceMapController {
  _PlaceMapState? _s;

  /// Recadre sur tous les points.
  void fit() => _s?._fit(force: true);

  /// Centre sur un point sans dézoomer.
  void focus(double lat, double lng) => _s?._focus(lat, lng);
}

/// Les tuiles ne sont pas téléchargées pendant les tests (pas de réseau, pas d'erreurs d'images).
bool get _tilesEnabled => !Platform.environment.containsKey('FLUTTER_TEST');

class PlaceMap extends StatefulWidget {
  const PlaceMap({
    super.key,
    required this.points,
    this.lines = const [],
    this.controller,
    this.follow = false,
    this.semanticLabel,
  });
  final List<MapPoint> points;
  final List<MapLine> lines;
  final PlaceMapController? controller;

  /// Suivi en direct : la carte suit la position « me » sans changer le zoom choisi.
  final bool follow;
  final String? semanticLabel;

  @override
  State<PlaceMap> createState() => _PlaceMapState();
}

class _PlaceMapState extends State<PlaceMap> {
  final _map = MapController();
  bool _ready = false;
  bool _framed = false;

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
  }

  @override
  void didUpdateWidget(PlaceMap old) {
    super.didUpdateWidget(old);
    widget.controller?._s = this;
    if (!_ready) return;
    if (!_framed) {
      _fit();
    } else if (widget.follow) {
      final me = widget.points.where((p) => p.me).firstOrNull;
      final was = old.points.where((p) => p.me).firstOrNull;
      // Ne suit que les déplacements (pas la première apparition, recadrée par l'écran).
      if (me != null && was != null && (me.lat != was.lat || me.lng != was.lng)) {
        _map.move(LatLng(me.lat, me.lng), _map.camera.zoom);
      }
    }
  }

  @override
  void dispose() {
    if (widget.controller?._s == this) widget.controller?._s = null;
    _map.dispose();
    super.dispose();
  }

  void _fit({bool force = false}) {
    if (!_ready || (_framed && !force)) return;
    final pts = widget.points.map((p) => LatLng(p.lat, p.lng)).toList();
    if (pts.isEmpty) return;
    _framed = true;
    if (pts.length == 1) {
      _map.move(pts.first, 15);
    } else {
      _map.fitCamera(
        CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(36), maxZoom: 15),
      );
    }
  }

  void _focus(double lat, double lng) {
    if (!_ready) return;
    _map.move(LatLng(lat, lng), _map.camera.zoom < 15 ? 15 : _map.camera.zoom);
  }

  Widget _dot(MapPoint p) {
    final dot = Container(
      decoration: BoxDecoration(
        color: p.me ? Colors.white : p.color,
        shape: p.square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: p.square ? BorderRadius.circular(Radii.xs) : null,
        border: Border.all(color: p.me ? p.color : Colors.white, width: p.me ? 4 : 2),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 2)],
      ),
    );
    final child = p.label.isEmpty ? dot : Tooltip(message: p.label, child: dot);
    return Semantics(
      key: ValueKey('map-${p.id}'),
      label: p.label,
      button: p.onTap != null,
      child: GestureDetector(onTap: p.onTap, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticLabel,
      container: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.m),
        child: FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: const LatLng(6.45, 2.35),
            initialZoom: 11,
            onMapReady: () {
              _ready = true;
              _fit();
            },
          ),
          children: [
            if (_tilesEnabled)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.corabeille.app',
                maxZoom: 19,
              ),
            PolylineLayer(
              polylines: [
                for (final l in widget.lines)
                  if (l.points.length >= 2)
                    Polyline(
                      points: [for (final (a, b) in l.points) LatLng(a, b)],
                      color: l.color,
                      strokeWidth: l.dashed ? 4 : 5,
                      pattern: l.dashed
                          ? StrokePattern.dashed(segments: const [10, 8])
                          : const StrokePattern.solid(),
                    ),
              ],
            ),
            MarkerLayer(
              markers: [
                for (final p in widget.points)
                  Marker(
                    point: LatLng(p.lat, p.lng),
                    width: p.me ? 22 : 18,
                    height: p.me ? 22 : 18,
                    child: _dot(p),
                  ),
              ],
            ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap',
              onTap: () => launchUrl(
                Uri.parse('https://www.openstreetmap.org/copyright'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
