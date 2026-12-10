// Scanner depuis un ordinateur avec le téléphone de la même personne (propriétaire, 10/12/2026 ;
// migration 0175 et src/functions/scan-pair.functions.ts du site). Deux voies : par le serveur
// (scanRelaySend / scanRelayPoll, garanti) et par un canal temps réel au nom secret (aller
// rapide, sans table). L'ordinateur traite chaque code avec SES droits ; le relais n'en donne
// aucun. Le QR de jumelage ne vaut que pour le même compte, 12 h au plus.
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../api.dart';
import 'json.dart';

const kPairPrefix = 'CBPAIR1:';

String pairPayload(String pairingId, String secret) => '$kPairPrefix$pairingId:$secret';

/// (jumelage, secret) lus dans un QR de jumelage ; null sinon.
(String, String)? parsePair(String raw) {
  final m = RegExp(r'^CBPAIR1:([0-9a-f-]{36}):([A-Za-z0-9_-]{43})$').firstMatch(raw.trim());
  return m == null ? null : (m.group(1)!, m.group(2)!);
}

RealtimeChannel? _openChannel(String name, void Function(Map<String, dynamic>)? onCode) {
  try {
    final c = Supabase.instance.client.channel('scan-$name');
    if (onCode != null) c.onBroadcast(event: 'code', callback: onCode);
    c.subscribe();
    return c;
  } catch (_) {
    return null; // pas de temps réel (essais, réseau) : la voie serveur suffit
  }
}

void _closeChannel(RealtimeChannel? c) {
  if (c == null) return;
  try {
    unawaited(Supabase.instance.client.removeChannel(c));
  } catch (_) {}
}

/// Téléphone : envoie ses scans à l'ordinateur jumelé.
class PairedSender {
  PairedSender._();
  static final instance = PairedSender._();

  String? _pairing;
  String? _secret;
  RealtimeChannel? _channel;

  bool get active => _pairing != null;

  Future<void> join(Api api, String raw) async {
    final p = parsePair(raw);
    if (p == null) throw const FormatException('pair');
    final r = jsonMap(await api.fn('scanPairJoin', {'pairing_id': p.$1, 'secret': p.$2}));
    stop(api, tellServer: false);
    _pairing = p.$1;
    _secret = p.$2;
    _channel = _openChannel('${r['channel'] ?? ''}', null);
  }

  /// Envoie un code : d'abord le serveur (ordre garanti), puis le canal temps réel.
  Future<void> send(Api api, String code) async {
    final id = _pairing, s = _secret;
    if (id == null || s == null) return;
    final r = jsonMap(await api.fn('scanRelaySend', {'pairing_id': id, 'secret': s, 'code': code.trim()}));
    try {
      await _channel?.sendBroadcastMessage(event: 'code', payload: {'id': r['id'], 'code': code.trim()});
    } catch (_) {}
  }

  void stop(Api api, {bool tellServer = true}) {
    final id = _pairing;
    _pairing = null;
    _secret = null;
    _closeChannel(_channel);
    _channel = null;
    if (tellServer && id != null) unawaited(api.fn('scanPairEnd', {'pairing_id': id}).catchError((_) => null));
  }
}

/// Ordinateur : reçoit les codes du téléphone jumelé (chacun une seule fois, dans l'ordre).
class PairedReceiver {
  PairedReceiver(this.api, {this.poll = const Duration(milliseconds: 1500)});
  final Api api;
  final Duration poll;

  final _codes = StreamController<String>.broadcast();
  Stream<String> get codes => _codes.stream;

  String? _pairing;
  int _seen = 0;
  Timer? _timer;
  RealtimeChannel? _channel;
  bool _polling = false;

  /// Crée le jumelage ; renvoie le contenu du QR à montrer.
  Future<String> start() async {
    final r = jsonMap(await api.fn('scanPairStart'));
    _pairing = '${r['pairing_id']}';
    _channel = _openChannel('${r['channel'] ?? ''}', (p) => _take(p['id'], p['code']));
    _timer = Timer.periodic(poll, (_) => unawaited(_poll()));
    return pairPayload(_pairing!, '${r['secret']}');
  }

  void _take(Object? id, Object? code) {
    final n = id is num ? id.toInt() : int.tryParse('$id') ?? 0;
    if (n <= _seen || code is! String || code.isEmpty) return;
    _seen = n;
    _codes.add(code);
  }

  Future<void> _poll() async {
    final id = _pairing;
    if (id == null || _polling) return;
    _polling = true;
    try {
      final r = jsonMap(await api.fn('scanRelayPoll', {'pairing_id': id, 'after': _seen}));
      for (final c in jsonList(r['codes'])) {
        _take(c['id'], c['code']);
      }
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  Future<void> dispose() async {
    _timer?.cancel();
    _closeChannel(_channel);
    final id = _pairing;
    _pairing = null;
    if (id != null) {
      try {
        await api.fn('scanPairEnd', {'pairing_id': id});
      } catch (_) {}
    }
    unawaited(_codes.close());
  }
}
