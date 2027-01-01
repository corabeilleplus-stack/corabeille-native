// Liaison avec le poste de la miellerie (logiciel corabeille-production), par le Wi-Fi local, même
// sans Internet. Exception décidée par le propriétaire le 01/01/2027 à la règle « seules les API du
// serveur sont appelées » : l'application parle au poste enregistré sur cet appareil, et à lui seul.
// - Le QR affiché par le poste donne son adresse, l'empreinte de son certificat et un code à usage unique.
// - Seule une adresse de réseau local est acceptée, et seul le certificat de cette empreinte.
// - Une action dont la réponse s'est perdue est gardée puis renvoyée avec le même identifiant : le
//   poste ne la fait qu'une fois.
// Appels : docs/APPELS-TABLETTE.md du dépôt corabeille-production.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ids.dart';
import 'json.dart';
import 'vault.dart';

/// Adresse de réseau local (RFC 1918), écrite en chiffres.
bool _localAddress(String host) {
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) return false;
  final o = ip.rawAddress;
  return o[0] == 10 || (o[0] == 172 && o[1] >= 16 && o[1] <= 31) || (o[0] == 192 && o[1] == 168);
}

/// Contenu du QR d'enregistrement : `cbposte:1:<adresse>:<port>:<empreinte>:<code>`.
class PosteInvitation {
  const PosteInvitation(this.host, this.port, this.fingerprint, this.code);
  final String host;
  final int port;
  final String fingerprint;
  final String code;

  static PosteInvitation? parse(String raw) {
    final m = RegExp(r'^cbposte:1:([0-9.]{7,15}):([0-9]{1,5}):([0-9a-f]{64}):([0-9a-z]{6,16})$', caseSensitive: false)
        .firstMatch(raw.trim());
    if (m == null) return null;
    final port = int.parse(m.group(2)!);
    if (port < 1 || port > 65535 || !_localAddress(m.group(1)!)) return null;
    return PosteInvitation(m.group(1)!, port, m.group(3)!.toLowerCase(), m.group(4)!.toUpperCase());
  }
}

/// Poste enregistré sur cet appareil.
class PosteLink {
  const PosteLink(this.host, this.port, this.fingerprint, this.token);
  final String host;
  final int port;
  final String fingerprint;
  final String token;

  Map<String, dynamic> toJson() => {'host': host, 'port': port, 'fingerprint': fingerprint, 'token': token};

  static PosteLink? fromJson(Map<String, dynamic> j) => j['token'] is String && j['fingerprint'] is String && j['host'] is String
      ? PosteLink(j['host'] as String, asInt(j['port']), j['fingerprint'] as String, j['token'] as String)
      : null;
}

/// Le poste a répondu non ([status] 4xx ou 5xx).
class PosteRefused implements Exception {
  const PosteRefused(this.status, [this.message]);
  final int status;
  final String? message;
}

/// Pas de réponse du poste. [sent] : la demande est peut-être arrivée.
class PosteUnreachable implements Exception {
  const PosteUnreachable({required this.sent});
  final bool sent;
}

typedef PosteTransport = Future<(int, String)> Function(
  PosteLink link,
  String method,
  String path,
  Map<String, String> headers,
  String? body,
);

