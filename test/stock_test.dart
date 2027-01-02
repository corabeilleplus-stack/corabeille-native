// Produits et stock : stock bas, ajustement journalisé, rappel d'un lot.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_stock.dart';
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

final _products = [
  {'id': 'p1', 'name': 'Miel de karité 500 g', 'sku': 'MK500', 'stock': 3, 'threshold': 5, 'tracked': false, 'published': true},
  {'id': 'p2', 'name': 'Cire d\'abeille', 'sku': 'CIRE', 'stock': 40, 'threshold': 5, 'tracked': true, 'published': false},
];

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {Map<String, dynamic> lot = const {}}) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      switch (name) {
        case 'staffStockOverview':
          return _ok(_products);
        case 'productStockHistory':
          return _ok({
            'movements': [
              {'delta': 10, 'note': 'Réception', 'stock_after': 13, 'created_at': '2026-12-01T10:00:00Z'},
            ],
            'sales': [],
          });
        case 'listLots':
          return _ok([]);
        case 'getLot':
          return _ok({
            'lot': {'code': 'L-2026-07', 'status': 'active', 'products': {'name': 'Cire'}, ...lot},
            'units': [
              {'serial': 'A', 'status': 'in_stock'},
              {'serial': 'B', 'status': 'delivered'},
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
  testWidgets('liste : filtre « stock bas »', (tester) async {
    await _show(tester, const StockListScreen());
    expect(find.text('Miel de karité 500 g'), findsOneWidget);
    expect(find.text('Cire d\'abeille'), findsOneWidget);
    await tester.tap(find.byKey(const Key('stk-low')));
    await tester.pumpAndSettle();
    expect(find.text('Cire d\'abeille'), findsNothing);
    expect(find.text('Stock bas (1)'), findsOneWidget);
  });

  testWidgets('produit sans code : ajustement avec motif', (tester) async {
    final calls = await _show(tester, StockDetailScreen(productId: 'p1', product: _products.first));
    expect(find.text('Réception'), findsOneWidget);
    await tester.tap(find.byKey(const Key('stk-adjust')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirer'));
    await tester.enterText(find.byKey(const Key('stk-qty')), '2');
    await tester.enterText(find.byKey(const Key('stk-note')), 'Casse');
    await tester.tap(find.byKey(const Key('stk-adjust-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'adjustStock').single.$2,
        {'product_id': 'p1', 'delta': -2, 'note': 'Casse'});
  });

  testWidgets('produit suivi par code : pas d\'ajustement à la main', (tester) async {
    await _show(tester, StockDetailScreen(productId: 'p2', product: _products.last));
    expect(find.byKey(const Key('stk-adjust')), findsNothing);
  });

  testWidgets('lot : pots par état, rappel avec raison', (tester) async {
    final calls = await _show(tester, const LotScreen(lotId: '11111111-1111-4111-8111-111111111111'));
    expect(find.text('En stock : 1'), findsOneWidget);
    expect(find.text('Livrés : 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lot-recall')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lot-reason')), 'Taux d\'humidité trop élevé');
    await tester.tap(find.byKey(const Key('lot-recall-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'recallLot').single.$2,
        {'id': '11111111-1111-4111-8111-111111111111', 'reason': 'Taux d\'humidité trop élevé'});
  });

  testWidgets('lot rappelé à la miellerie : clients prévenus après confirmation', (tester) async {
    final calls = await _show(tester, const LotScreen(lotId: '11111111-1111-4111-8111-111111111111'),
        lot: {'status': 'recalled', 'recall_reason': 'Odeur anormale', 'recall_completed_at': null});
    expect(find.byKey(const Key('lot-recall')), findsNothing);
    await tester.tap(find.byKey(const Key('lot-tell')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'recallLot').single.$2,
        {'id': '11111111-1111-4111-8111-111111111111', 'reason': 'Odeur anormale'});
  });

  testWidgets('lot rappelé, clients déjà prévenus : aucun bouton', (tester) async {
    await _show(tester, const LotScreen(lotId: '11111111-1111-4111-8111-111111111111'),
        lot: {'status': 'recalled', 'recall_reason': 'Odeur anormale', 'recall_completed_at': '2027-01-02T10:00:00Z'});
    expect(find.byKey(const Key('lot-tell')), findsNothing);
  });
}
