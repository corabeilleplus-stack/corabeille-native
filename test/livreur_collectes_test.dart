// Livreur (30/12/2026) : collectes chez les producteurs et collègue en difficulté, comme le site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/courier_extras.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, ListView, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home,
  Map<String, Object? Function(Map<String, dynamic>)> answers,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      final f = answers[name];
      return _ok(f == null ? {'ok': true} : f(body));
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('collectes : étape, code à montrer, carte, prendre une offre', (tester) async {
    final calls = await _show(
      tester,
      const Scaffold(body: CourierCollections(canAccept: true, poll: false)),
      {
        'courierCollectionsList': (_) => {
              'ready': true,
              'active': [
                {
                  'id': '11111111-1111-4111-8111-111111111111',
                  'status': 'assigned',
                  'order_number': 'C-12',
                  'pickup_label': 'Ferme du lac',
                  'pickup_lat': 6.5,
                  'pickup_lng': 2.4,
                  'earning_xof': 1500,
                  'producer_code': '4821',
                },
              ],
              'offers': [
                {'id': '22222222-2222-4222-8222-222222222222', 'pickup_label': 'Rucher Sud', 'to_pickup_km': 3.2, 'trip_km': 9, 'earning_xof': 2000},
              ],
            },
      },
    );
    expect(find.text('Collectes chez les producteurs'), findsOneWidget);
    expect(find.text('Ferme du lac'), findsOneWidget);
    expect(find.text('4821'), findsOneWidget);
    expect(find.text('Voir sur la carte'), findsOneWidget);
    await tester.tap(find.byKey(const Key('col-accept-22222222-2222-4222-8222-222222222222')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierCollectionAct').single.$2, {
      'run_id': '22222222-2222-4222-8222-222222222222',
      'action': 'accept',
      'lat': null,
      'lng': null,
    });
  });

  testWidgets('collectes : rien à afficher, rien de montré', (tester) async {
    await _show(tester, const Scaffold(body: CourierCollections(canAccept: true, poll: false)), {
      'courierCollectionsList': (_) => {'ready': true, 'active': [], 'offers': []},
    });
    expect(find.byKey(const Key('c-collections')), findsNothing);
  });

  testWidgets('collègue en difficulté : alerte, y aller, carte', (tester) async {
    await _show(tester, Scaffold(body: ListView(children: const [SosNearbyBanner(poll: false)])), {
      'courierSosNearby': (_) => {
            'ready': true,
            'alerts': [
              {'id': 'a1', 'name': 'Koffi', 'kind': 'panne', 'km': 1.4, 'lat': 6.4, 'lng': 2.4},
            ],
          },
    });
    expect(find.text("Panne : Koffi a besoin d'aide à 1.4 km"), findsOneWidget);
    expect(find.text('Y aller'), findsOneWidget);
    expect(find.text('Voir sur la carte'), findsOneWidget);
  });
}