/// Demande HTTPS au poste. Aucune autorité publique n'est admise : le certificat présenté doit être
/// exactement celui dont l'empreinte a été lue dans le QR.
Future<(int, String)> posteHttps(
  PosteLink link,
  String method,
  String path,
  Map<String, String> headers,
  String? body,
) async {
  final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = const Duration(seconds: 6)
    ..findProxy = ((_) => 'DIRECT')
    ..badCertificateCallback = (cert, _, _) => '${sha256.convert(cert.der)}' == link.fingerprint;
  var sent = false;
  try {
    return await () async {
      final req = await client.openUrl(method, Uri(scheme: 'https', host: link.host, port: link.port, path: path));
      req.followRedirects = false;
      req.persistentConnection = false;
      headers.forEach(req.headers.set);
      if (body != null) {
        final bytes = utf8.encode(body);
        req.headers.contentType = ContentType.json;
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      sent = true;
      final res = await req.close();
      return (res.statusCode, await utf8.decodeStream(res));
    }()
        .timeout(const Duration(seconds: 25));
  } on IOException {
    throw PosteUnreachable(sent: sent);
  } on TimeoutException {
    throw PosteUnreachable(sent: sent);
  } on FormatException {
    throw PosteUnreachable(sent: sent);
  } finally {
    client.close(force: true);
  }
}

/// Ce que l'appareil garde : le poste enregistré et les actions sans réponse.
abstract class PosteStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class VaultPosteStore implements PosteStore {
  const VaultPosteStore();
  static const _vault = FlutterSecureStorage();
  @override
  Future<String?> read(String key) async => await vaultUsable() ? _vault.read(key: key) : null;
  @override
  Future<void> write(String key, String? value) async {
    if (!await vaultUsable()) return;
    value == null ? await _vault.delete(key: key) : await _vault.write(key: key, value: value);
  }
}

class MemoryPosteStore implements PosteStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

/// Action partie vers le poste, dont la réponse n'est pas revenue.
class PendingAction {
  const PendingAction(this.id, this.path, this.body);
  final String id;
  final String path;
  final String body;
}

class PosteService extends ChangeNotifier {
  PosteService({PosteStore store = const VaultPosteStore(), PosteTransport transport = posteHttps})
      : _store = store,
        _transport = transport;

  final PosteStore _store;
  final PosteTransport _transport;

  static const _kLink = 'cb-poste-lien';
  static const _kPending = 'cb-poste-attente';

  /// Même durée que sur le poste (décision du propriétaire : 5 minutes).
  static const idle = Duration(minutes: 5);
  static const _ping = Duration(minutes: 1);

  PosteLink? _link;
  String? _session;
  Map<String, dynamic>? _me;
  final _pending = <String, PendingAction>{};
  Future<void>? _loading;
  Timer? _idleTimer;
  DateTime _lastCall = DateTime.fromMillisecondsSinceEpoch(0);

  bool get registered => _link != null;
  String get address => _link?.host ?? '';
  Map<String, dynamic>? get me => _me;
  String get role => '${_me?['role'] ?? ''}';

  /// Action de la personne connectée, à renvoyer avant d'en faire une autre.
  PendingAction? get pending => _pending[_me?['id']];

  Future<void> load() => _loading ??= () async {
        try {
          final l = await _store.read(_kLink);
          if (l != null) _link = PosteLink.fromJson(jsonMap(jsonDecode(l)));
          final p = await _store.read(_kPending);
          if (p != null) {
            jsonMap(jsonDecode(p)).forEach((who, v) {
              final a = jsonMap(v);
              _pending[who] = PendingAction('${a['id']}', '${a['path']}', '${a['body']}');
            });
          }
        } catch (_) {
          // Coffre illisible : l'appareil s'enregistre à nouveau.
        }
        notifyListeners();
      }();

  Future<void> register(PosteInvitation i) async {
    await load();
    final link = PosteLink(i.host, i.port, i.fingerprint, '');
    final r = await _call('POST', '/v1/tablette', {'code': i.code}, link: link);
    _link = PosteLink(i.host, i.port, i.fingerprint, '${r['jeton']}');
    _closeSession();
    // Les actions en attente concernaient l'ancien enregistrement : le poste les refuserait.
    _pending.clear();
    await _store.write(_kLink, jsonEncode(_link!.toJson()));
    await _savePending();
    notifyListeners();
  }

  Future<void> forget() async {
    _link = null;
    _closeSession();
    _pending.clear();
    await _store.write(_kLink, null);
    await _savePending();
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> people() async => jsonList((await _call('GET', '/v1/personnes', null))['personnes']);

  Future<void> chooseCode(String oneTime, String code) =>
      _call('POST', '/v1/code', {'code_unique': oneTime.trim().toUpperCase(), 'code': code});

  Future<void> signIn(String person, String code) async {
    _session = '${(await _call('POST', '/v1/connexion', {'personne': person, 'code': code}))['session']}';
    try {
      _me = await _call('GET', '/v1/moi', null);
    } catch (_) {
      _session = null;
      rethrow;
    }
    touch();
    notifyListeners();
  }

  Future<void> signOut() async {
    if (_session == null) return;
    final left = _call('POST', '/v1/deconnexion', const {});
    _closeSession();
    notifyListeners();
    try {
      await left;
    } catch (_) {
      // Le poste ferme de lui-même une connexion inactive.
    }
  }

  /// La personne se sert de l'écran : la connexion reste ouverte, ici et sur le poste.
  void touch() {
    if (_session == null) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(idle, () => unawaited(signOut()));
    if (DateTime.now().difference(_lastCall) > _ping) {
      _lastCall = DateTime.now();
      unawaited(get('/v1/moi').then((_) {}, onError: (_) {}));
    }
  }

  Future<Map<String, dynamic>> get(String path) => _inSession('GET', path, null);

  /// Demande sans effet sur les fiches (code à usage unique) : la refaire est sans danger.
  Future<Map<String, dynamic>> ask(String path, Map<String, dynamic> body) => _inSession('POST', path, body);

  /// QR qui relie un autre appareil au même poste, avec le code que le poste vient de donner.
  String invitation(String code) => 'cbposte:1:${_link!.host}:${_link!.port}:${_link!.fingerprint}:$code'.toUpperCase();

  /// Lot présent dans un contenant, ou null.
  Future<Map<String, dynamic>?> lotIn(String container) async {
    final lot = (await _inSession('POST', '/v1/contenant', {'contenant': container}))['lot'];
    return lot is Map ? jsonMap(lot) : null;
  }

  /// Écriture faite une seule fois, même renvoyée.
  Future<Map<String, dynamic>> act(String path, Map<String, dynamic> body) =>
      _send(PendingAction(newUuid(), path, jsonEncode(body)), again: false);

  Future<Map<String, dynamic>> resend() => _send(pending!, again: true);

  Future<Map<String, dynamic>> _send(PendingAction a, {required bool again}) async {
    final who = '${_me?['id']}';
    // Gardée avant l'envoi : une tablette qui s'éteint au mauvais moment ne perd pas l'action.
    _pending[who] = a;
    await _savePending();
    var done = true;
    try {
      return await _inSession('POST', a.path, null, raw: a.body, action: a.id);
    } on PosteUnreachable catch (e) {
      done = !e.sent && !again;
      rethrow;
    } on PosteRefused catch (e) {
      // 401 : la personne se reconnecte puis renvoie. 5xx : on ne sait pas si c'est fait.
      done = e.status != 401 && e.status < 500;
      rethrow;
    } finally {
      if (done) _pending.remove(who);
      await _savePending();
      notifyListeners();
    }
  }

  Future<void> _savePending() => _store.write(
        _kPending,
        _pending.isEmpty
            ? null
            : jsonEncode(_pending.map((who, a) => MapEntry(who, {'id': a.id, 'path': a.path, 'body': a.body}))),
      );

  Future<Map<String, dynamic>> _inSession(
    String method,
    String path,
    Map<String, dynamic>? body, {
    String? raw,
    String? action,
  }) async {
    final session = _session;
    try {
      return await _call(method, path, body, raw: raw, action: action);
    } on PosteRefused catch (e) {
      if (e.status == 401 && session == _session) {
        _closeSession();
        notifyListeners();
      }
      rethrow;
    }
  }

  void _closeSession() {
    _idleTimer?.cancel();
    _session = null;
    _me = null;
  }

  Future<Map<String, dynamic>> _call(
    String method,
    String path,
    Map<String, dynamic>? body, {
    PosteLink? link,
    String? raw,
    String? action,
  }) async {
    final to = link ?? _link;
    if (to == null) throw const PosteRefused(401);
    _lastCall = DateTime.now();
    final (status, text) = await _transport(
      to,
      method,
      path,
      {
        if (to.token.isNotEmpty) 'X-CB-Tablette': to.token,
        if (link == null) 'X-CB-Session': ?_session,
        'X-CB-Action': ?action,
      },
      raw ?? (body == null ? null : jsonEncode(body)),
    );
    Map<String, dynamic> answer;
    try {
      answer = jsonMap(jsonDecode(text));
    } on FormatException {
      throw PosteRefused(status == 200 ? 500 : status);
    }
    if (status != 200) throw PosteRefused(status, answer['erreur'] as String?);
    return answer;
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }
}

/// Le poste de cet appareil (remplacé dans les essais).
PosteService poste = PosteService();

/// « 12,5 » avec 3 décimales devient 12500. Null si ce n'est pas un nombre positif lisible.
int? parseFixed(String text, int decimals) {
  final m = RegExp(r'^(\d{1,7})(?:[.,](\d+))?$').firstMatch(text.trim());
  final frac = m?.group(2) ?? '';
  if (m == null || frac.length > decimals) return null;
  return int.parse(m.group(1)! + frac.padRight(decimals, '0'));
}

/// 12500 avec 3 décimales devient « 12,5 » (« 12.5 » en anglais).
String formatFixed(int value, int decimals, String lang) {
  final s = '$value'.padLeft(decimals + 1, '0');
  final whole = s.substring(0, s.length - decimals);
  final frac = s.substring(s.length - decimals).replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? whole : '$whole${lang == 'en' ? '.' : ','}$frac';
}
