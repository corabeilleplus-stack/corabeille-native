// Accès au serveur CORABEILLE. L'application native n'affiche aucune page web du site : elle
// n'appelle que les API publiques du serveur (règle des trois versions, 27/11/2026).
import 'dart:convert';
import 'dart:io' show File;

import 'package:http/http.dart' as http;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

import 'core/config.dart';
import 'core/device.dart' show isTelevision;
import 'core/updates.dart' show kAppVersion;
import 'models.dart';

const String kServer = String.fromEnvironment(
  'CORABEILLE_SERVER',
  defaultValue: 'https://corabeille.com',
);

class ReleaseItem {
  ReleaseItem({required this.fr, required this.en, required this.audience});
  final String fr;
  final String en;
  final List<String> audience;
  String text(String lang) => lang == 'en' && en.isNotEmpty ? en : fr;
}

class Release {
  Release({required this.date, required this.items});
  final DateTime? date;
  final List<ReleaseItem> items;
}

class ServerVersion {
  ServerVersion({required this.build, required this.releases});
  final String build;
  final List<Release> releases;

  factory ServerVersion.fromJson(Map<String, dynamic> j) {
    final rel = <Release>[];
    for (final r in (j['releases'] as List? ?? const [])) {
      if (r is! Map) continue;
      final items = <ReleaseItem>[];
      for (final it in (r['items'] as List? ?? const [])) {
        if (it is! Map) continue;
        items.add(
          ReleaseItem(
            fr: '${it['fr'] ?? ''}',
            en: '${it['en'] ?? ''}',
            audience: [for (final a in (it['for'] as List? ?? const [])) '$a'],
          ),
        );
      }
      rel.add(
        Release(date: DateTime.tryParse('${r['date'] ?? ''}'), items: items),
      );
    }
    return ServerVersion(build: '${j['build'] ?? ''}', releases: rel);
  }
}

/// Jeton de la personne connectée (null = visiteur).
typedef TokenProvider = Future<String?> Function();

/// Signature de l'application envoyée au serveur (aucune donnée personnelle) : la gestion affiche
/// « Application CORABEILLE · Téléphone Android » au lieu d'un appareil inconnu.
String get kUserAgent {
  final os = switch (defaultTargetPlatform) {
    TargetPlatform.android => isTelevision ? 'Android TV' : 'Android',
    TargetPlatform.iOS => 'iPhone',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.macOS => 'Macintosh',
    TargetPlatform.linux => 'Linux',
    _ => 'Autre',
  };
  return 'CORABEILLE-App/$kAppVersion ($os)';
}

class Api {
  Api({http.Client? client, this.base = kServer, TokenProvider? token})
    : _client = client ?? http.Client(),
      _token = token ?? (() async => null);
  final http.Client _client;
  final String base;
  TokenProvider _token;

  /// Branche la session (après l'ouverture de Supabase).
  void useToken(TokenProvider token) => _token = token;

  Future<Map<String, String>> _headers({bool json = false}) async {
    final t = await _token();
    return {
      'accept': 'application/json',
      // Reconnu par le serveur (liste des appareils de la gestion : « Application CORABEILLE »).
      'user-agent': kUserAgent,
      if (json) 'content-type': 'application/json',
      if (t != null && t.isNotEmpty) 'authorization': 'Bearer $t',
    };
  }

  Future<Map<String, dynamic>> _getAuth(String path) async {
    final res = await _client
        .get(Uri.parse('$base$path'), headers: await _headers())
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  Map<String, dynamic> _decode(http.Response res) {
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw ApiError(res.statusCode);
    }
    if (res.statusCode != 200) {
      final msg = body is Map ? body['error'] : null;
      throw ApiError(res.statusCode, msg is String ? msg : null);
    }
    if (body is! Map<String, dynamic>) throw ApiError(-1);
    return body;
  }

  // ── Contenus publics ─────────────────────────────────────────────────────────────────────
  Future<Showcase> showcase() async =>
      Showcase.fromJson(await _get('/api/app/v1/vitrine'));

