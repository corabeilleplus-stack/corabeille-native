// Trajet sans réseau : points gardés avec leur heure, envoyés au retour du réseau (trackTrail).
import 'dart:convert';
import 'dart:io';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/tracking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _ok(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> pt(DateTime at, [double lat = 6.37]) =>
    {'at': at.toUtc().toIso8601String(), 'lat': lat, 'lng': 2.42};

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('trajet'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('points gardés sur le téléphone, espacés, sur 24 h au plus', () async {
    final q = TrailQueue('essai', dir: dir);
    final now = DateTime.now().toUtc();
    await q.add(pt(now.subtract(const Duration(hours: 25))));
    await q.add(pt(now.subtract(const Duration(minutes: 5))));
    await q.add(pt(now.subtract(const Duration(minutes: 5)).add(const Duration(seconds: 3))));
    await q.add(pt(now.subtract(const Duration(minutes: 4))));
    expect(q.points.length, 2);
    // Relu après un redémarrage de l'application.
    final again = TrailQueue('essai', dir: dir);
    await again.load();
    expect(again.points.length, 2);
  });

  test('envoi au retour du réseau ; sans réseau, les points restent', () async {
    final q = TrailQueue('essai', dir: dir);
    final now = DateTime.now().toUtc();
    await q.add(pt(now.subtract(const Duration(minutes: 2))));
    await q.add(pt(now.subtract(const Duration(minutes: 1))));

    var offline = true;
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        if (offline) throw http.ClientException('pas de réseau');
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _ok({'saved': 2, 'skipped': 0});
      }),
    );
    await q.flush(api, 'courier');
    expect(q.points.length, 2);

    offline = false;
    await q.flush(api, 'courier');
    expect(sent.single['kind'], 'courier');
    expect((sent.single['points'] as List).length, 2);
    expect(q.points, isEmpty);
    expect(File('${dir.path}/corabeille-trajet-essai.json').existsSync(), isFalse);
  });

  test('refus du serveur (hors course) : points effacés, jamais renvoyés', () async {
    final q = TrailQueue('essai', dir: dir);
    await q.add(pt(DateTime.now().toUtc()));
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'ok': false, 'status': 403, 'error': 'Accès refusé.'}),
          403,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await q.flush(api, 'field');
    expect(q.points, isEmpty);
  });
}
