// Terrain côté responsable : alerte vue puis résolue, mission envoyée, message à un agent.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_field.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _agent = '11111111-2222-4333-8444-555555555555';
const _alert = '22222222-2222-4333-8444-555555555555';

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
        case 'fieldBoard':
          return _ok({
            'in_work_hours': true,
            'agents': [
              {'user_id': _agent, 'name': 'Koffi', 'phone': '+22900000000', 'consented': true, 'fresh': true, 'lat': 6.4, 'lng': 2.3, 'unread': 1},
            ],
            'missions': [],
            'alerts': [
              {'id': _alert, 'user_id': _agent, 'kind': 'piqures', 'body': 'Plusieurs piqûres', 'created_at': '2026-12-09T08:00:00Z'},
            ],
          });
        case 'fieldThread':
          return _ok([
            {'id': 1, 'from_agent': true, 'body': 'Je suis au rucher', 'created_at': '2026-12-09T08:01:00Z'},
          ]);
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
  testWidgets('alerte : vue puis résolue avec une note', (tester) async {
    final calls = await _show(tester, const FieldBoardScreen(poll: false));
    expect(find.text('Piqûres · Koffi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fld-ack-$_alert')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldHandleAlert').single.$2, {'alert_id': _alert, 'action': 'ack'});
    await tester.tap(find.byKey(const Key('fld-resolve-$_alert')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fld-text')), 'Soigné sur place');
    await tester.tap(find.byKey(const Key('fld-text-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldHandleAlert').last.$2,
        {'alert_id': _alert, 'action': 'resolve', 'note': 'Soigné sur place'});
  });

  testWidgets('nouvelle mission pour un technicien', (tester) async {
    final calls = await _show(tester, const FieldBoardScreen(poll: false));
    await tester.tap(find.text('Missions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fld-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fld-m-title')), 'Visite rucher Allada');
    await tester.tap(find.byKey(const Key('fld-m-agent')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Koffi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fld-m-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldSaveMission').single.$2,
        {'title': 'Visite rucher Allada', 'assignee_id': _agent});
  });

  testWidgets('message à un agent', (tester) async {
    final calls = await _show(tester, const FieldBoardScreen(poll: false));
    await tester.tap(find.text('Équipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fld-msg-$_agent')));
    await tester.pumpAndSettle();
    expect(find.text('Je suis au rucher'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('fld-msg-input')), 'J\'arrive');
    await tester.tap(find.byKey(const Key('fld-msg-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldSendMessage').single.$2, {'agent_id': _agent, 'body': 'J\'arrive'});
  });
}