  Future<Page<Item>> catalogue(
    ContentType type, {
    String? q,
    int page = 0,
    String? lang,
  }) async {
    final qp = {
      if (q != null && q.trim().length >= 2) 'q': q.trim(),
      if (page > 0) 'page': '$page',
      if (lang != null && lang != 'fr') 'langue': lang,
    };
    final path = Uri(
      path: '/api/app/v1/catalogue/${type.name}',
      queryParameters: qp.isEmpty ? null : qp,
    );
    final j = await _get(path.toString());
    return Page(
      items: [
        for (final x in (j['items'] as List? ?? const []))
          if (x is Map<String, dynamic>) Item.fromJson(type, x),
      ],
      nextPage: j['next_page'] is int ? j['next_page'] as int : null,
    );
  }

  Future<Item> detail(ContentType type, String id, {String? lang}) async {
    final qp = lang != null && lang != 'fr' ? {'langue': lang} : null;
    final path = Uri(
      path: '/api/app/v1/fiche/${type.name}/${Uri.encodeComponent(id)}',
      queryParameters: qp,
    );
    return Item.fromJson(type, await _get(path.toString()));
  }

  // ── Personne connectée ───────────────────────────────────────────────────────────────────
  Future<Me> me() async => Me.fromJson(await _getAuth('/api/app/v1/moi'));

  Future<(List<OrderSummary>, bool)> orders({
    String state = 'all',
    int page = 0,
  }) async {
    final path = Uri(
      path: '/api/app/v1/commandes',
      queryParameters: {'etat': state, 'page': '$page'},
    );
    final j = await _getAuth(path.toString());
    return (
      [
        for (final x in (j['items'] as List? ?? const []))
          if (x is Map<String, dynamic>) OrderSummary.fromJson(x),
      ],
      j['more'] == true,
    );
  }

  Future<OrderDetail> order(String id) async => OrderDetail.fromJson(
    await _getAuth('/api/app/v1/commandes/${Uri.encodeComponent(id)}'),
  );

