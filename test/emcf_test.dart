// Factures normalisées e-MCF : suivi, relance d'une facture en échec, envoi immédiat.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_emcf.dart';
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
        case 'emcfBoard':
          return _ok({
            'ready': true,
            'is_admin': true,
            'mode': 'test',
            'company_ifu_set': true,
            'rows': [
              {'id': _id, 'status': 'failed', 'amount_xof': 15000, 'order_number': 'CMD-2026-0042', 'last_error': 'Délai dépassé', 'attempts': 3},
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
  testWidgets('relancer une facture en échec, envoyer maintenant', (tester) async {
    final calls = await _show(tester, const EmcfScreen());
    expect(find.textContaining('CMD-2026-0042'), findsOneWidget);
    expect(find.text('Essai (DGI test)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('emcf-retry-$_id')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'emcfRetry').single.$2, {'id': _id});
    await tester.tap(find.byKey(const Key('emcf-run')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'emcfRunNow'), isTrue);
  });
}
