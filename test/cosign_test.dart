// Contre-signatures : signer (comptable), refuser avec motif ; jamais sa propre demande.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_cosign.dart';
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
        case 'cosignQueue':
          return _ok({
            'me': 'u1',
            'items': [
              {'id': _id, 'source': 'refund', 'label': 'CMD-2026-0042', 'amount_xof': 150000, 'status': 'pending', 'requested_by': 'u2'},
              {'id': '22222222-3333-4444-8555-666666666666', 'source': 'producer', 'amount_xof': 90000, 'status': 'pending', 'requested_by': 'u1'},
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
  testWidgets('refuser avec motif ; sa propre demande ne se signe pas', (tester) async {
    final calls = await _show(tester, const CosignScreen());
    expect(find.textContaining('Remboursement · CMD-2026-0042'), findsOneWidget);
    expect(find.byKey(const Key('cos-approve-22222222-3333-4444-8555-666666666666')), findsNothing);
    expect(find.text('Votre demande : une autre personne doit signer.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cos-reject-$_id')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cos-reason')), 'Montant à revoir');
    await tester.pump();
    await tester.tap(find.byKey(const Key('cos-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'cosignDecide').single.$2,
        {'id': _id, 'approve': false, 'note': 'Montant à revoir'});
  });
}
