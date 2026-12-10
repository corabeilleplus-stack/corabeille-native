// Espace technicien terrain : accord sur la note d'information, démarrer / terminer une mission
// avec compte rendu, alerte, message ; chaque action porte un identifiant unique.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/field_space.dart';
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
const _m = '11111111-2222-4333-8444-555555555555';
final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {bool consented = false, String status = 'planned'}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (name == 'fieldHome') {
        return _ok({
          'is_agent': true,
          'consented': consented,
          'mode': 'off',
          'in_work_hours': false,
          'sos_phone': '+22990000000',
          'missions': [
            {'id': _m, 'title': 'Visite rucher Allada', 'status': status, 'site_label': 'Allada'},
          ],
          'alerts': [],
          'messages': [
            {'id': 1, 'mine': false, 'body': 'Bon courage', 'created_at': '2026-12-09T08:00:00Z'},
          ],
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
  testWidgets('accord sur la note d\'information (version du site)', (tester) async {
    final calls = await _show(tester, const FieldSpace(poll: false, locate: false));
    expect(find.byKey(const Key('fs-notice')), findsOneWidget);
    await tester.tap(find.byKey(const Key('fs-consent')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldConsent').single.$2, {'version': '2026-11-08'});
  });

  testWidgets('démarrer une mission', (tester) async {
    final calls = await _show(tester, const FieldSpace(poll: false, locate: false), consented: true);
    await tester.tap(find.byKey(const Key('fs-start-$_m')));
    await tester.pumpAndSettle();
    final b = calls.where((c) => c.$1 == 'fieldMissionAct').single.$2;
    expect(b['mission_id'], _m);
    expect(b['action'], 'start');
    expect(_uuid.hasMatch('${b['client_id']}'), isTrue);
  });

  testWidgets('hors téléphone : une mission planifiée ne se démarre pas', (tester) async {
    DeviceCaps.debugOverride = DeviceCaps.desktop;
    addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
    await _show(tester, const FieldSpace(poll: false, locate: false), consented: true);
    expect(find.byKey(const Key('fs-start-$_m')), findsNothing);
    expect(find.byKey(const Key('fs-phone-only-$_m')), findsOneWidget);
  });

  testWidgets('terminer une mission avec compte rendu', (tester) async {
    final calls = await _show(tester, const FieldSpace(poll: false, locate: false), consented: true, status: 'in_progress');
    await tester.tap(find.byKey(const Key('fs-end-$_m')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fs-report')), '12 ruches visitées');
    await tester.tap(find.byKey(const Key('fs-report-ok')));
    await tester.pumpAndSettle();
    final b = calls.where((c) => c.$1 == 'fieldMissionAct').single.$2;
    expect(b['action'], 'end');
    expect(b['report'], '12 ruches visitées');
  });

  testWidgets('alerte « piqûres » et message à l\'équipe', (tester) async {
    final calls = await _show(tester, const FieldSpace(poll: false, locate: false), consented: true);
    await tester.tap(find.byKey(const Key('fs-sos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fs-kind-piqures')));
    await tester.enterText(find.byKey(const Key('fs-alert-body')), 'Plusieurs piqûres');
    await tester.tap(find.byKey(const Key('fs-alert-send')));
    await tester.pumpAndSettle();
    final a = calls.where((c) => c.$1 == 'fieldRaiseAlert').single.$2;
    expect(a['kind'], 'piqures');
    expect(a['body'], 'Plusieurs piqûres');
    expect(a.containsKey('lat'), isTrue);
    expect(find.text('Bon courage'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('fs-msg-input')), 'Je suis arrivé');
    await tester.tap(find.byKey(const Key('fs-msg-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldSendMessage').single.$2['body'], 'Je suis arrivé');
  });
}
