// Position du livreur en ligne (comme le site, src/views/courier/CourierApp.jsx) : en course,
// un point toutes les 10 s ou ~30 m ; sinon toutes les 30 s ou ~100 m. Continue en arrière-plan
// (notification permanente sur Android, mode « position » sur iPhone) tant qu'il est en ligne.
// Sans réseau (09/12/2026, « en ligne et hors ligne ») : les points sont gardés sur le téléphone
// avec leur heure réelle (au plus 500, sur 24 h) et envoyés dès que le réseau revient
// (trackTrail, 0170) ; ils complètent le trajet sans jamais passer pour la position actuelle.
// Même suivi pour le technicien terrain (fieldPing), seulement dans le cadre qu'il a accepté.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:geolocator/geolocator.dart';

import '../api.dart';

/// Points pris sans réseau, gardés dans un fichier de l'application jusqu'à leur envoi.
class TrailQueue {
  TrailQueue(this.name, {Directory? dir}) : _dir = dir;
  final String name;
  final Directory? _dir;
  static const max = 500;
  final points = <Map<String, dynamic>>[];
  bool _loaded = false;

  File get _file => File('${(_dir ?? Directory.systemTemp).path}/corabeille-trajet-$name.json');

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = jsonDecode(await _file.readAsString());
      if (raw is List) {
        for (final x in raw) {
          if (x is Map) points.add(Map<String, dynamic>.from(x));
        }
      }
    } catch (_) {}
    _prune();
  }

  void _prune() {
    final limit = DateTime.now().toUtc().subtract(const Duration(hours: 24));
    points.removeWhere((p) => (DateTime.tryParse('${p['at']}') ?? limit).isBefore(limit));
    if (points.length > max) points.removeRange(0, points.length - max);
  }

  Future<void> _save() async {
    try {
      if (points.isEmpty) {
        if (await _file.exists()) await _file.delete();
      } else {
        await _file.writeAsString(jsonEncode(points));
      }
    } catch (_) {}
  }

  Future<void> add(Map<String, dynamic> p, {Duration gap = const Duration(seconds: 8)}) async {
    await load();
    final at = DateTime.parse('${p['at']}');
    if (points.isNotEmpty) {
      final last = DateTime.tryParse('${points.last['at']}');
      if (last != null && at.difference(last) < gap) return;
    }
    points.add(p);
    _prune();
    await _save();
  }

  /// Envoie les points gardés (trackTrail). Un refus du serveur (hors course, cadre…) les
  /// efface : ils ne seront jamais acceptés ; sans réseau, ils restent pour la prochaine fois.
  Future<void> flush(Api api, String kind) async {
    await load();
    if (points.isEmpty) return;
    final batch = List<Map<String, dynamic>>.from(points);
    try {
      await api.fn('trackTrail', {'kind': kind, 'points': batch});
    } on ApiError catch (e) {
      if (e.status < 400 || e.status >= 500) return;
    } catch (_) {
      return;
    }
    points.removeRange(0, batch.length.clamp(0, points.length));
    await _save();
  }
}

Map<String, dynamic> trailPoint(Position p, {bool motion = true}) => {
  'at': (p.timestamp).toUtc().toIso8601String(),
  'lat': p.latitude,
  'lng': p.longitude,
  if (p.accuracy >= 0 && p.accuracy <= 100000) 'accuracy': p.accuracy,
  if (motion && p.speed >= 0 && p.speed <= 100) 'speed': p.speed,
  if (motion && p.heading >= 0 && p.heading <= 360) 'heading': p.heading,
};

bool _offline(Object e) => e is! ApiError;

class CourierTracker {
  CourierTracker(this.api, {TrailQueue? queue}) : queue = queue ?? TrailQueue('livreur');
  final Api api;
  final TrailQueue queue;
  StreamSubscription<Position>? _sub;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lastLat;
  double? _lastLng;
  bool busy = false;
  Position? last;

  bool get running => _sub != null;

