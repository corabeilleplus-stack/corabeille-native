// Urgences abeilles côté équipe : liste, classer le lieu, désigner un intervenant, faire avancer.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_bee_alerts.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'beeAlertBoard':
          return _ok({
            'items': [
              {'id': _id, 'code': 'UA-0042', 'city': 'Parakou', 'district': 'Zongo', 'status': 'a_assigner', 'danger': true, 'place_kind': 'unknown'},
            ],
          });
        case 'beeAlertDetail':
          return _ok({
            'staff': true,
            'alert': {'id': _id, 'code': 'UA-0042', 'status': 'assigne', 'city': 'Parakou', 'responder_id': 'r1', 'place_kind': 'public', 'media': []},
            'responders': [
              {'user_id': 'r1', 'name': 'Koffi', 'km': 2.5, 'phone': '+22901000001'},
              {'user_id': 'r2', 'name': 'Awa', 'km': 4.1, 'phone': null},
            ],
            'events': [
              {'kind': 'created', 'at': '2026-12-10T10:00:00Z', 'note': null},
            ],
            'payout': null,
          });
      }
      return _ok({'ok': true});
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
  testWidgets('liste des urgences en cours', (tester) async {
    await _show(tester, const BeeAlertsStaffScreen());
    expect(find.textContaining('UA-0042 · Parakou, Zongo'), findsOneWidget);
    expect(find.textContaining('Personne en danger'), findsOneWidget);
  });

  testWidgets('fiche : lieu privé, autre intervenant, en route', (tester) async {
    final calls = await _show(tester, const BeeAlertStaffDetail(id: _id));
    await tester.tap(find.byKey(const Key('bs-place-private')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bs-assign-r2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bs-st-en_route')));
    await tester.pumpAndSettle();
    final acts = calls.where((c) => c.$1 == 'beeAlertAct').map((c) => c.$2).toList();
    expect(acts, [
      {'id': _id, 'action': 'classer', 'value': 'private'},
      {'id': _id, 'action': 'assigner', 'value': 'r2'},
      {'id': _id, 'action': 'statut', 'value': 'en_route'},
    ]);
    expect(find.byKey(const Key('bs-assign-r1')), findsNothing);
  });
}
