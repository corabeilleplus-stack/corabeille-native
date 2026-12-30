// B-03 (30/12/2026) : à confirmer, envoyé par un logiciel de terrain, comme le site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/software_pending.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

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
  testWidgets('rien en attente : rien d\'affiché', (tester) async {
    await _show(tester, const Scaffold(body: SoftwarePendingCard()), {
      'bourseSoftwarePending': (_) => {'ready': true, 'items': []},
    });
    expect(find.byKey(const Key('bsp-card')), findsNothing);
  });

  testWidgets('récolte en attente : confirmer, sinistre : refuser', (tester) async {
    final calls = await _show(tester, const Scaffold(body: SoftwarePendingCard()), {
      'bourseSoftwarePending': (_) => {
            'ready': true,
            'items': [
              {'id': 'p1', 'kind': 'harvest', 'kg': 42.5, 'on': '2026-12-20', 'created_at': '2026-12-30T08:00:00Z', 'proofs': 2},
              {'id': 'p2', 'kind': 'claim', 'claim_kind': 'theft', 'description': 'Deux ruches volées.', 'created_at': '2026-12-30T08:00:00Z', 'proofs': 1},
            ],
          },
      'bourseSoftwareDecide': (b) => {'id': b['id'], 'status': b['decision'] == 'confirm' ? 'confirmed' : 'rejected', 'code': 'ok'},
    });
    expect(find.text('Récolte de 42.5 kg du 2026-12-20'), findsOneWidget);
    expect(find.text('Sinistre : vol'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bsp-confirm-p1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'bourseSoftwareDecide').first.$2, {'id': 'p1', 'decision': 'confirm'});
    await tester.tap(find.byKey(const Key('bsp-reject-p2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'bourseSoftwareDecide').last.$2, {'id': 'p2', 'decision': 'reject'});
  });
}
