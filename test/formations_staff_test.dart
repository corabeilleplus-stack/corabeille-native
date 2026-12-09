// Formations côté équipe : encaissé, inscriptions, paiement sur place.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_formations.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

void main() {
  testWidgets('inscription avec reste à payer : paiement sur place', (tester) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <(String, Map<String, dynamic>)>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        calls.add((name, jsonDecode(req.body) as Map<String, dynamic>));
        if (name == 'formationStaffBoard') {
          return _ok({
            'collected_xof': 25000,
            'sessions': [
              {'mode': 'classroom', 'starts_at': '2026-12-20T08:00:00Z', 'location': 'Abomey-Calavi', 'seats_left': 4, 'status': 'scheduled'},
            ],
            'registrations': [
              {'id': 'r1', 'full_name': 'Kossi A.', 'phone': '+22990000000', 'email': 'k@x.bj', 'plan': 'deposit', 'status': 'partially_paid', 'total_xof': 50000, 'paid_xof': 25000},
              {'id': 'r2', 'full_name': 'Awa B.', 'phone': '+22991111111', 'email': 'a@x.bj', 'plan': 'full', 'status': 'paid', 'total_xof': 50000, 'paid_xof': 50000},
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
        home: const FormationBoardScreen(formationId: 'f1', title: 'Initiation'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('4 places restantes'), findsOneWidget);
    await tester.tap(find.byKey(const Key('frm-filter-owing')));
    await tester.pumpAndSettle();
    expect(find.text('Awa B.'), findsNothing);
    await tester.tap(find.text('Kossi A.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('frm-pay-r1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('frm-amount')), '30000');
    await tester.tap(find.byKey(const Key('frm-amount-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Montant entre 1 et le reste à payer.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('frm-amount')), '25000');
    await tester.tap(find.byKey(const Key('frm-amount-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'formationRecordPayment').single.$2,
        {'registration_id': 'r1', 'amount_xof': 25000, 'method': 'on_site'});
  });
}