  /// Téléchargement d'un fichier vers [path], avec l'avancement (octets reçus, total ou null).
  Future<void> download(
    Uri url,
    String path, {
    void Function(int got, int? total)? onProgress,
  }) async {
    final req = http.Request('GET', url)..headers['user-agent'] = kUserAgent;
    final res = await _client.send(req).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw ApiError(res.statusCode);
    final sink = File(path).openWrite();
    var got = 0;
    try {
      await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        got += chunk.length;
        onProgress?.call(got, res.contentLength);
      }
    } finally {
      await sink.close();
    }
  }

  /// Pont : la même fonction serveur que l'écran du site, avec les mêmes règles.
  Future<dynamic> fn(
    String name, [
    Map<String, dynamic> data = const {},
  ]) async {
    final res = await _client
        .post(
          Uri.parse('$base/api/app/v1/fn/$name'),
          headers: await _headers(json: true),
          body: jsonEncode(data),
        )
        .timeout(const Duration(seconds: 30));
    return _decode(res)['data'];
  }

  /// Envoi direct d'un fichier sur l'emplacement signé donné par le serveur (preuves, pièces,
  /// photos), comme `uploadToSignedUrl` sur le site : le fichier ne passe pas par l'application
  /// serveur et l'emplacement ne sert qu'une fois.
  Future<void> uploadSigned({
    required String bucket,
    required String path,
    required String token,
    required List<int> bytes,
    required String contentType,
  }) async {
    final uri = Uri.parse(
      '$kSupabaseUrl/storage/v1/object/upload/sign/$bucket/$path',
    ).replace(queryParameters: {'token': token});
    final res = await _client
        .put(
          uri,
          headers: {
            'apikey': kSupabasePublishableKey,
            'content-type': contentType,
            'x-upsert': 'false',
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode >= 300) {
      throw ApiError(res.statusCode, 'Envoi de la photo impossible.');
    }
  }

  /// Table anglaise des messages du serveur (mêmes textes que le site).
  Future<Map<String, String>> serverMessages(String lang) async {
    if (lang != 'en') return const {};
    final j = await _get('/api/app/v1/messages/en');
    return {
      for (final e in j.entries)
        if (e.value is String) e.key: e.value as String,
    };
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final res = await _client
        .get(Uri.parse('$base$path'), headers: {'accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    return _decode(res);
  }

  /// Le serveur répond-il ? (`/api/sante`)
  Future<bool> health() async {
    try {
      final j = await _get('/api/sante');
      return j['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  /// Version en ligne et nouveautés (`/api/version`).
  /// Urgence abeilles (docs/api/URGENCE-ABEILLES.md du site) : consignes, signalement, suivi.
  Future<Map<String, dynamic>> beeInfo() async {
    final j = await _get('/api/urgence-abeilles');
    return (j['data'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  Future<Map<String, dynamic>> bee(
    String action,
    Map<String, dynamic> body,
  ) async {
    final res = await _client
        .post(
          Uri.parse('$base/api/urgence-abeilles/$action'),
          headers: {
            'accept': 'application/json',
            'content-type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
    final j = _decode(res);
    return (j['data'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  /// Connexion d'une télévision par QR ou code (sans compte : /api/tv/v1/start puis /poll).
  Future<Map<String, dynamic>> tv(String action, Map<String, dynamic> body) async {
    final res = await _client
        .post(
          Uri.parse('$base/api/tv/v1/$action'),
          headers: await _headers(json: true),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
    return _decode(res);
  }

  /// Règles de CORABEILLE (politique générale, politiques des profils) et « À propos » : mêmes
  /// textes et mêmes versions que le site (src/lib/legal-docs.ts du serveur).
  Future<Map<String, dynamic>> legalDocs() => _get('/api/documents-legaux');

  /// Dernière version publiée de l'application (Android, Windows, Mac, Linux).
  Future<AppRelease?> latestApp() async =>
      AppRelease.fromJson(await _get('/api/application'));

  /// Adresse complète d'un chemin du serveur (téléchargements).
  Uri absolute(String pathOrUrl) => pathOrUrl.startsWith('http')
      ? Uri.parse(pathOrUrl)
      : Uri.parse('$base$pathOrUrl');

  Future<ServerVersion> version() async =>
      ServerVersion.fromJson(await _get('/api/version'));
}

/// Dernière version publiée de l'application native (`/api/application`).
class AppRelease {
  AppRelease({required this.version, required this.files, this.sha256 = const {}});
  final String version;
  final Map<String, String> files; // plateforme → adresse de téléchargement

  /// Empreinte SHA-256 publiée de chaque fichier (vérifiée avant l'installation).
  final Map<String, String> sha256;

  static AppRelease? fromJson(Map<String, dynamic> j) {
    final r = j['release'];
    if (r is! Map) return null;
    final files = <String, String>{};
    final sums = <String, String>{};
    for (final f in (r['files'] as List? ?? const [])) {
      if (f is! Map) continue;
      final p = '${f['platform'] ?? ''}';
      if (p.isNotEmpty && !files.containsKey(p)) {
        files[p] = '${f['url'] ?? ''}';
        final h = '${f['sha256'] ?? ''}'.toLowerCase();
        if (RegExp(r'^[0-9a-f]{64}$').hasMatch(h)) sums[p] = h;
      }
    }
    return AppRelease(version: '${r['version'] ?? ''}', files: files, sha256: sums);
  }
}

/// Vrai si la version [a] (« 1.2.3 ») est plus récente que [b].
bool isNewer(String a, String b) {
  List<int> p(String v) => [
    for (final x in v.split('.'))
      int.tryParse(x.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
  ];
  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    final m = i < x.length ? x[i] : 0, n = i < y.length ? y[i] : 0;
    if (m != n) return m > n;
  }
  return false;
}

class ApiError implements Exception {
  ApiError(this.status, [this.message]);
  final int status;

  /// Message du serveur (en français ; traduit à l'affichage par ServerMessages).
  final String? message;
  @override
  String toString() => 'ApiError($status)';
}
