// Temps actif (0183) dans l'application, mêmes règles que le site : un signe de vie par minute AU
// PLUS, seulement pendant le pointage de la personne sur CET appareil (posé par « Mon travail »),
// seulement si l'application est au premier plan et qu'elle a touché l'écran dans la minute.
// Envoie la rubrique (chemin de l'écran, jamais son contenu) et « native ».
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api.dart';

/// Rubrique d'un écran : chemin en minuscules, caractères permis seulement, 60 au plus.
String hrAreaOf(String path) {
  var a = path.toLowerCase().replaceAll(RegExp(r'^/+|/+$'), '').replaceAll(RegExp(r'[^a-z0-9_/-]+'), '-');
  if (a.length > 60) a = a.substring(0, 60);
  return a.isEmpty ? 'accueil' : a;
}

class HrPing with WidgetsBindingObserver {
  HrPing._();
  static final HrPing instance = HrPing._();
  static const _key = 'cb-hr-clock';
  static const _vault = FlutterSecureStorage();

  bool clockedIn = false;
  bool _foreground = true;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _timer;
  Api? _api;
  String Function()? _path;

  /// Démarre la mesure (sans effet tant que la personne n'a pas pointé sur cet appareil).
  Future<void> start(Api api, String Function() currentPath) async {
    _api = api;
    _path = currentPath;
    WidgetsBinding.instance.addObserver(this);
    try {
      clockedIn = await _vault.read(key: _key) == 'in';
    } catch (_) {
      clockedIn = false;
    }
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => tick());
  }

  void touch() => _last = DateTime.now();

  Future<void> setClockedIn(bool on) async {
    clockedIn = on;
    try {
      if (on) {
        await _vault.write(key: _key, value: 'in');
      } else {
        await _vault.delete(key: _key);
      }
    } catch (_) {}
  }

  /// Une marque si pointé, au premier plan et actif dans la minute ; rend vrai si envoyée.
  bool tick([DateTime? now]) {
    final t = now ?? DateTime.now();
    if (!clockedIn || !_foreground || _api == null) return false;
    if (t.difference(_last) > const Duration(minutes: 1)) return false;
    unawaited(
      _api!.fn('hrPing', {'area': hrAreaOf(_path?.call() ?? ''), 'app': 'native'}).then((_) {}, onError: (_) {}),
    );
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }
}
