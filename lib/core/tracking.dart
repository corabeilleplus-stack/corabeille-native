// Position du livreur en ligne (comme le site, src/views/courier/CourierApp.jsx) : en course,
// un point toutes les 10 s ou ~30 m ; sinon toutes les 30 s ou ~100 m. Continue en arrière-plan
// (notification permanente sur Android, mode « position » sur iPhone) tant qu'il est en ligne.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:geolocator/geolocator.dart';

import '../api.dart';

class CourierTracker {
  CourierTracker(this.api);
  final Api api;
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
    api
        .fn('courierTrack', {
          'lat': p.latitude,
          'lng': p.longitude,
          'accuracy': p.accuracy,
          'speed': p.speed,
          'heading': p.heading,
        })
        .catchError(
          (_) => api.fn('courierPresence', {
            'online': true,
            'lat': p.latitude,
            'lng': p.longitude,
            'accuracy': p.accuracy,
          }),
        )
        .catchError((_) => null);
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}
