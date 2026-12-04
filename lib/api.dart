// Accès au serveur CORABEILLE. L'application native n'affiche aucune page web du site : elle
// n'appelle que les API publiques du serveur (règle des trois versions, 27/11/2026).
import 'dart:convert';

import 'package:http/http.dart' as http;

const String kServer = String.fromEnvironment('CORABEILLE_SERVER', defaultValue: 'https://corabeille.com');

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
        items.add(ReleaseItem(
          fr: '${it['fr'] ?? ''}',
          en: '${it['en'] ?? ''}',
          audience: [for (final a in (it['for'] as List? ?? const [])) '$a'],
        ));
      }
      rel.add(Release(date: DateTime.tryParse('${r['date'] ?? ''}'), items: items));
    }
    return ServerVersion(build: '${j['build'] ?? ''}', releases: rel);
  }
}

class Api {
  Api({http.Client? client, this.base = kServer}) : _client = client ?? http.Client();
  final http.Client _client;
  final String base;

  Future<Map<String, dynamic>> _get(String path) async {
    final res = await _client
        .get(Uri.parse('$base$path'), headers: {'accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw ApiError(res.statusCode);
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map<String, dynamic>) throw ApiError(-1);
    return body;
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
  Future<ServerVersion> version() async => ServerVersion.fromJson(await _get('/api/version'));
}

class ApiError implements Exception {
  ApiError(this.status);
  final int status;
  @override
  String toString() => 'ApiError($status)';
}
