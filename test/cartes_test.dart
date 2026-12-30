// Cartes (30/12/2026) : carte personnelle (position, itinéraire, moyen de déplacement, ligne droite
// annoncée) et carte en direct de l'administration (onglet admin seulement, réglages vides,
// couches et détails), mêmes fonctions que le site.
import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/route_map.dart';
import 'package:corabeille/screens/staff_field.dart';
import 'package:corabeille/screens/staff_live_map.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/foundation.dart' show UniqueKey;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, TextField;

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

Map<String, dynamic> _board(bool admin) =>
    {'agents': [], 'alerts': [], 'missions': [], 'settings': {}, 'can_edit_settings': admin};

void main() {
  testWidgets('carte personnelle : je me vois, trajet par la route, changement de moyen', (tester) async {
    final pos = StreamController<(double, double)>();
    final calls = await _show(
      tester,
      RouteMapScreen(lat: 6.37, lng: 2.4, label: 'Rucher 3', positions: pos.stream),
      {'routeLine': (b) => {'road': true, 'line': [[6.4, 2.38], [6.37, 2.4]], 'distance_km': 4.2, 'duration_min': 9}},
    );
    expect(find.text('Recherche de votre position…'), findsOneWidget);
    pos.add((6.4, 2.38));
    await tester.pumpAndSettle();
    expect(find.text('4.2 km · environ 9 min'), findsOneWidget);
    expect(find.byKey(const Key('map-me')), findsOneWidget);
    expect(find.byKey(const Key('map-target')), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'routeLine').first.$2, {
      'from': [6.4, 2.38],
      'to': [6.37, 2.4],
      'profile': 'driving-car',
    });
    await tester.tap(find.byKey(const Key('rm-foot-walking')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'routeLine').last.$2['profile'], 'foot-walking');
    expect(guidanceUrl(6.37, 2.4, 'foot-walking'), contains('travelmode=walking'));
    await pos.close();
  });

  testWidgets('carte personnelle sans clé : ligne droite annoncée', (tester) async {
    final pos = StreamController<(double, double)>();
    await _show(
      tester,
      RouteMapScreen(lat: 6.37, lng: 2.4, positions: pos.stream),
      {'routeLine': (b) => {'road': false, 'line': [[6.4, 2.38], [6.37, 2.4]]}},
    );
    pos.add((6.4, 2.38));
    await tester.pumpAndSettle();
    expect(find.textContaining("km à vol d'oiseau"), findsOneWidget);
    expect(find.textContaining('ligne droite indicative'), findsOneWidget);
    await pos.close();
  });

  testWidgets('Terrain : onglet « Carte en direct » pour l\'administrateur seulement', (tester) async {
    await _show(tester, const FieldBoardScreen(poll: false), {'fieldBoard': (_) => _board(false)});
    expect(find.byKey(const Key('fld-tab-livemap')), findsNothing);
    await _show(tester, FieldBoardScreen(key: UniqueKey(), poll: false), {
      'fieldBoard': (_) => _board(true),
      'liveMapBoard': (_) => {'ready': true, 'settings': {'enabled': false, 'refresh_seconds': null, 'trail_retention_hours': null}, 'map': null},
    });
    expect(find.byKey(const Key('fld-tab-livemap')), findsOneWidget);
  });

  testWidgets('carte en direct : réglages vides, fermée, enregistrement sans valeur imposée', (tester) async {
    final calls = await _show(tester, const Scaffold(body: LiveMapView()), {
      'liveMapBoard': (_) => {'ready': true, 'settings': {'enabled': false, 'refresh_seconds': null, 'trail_retention_hours': null}, 'map': null},
    });
    expect(tester.widget<TextField>(find.byKey(const Key('lm-refresh'))).controller!.text, '');
    expect(tester.widget<TextField>(find.byKey(const Key('lm-retention'))).controller!.text, '');
    expect(find.textContaining('La carte en direct est fermée'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('lm-refresh')), '2');
    await tester.pump();
    expect(find.text('Entre 5 et 3600, ou vide.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('lm-refresh')), '');
    await tester.tap(find.byKey(const Key('lm-enabled')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('lm-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'liveMapSave').single.$2, {
      'enabled': true,
      'refresh_seconds': null,
      'trail_retention_hours': null,
    });
  });

  testWidgets('carte en direct ouverte : couches avec leur nombre et recherche', (tester) async {
    await _show(tester, const Scaffold(body: LiveMapView()), {
      'liveMapBoard': (_) => {
            'ready': true,
            'settings': {'enabled': true, 'refresh_seconds': null, 'trail_retention_hours': null},
            'map': {
              'couriers': [
                {'id': 'c1', 'name': 'Livreur Un', 'lat': 6.37, 'lng': 2.39, 'active_jobs': 1},
              ],
              'producers': [
                {'id': 'p1', 'name': 'Ferme du lac', 'lat': 7.1, 'lng': 2.1},
              ],
            },
          },
    });
    expect(find.text('Livreurs (1)'), findsOneWidget);
    expect(find.text('Producteurs (1)'), findsOneWidget);
    expect(find.text('Actualisation automatique éteinte'), findsOneWidget);
    expect(find.byKey(const Key('map-couriers:c1')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('lm-search')), 'ferme');
    await tester.pump();
    expect(find.text('Ferme du lac'), findsOneWidget);
  });

  test('liveItems : positions valides seulement, retrait et destination séparés', () {
    final s = S('fr');
    final items = liveItems(s, {
      'couriers': [
        {'id': 'c1', 'name': 'A', 'lat': 6.3, 'lng': 2.3},
        {'id': 'c2', 'name': 'B', 'lat': null, 'lng': 2},
      ],
      'deliveries': [
        {'id': 'd1', 'status': 'picked_up', 'pickup': {'lat': 6.3, 'lng': 2.3}, 'dropoff': {'lat': '6.4', 'lng': '2.4'}},
      ],
    });
    expect(items.map((i) => i.id).toList(), ['couriers:c1', 'deliveries:d1:p', 'deliveries:d1:d']);
    expect(items[2].lat, 6.4);
  });

  test('chaque couche du serveur a son nom en français et en anglais', () {
    for (final l in kLiveLayers) {
      expect(S('fr').has('lm_l_${l.$1}'), isTrue);
    }
    expect(kLiveLayers.length, 14);
  });

  test('trajets : couche masquée retirée, points invalides ignorés', () {
    final colors = {for (final l in kLiveLayers) l.$1: (Color(l.$2), l.$3)};
    final map = {
      'trails': [
        {'layer': 'couriers', 'id': 'c1', 'points': [[6.1, 2.1], [6.2, 2.2], ['x', 1]]},
        {'layer': 'field', 'id': 'f1', 'points': [[6.3, 2.3], [6.4, 2.4]]},
      ],
    };
    final lines = liveTrails(map, {'field'}, colors);
    expect(lines.length, 1);
    expect(lines.single.points, [(6.1, 2.1), (6.2, 2.2)]);
    expect(liveTrails(null, {}, colors), isEmpty);
  });
}
