// Onglet Gestion du producteur : argent, mouvement de stock, seuil d'alerte, récolte, dépense,
// statistiques, historique filtré, relevé PDF.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/producer_manager.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'producerManager':
          return _ok({
            'money': [
              {'month': '2026-12', 'income_corabeille': 30000, 'income_other': 5000, 'expenses': 8000, 'profit': 27000},
            ],
            'stock': [
              {'item': 'gombo', 'label': 'Gombo', 'unit': 'kg', 'on_hand': 12, 'produced': 20, 'sold_corabeille': 6, 'sold_other': 2, 'lost': 0},
            ],
            'batches': [],
            'sites': [],
            'expenses': [],
          });
        case 'producerGestionStaff':
          return _ok({
            'money': [
              {'month': '2026-12', 'income_corabeille': 30000, 'income_other': 0, 'expenses': 0, 'profit': 30000},
            ],
            'stock': [
              {'item': 'gombo', 'label': 'Gombo', 'unit': 'kg', 'on_hand': 4, 'produced': 4},
            ],
            'batches': [], 'sites': [], 'expenses': [],
          });
        case 'producerStockAlerts':
          return _ok([]);
        case 'producerStats':
          return _ok({
            'months': [
              {'month': '2026-11', 'corabeille_xof': 20000, 'other_xof': 0, 'qty': 10, 'rating': 4.5},
              {'month': '2026-12', 'corabeille_xof': 30000, 'other_xof': 5000, 'qty': 14, 'rating': null},
            ],
            'totals': {'corabeille_xof': 50000, 'other_xof': 5000, 'qty': 24},
            'rating': {'average': 4.5, 'count': 2},
            'pickups': {'collected': 5, 'prep_minutes': 40},
            'top': [
              {'name': 'Gombo frais', 'qty': 24, 'net_xof': 50000},
            ],
          });
        case 'producerHistory':
          return _ok({
            'rows': [
              {'at': '2026-12-10T10:00:00Z', 'kind': 'sale', 'group': 'ventes', 'data': {'qty': 2, 'product': 'Gombo', 'net_xof': 2550}},
              {'at': '2026-12-09T10:00:00Z', 'kind': 'expense', 'group': 'argent', 'data': {'label': 'Sacs', 'amount_xof': 1500}},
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
      home: Scaffold(body: child),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('période et texte d\'historique', () {
    final b = periodBounds('quarter', now: DateTime(2026, 12, 14));
    expect((b.from, b.to), ('2026-10-01', '2026-12-14'));
    expect(historyText(S('fr'), {'kind': 'sale', 'data': {'qty': 2, 'product': 'Gombo', 'net_xof': 2550}}), 'Vente CORABEILLE : 2 × Gombo (2 550 F CFA pour vous)');
  });

  testWidgets('gestion : vente hors CORABEILLE, seuil d\'alerte, dépense', (tester) async {
    final calls = await _show(tester, const ProducerManagerPart(products: []));
    expect(find.text('27 000 F CFA'), findsOneWidget);
    expect(find.text('En stock : 12 kg'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pmg-move-vente_autre-gombo')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pmg-mv-qty')), '3');
    await tester.enterText(find.byKey(const Key('pmg-mv-amount')), '1500');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pmg-mv-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerStockMove').single.$2, {'kind': 'vente_autre', 'item': 'gombo', 'quantity': 3, 'amount_xof': 1500});
    await tester.tap(find.byKey(const Key('pmg-alert-gombo')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pmg-alert-field')), '5');
    await tester.tap(find.byKey(const Key('pmg-alert-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerStockAlertSave').single.$2, {'item': 'gombo', 'threshold': 5});
    await tester.ensureVisible(find.byKey(const Key('pmg-expense')));
    await tester.tap(find.byKey(const Key('pmg-expense')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pmg-ex-label')), 'Sacs de jute');
    await tester.enterText(find.byKey(const Key('pmg-ex-amount')), '2500');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pmg-ex-ok')));
    await tester.pumpAndSettle();
    final ex = calls.where((c) => c.$1 == 'producerExpenseAdd').single.$2;
    expect((ex['category'], ex['label'], ex['amount_xof']), ('semences', 'Sacs de jute', 2500));
  });

  testWidgets('statistiques et historique filtré', (tester) async {
    await _show(tester, const ProducerStatsPart());
    expect(find.text('1. Gombo frais'), findsOneWidget);
    expect(find.text('4.5 / 5'), findsOneWidget);
    await _show(tester, const ProducerHistoryPart());
    expect(find.text('Dépense : Sacs (1 500 F CFA)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pmg-h-ventes')));
    await tester.pumpAndSettle();
    expect(find.text('Dépense : Sacs (1 500 F CFA)'), findsNothing);
    expect(find.textContaining('Vente CORABEILLE'), findsOneWidget);
  });

  test('relevé de gestion en PDF', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bytes = await buildMoneyPdf(S('fr'), from: '2026-12-01', to: '2026-12-14', months: [
      ('déc. 2026', {'income_corabeille': 30000, 'income_other': 5000, 'expenses': 8000, 'profit': 27000}),
    ]);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  testWidgets('équipe : gestion d\'un producteur en lecture seule', (tester) async {
    final calls = await _show(tester, const ProducerManagerPart(products: [], producerId: 'p1'));
    expect(find.text('30 000 F CFA'), findsWidgets);
    expect(calls.where((c) => c.$1 == 'producerGestionStaff').single.$2['producer_id'], 'p1');
    expect(calls.where((c) => c.$1 == 'producerManager' || c.$1 == 'producerStockAlerts'), isEmpty);
    expect(find.byKey(const Key('pmg-batch')), findsNothing);
    expect(find.byKey(const Key('pmg-expense')), findsNothing);
    expect(find.byKey(const Key('pmg-move-perte-gombo')), findsNothing);
  });
}
