// Suivi strict des télévisions (propriétaire, 01/01/2027) : l'application installée sur une télévision
// signale sa présence au démarrage, puis toutes les 5 minutes. Si le serveur, la personne ou
// l'administration l'a déconnectée, le compte est oublié. Serveur : tvPulse (tv-login.server.ts du site).
import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api.dart';

class TvPresence {
  TvPresence._();
  static final TvPresence instance = TvPresence._();
  static const _key = 'cb-tv';
  static const _vault = FlutterSecureStorage();

  Api? _api;
  Future<void> Function()? _signOut;
  Timer? _timer;
  Map<String, dynamic>? _tv;

  Future<void> start(Api api, Future<void> Function() signOut) async {
    _api = api;
    _signOut = signOut;
    try {
      final raw = await _vault.read(key: _key);
      _tv = raw == null ? null : (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      _tv = null;
    }
    _timer ??= Timer.periodic(const Duration(minutes: 5), (_) => unawaited(tick()));
    await tick();
  }

  /// Télévision confirmée : son secret reste dans le coffre de l'appareil.
  Future<void> enroll(Object? loginId, Object? secret) async {
    _tv = {'login_id': loginId, 'device_secret': secret};
    try {
      await _vault.write(key: _key, value: jsonEncode(_tv));
    } catch (_) {}
    await tick();
  }

  Future<void> tick() async {
    final tv = _tv;
    final api = _api;
    if (tv == null || api == null) return;
    try {
      final r = await api.tv('pulse', tv);
      if (r['state'] != 'ended' || !identical(tv, _tv)) return;
      _tv = null;
      try {
        await _vault.delete(key: _key);
      } catch (_) {}
      await _signOut?.call();
    } catch (_) {
      // réseau ou jeton en cours de renouvellement : nouvel essai dans 5 minutes
    }
  }
}
