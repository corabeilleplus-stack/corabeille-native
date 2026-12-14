// Producteurs côté équipe : valider un dossier, accepter un produit avec son prix, relevé payé.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_producers.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, ValueKey, Widget;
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
        case 'producerDocsStaff':
          return _ok({
            'ready': true,
            'can_review': true,
            'compliance': {'missing': ['ifu']},
            'documents': [
              {'id': 'pd-1', 'kind': 'identite', 'status': 'pending', 'url': null},
            ],
          });
        case 'producersBoard':
          return _ok({
            'is_admin': true,
            'scope': 'full',
            'profiles': [{'user_id': 'p1', 'display_name': 'Rucher Koffi', 'status': 'submitted', 'city': 'Djougou'}],
            'links': [{'product_id': 'miel1', 'producer_id': 'p1', 'status': 'proposed', 'proposed_price_xof': 4000}],
            'products': [{'id': 'miel1', 'name': 'Miel de karité'}],
            'statements': [{'id': _id, 'code': 'REL-ABCDEFGH', 'producer_id': 'p1', 'net_xof': 50000, 'status': 'issued'}],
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
  testWidgets('valider un dossier, accepter un produit avec son prix, relevé payé', (tester) async {
    final calls = await _show(tester, const ProducersStaffScreen());
    await tester.tap(find.byKey(const Key('pa-verify-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pa-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerReview').single.$2, {'producer_id': 'p1', 'decision': 'verified'});
    await tester.tap(find.text('Produits proposés'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pa-approve-miel1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pa-price')), '4500');
    await tester.tap(find.byKey(const Key('pa-price-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerReviewProduct').single.$2,
        {'product_id': 'miel1', 'decision': 'approve', 'price_xof': 4500});
    await tester.ensureVisible(find.text('Relevés'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relevés'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pa-st-menu-$_id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relevé payé').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pay-reason')), 'MTN-778899');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pay-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerPayStatement').single.$2, {'statement_id': _id, 'reference': 'MTN-778899'});
  });

  testWidgets('pièces d\'un producteur : lues et acceptées', (tester) async {
    final calls = await _show(tester, const ProducersStaffScreen());
    final btn = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('pa-docs-'));
    await tester.ensureVisible(btn.first);
    await tester.pumpAndSettle();
    await tester.tap(btn.first);
    await tester.pumpAndSettle();
    expect(find.text('Manque : IFU'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pa-doc-ok-pd-1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerDocReview').single.$2, {'id': 'pd-1', 'decision': 'approved'});
  });
}