  /// Autorisation : « pendant l'utilisation » au minimum ; « toujours » demandé pour le suivi en
  /// arrière-plan. Rend null si tout est refusé.
  static Future<Position?> currentPosition() async {
    try {
      // 8 s au plus : une action (retrait, remise) n'attend jamais un GPS lent.
      return await _current().timeout(const Duration(seconds: 8));
    } catch (_) {
      // Appareil sans service de position (ordinateur Linux, test) : l'action continue sans.
      return null;
    }
  }

  static Future<Position?> _current() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  LocationSettings _settings(String title, String text) {
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 20,
        intervalDuration: const Duration(seconds: 10),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: title,
          notificationText: text,
          // Abeille de la charte dans la barre des notifications.
          notificationIcon: const AndroidResource(
            name: 'ic_stat_bee',
            defType: 'drawable',
          ),
          enableWakeLock: true,
        ),
      );
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 20,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 20,
    );
  }

  void start({required String title, required String text}) {
    if (_sub != null) return;
    _sub = Geolocator.getPositionStream(
      locationSettings: _settings(title, text),
    ).listen(_send, onError: (_) {});
  }

  void _send(Position p) {
    last = p;
    final moved =
        _lastLat == null ||
        (p.latitude - _lastLat!).abs() + (p.longitude - _lastLng!).abs() >
            (busy ? 0.0003 : 0.0008);
    final every = busy
        ? const Duration(seconds: 10)
        : const Duration(seconds: 30);
    if (!moved && DateTime.now().difference(_lastAt) < every) return;
    _lastAt = DateTime.now();
    _lastLat = p.latitude;
    _lastLng = p.longitude;
    unawaited(_post(p));
  }

  Future<void> _post(Position p) async {
    try {
      await api.fn('courierTrack', {
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy,
        'speed': p.speed,
        'heading': p.heading,
      });
      await queue.flush(api, 'courier');
    } catch (e) {
      if (_offline(e)) {
        // Sans réseau : le point est gardé (en course seulement : le trajet sert au client).
        if (busy) await queue.add(trailPoint(p));
        return;
      }
      await api
          .fn('courierPresence', {
            'online': true,
            'lat': p.latitude,
            'lng': p.longitude,
            'accuracy': p.accuracy,
          })
          .catchError((_) => null);
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}

/// Technicien terrain : position partagée seulement dans le cadre accepté (mission en cours ou
/// heures de travail), comme /terrain du site ; le serveur le vérifie à chaque point.
class FieldTracker {
  FieldTracker(this.api, {TrailQueue? queue}) : queue = queue ?? TrailQueue('terrain');
  final Api api;
  final TrailQueue queue;
  final _inner = <StreamSubscription<Position>>[];
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lastLat;
  double? _lastLng;

  /// Mission en cours : les points sans réseau sont gardés (le trajet de mission compte).
  bool mission = false;

  /// Dernier état rendu par le serveur ({tracking, reason}).
  final state = ValueNotifier<Map<String, dynamic>>({'tracking': false});

  bool get running => _inner.isNotEmpty;

  void start({required String title, required String text}) {
    if (running) return;
    _inner.add(
      Geolocator.getPositionStream(
        locationSettings: CourierTracker(api)._settings(title, text),
      ).listen(_onPosition, onError: (_) {}),
    );
  }

  void _onPosition(Position p) {
    final moved = _lastLat == null ||
        (p.latitude - _lastLat!).abs() + (p.longitude - _lastLng!).abs() > 0.0005;
    if (!moved && DateTime.now().difference(_lastAt) < const Duration(seconds: 30)) return;
    _lastAt = DateTime.now();
    _lastLat = p.latitude;
    _lastLng = p.longitude;
    unawaited(_post(p));
  }

  Future<void> _post(Position p) async {
    try {
      final r = await api.fn('fieldPing', {
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy,
      });
      final m = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
      state.value = m;
      await queue.flush(api, 'field');
      // Hors du cadre accepté : on arrête de suivre.
      if (m['tracking'] == false) await stop();
    } catch (e) {
      if (_offline(e) && mission) {
        await queue.add(trailPoint(p, motion: false), gap: const Duration(seconds: 20));
      }
    }
  }

  Future<void> stop() async {
    for (final s in _inner) {
      await s.cancel();
    }
    _inner.clear();
  }
}
