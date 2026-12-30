// Facture normalisée e-MCF et essai avec la DGI dans l'application (30/12/2026), comme le site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/emcf_invoices.dart';
import 'package:corabeille/ui/normalized_invoice.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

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

const _invoice = {
  'type': 'FV',
  'number': 'C-12-full',
  'mode': 'test',
  'operator': 'Boutique en ligne',
  'client': {'name': 'CLIENT TEST SARL', 'ifu': '9999900000002'},
  'items': [
    {'name': 'Formation apicole', 'price': 5000, 'quantity': 2, 'taxGroup': 'A'},
    {'name': 'Miel 500 g', 'price': 3500, 'quantity': 3, 'taxGroup': 'B', 'taxSpecific': 300},
  ],
  'amounts': {'tb': 18, 'taa': 10000, 'tab': 10500, 'hab': 8898, 'vab': 1602, 'aib': 945, 'ts': 300, 'total': 21745},
  'aib': 'B',
  'total': 21745,
  'payments': [
    {'name': 'MOBILEMONEY', 'amount': 21745},
  ],
  'security': {
    'code': 'X537-E4DB-AJUU-HHXN-FWIS-FEKJ',
    'qr': 'F;TS01000001;X537E4DBAJUUHHXNFWISFEKJ;9999900000001;20261230150000',
    'nim': 'TS01000001',
    'counters': '10/10 FV',
    'datetime': '30/12/2026 15:00:00',
  },
};
const _seller = {'name': 'CORABEILLE', 'ifu': '9999900000001', 'rccm': 'RB/TEST', 'address': 'Cotonou'};

void main() {
  test('montants et quantités comme la DGI', () {
    expect(fiMoney(21745), '21 745');
    expect(fiQty(3.25), '3,25');
    expect(fiQty(2), '2');
    final rows = fiBreakdown({'taa': 1350, 'tab': 3600, 'hab': 3051, 'vab': 549});
    expect(rows.map((r) => r.group), ['A', 'B']);
    expect(rows[1].tax, 549);
  });

  testWidgets('facture normalisée : éléments de la DGI, bandeau de test', (tester) async {
    await _show(tester, const Scaffold(body: SingleChildScrollView(child: NormalizedInvoiceView(seller: _seller, invoice: _invoice))), {});
    expect(find.text('FACTURE DE VENTE'), findsOneWidget);
    expect(find.text('RCCM : RB/TEST'), findsOneWidget);
    expect(find.text('Nom : CLIENT TEST SARL'), findsOneWidget);
    expect(find.text('B - TAXABLE (18%)'), findsOneWidget);
    expect(find.text('AIB (5%)'), findsOneWidget);
    expect(find.text('Total : 21 745'), findsOneWidget);
    expect(find.text('MOBILE MONEY'), findsOneWidget);
    expect(find.text('X537-E4DB-AJUU-HHXN-FWIS-FEKJ'), findsOneWidget);
    expect(find.byKey(const Key('fi-test-banner')), findsNWidgets(2));
  });

  testWidgets('commande du client : facture confirmée, ouverture de la facture complète', (tester) async {
    final calls = await _show(tester, const Scaffold(body: SingleChildScrollView(child: OrderInvoicesCard(orderId: 'o1'))), {
      'emcfForOrder': (_) => [
            {'id': '11111111-1111-4111-8111-111111111111', 'type': 'FV', 'part': 'full', 'test': true, 'amount_xof': 21745, 'status': 'confirmed', 'code': 'X537-E4DB-AJUU-HHXN-FWIS-FEKJ', 'qr': 'F;TS01;X'},
          ],
      'emcfInvoiceDocument': (_) => {'seller': _seller, 'invoice': _invoice},
    });
    expect(find.text('Voir la facture normalisée'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inv-view-11111111-1111-4111-8111-111111111111')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('normalized-invoice')), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'emcfInvoiceDocument').single.$2, {'id': '11111111-1111-4111-8111-111111111111'});
  });

  testWidgets('essai : connexion, 20 cas, avoirs avec la référence d\'origine sans tirets', (tester) async {
    final calls = await _show(tester, const EmcfSelfTestScreen(), {
      'emcfSelfTestStatus': (_) => {'token': true, 'ok': true, 'ifu': '0202294802089', 'nim': 'TS01021038', 'emcf_status': 'Actif', 'token_valid': '2027-01-31T00:00:00+01:00'},
      'emcfSelfTestRun': (b) {
        final n = b['n'] as int;
        final code = 'ABCD-EFGH-IJKL-MNOP-QRST-${n.toString().padLeft(4, '0')}';
        return {'n': n, 'ok': true, 'amounts': {'total': 1000 * n}, 'security': {'code': code, 'counters': '$n/$n FV'}};
      },
    });
    expect(find.byKey(const Key('est-connected')), findsOneWidget);
    await tester.tap(find.byKey(const Key('est-run-all')));
    await tester.pumpAndSettle();
    final runs = calls.where((c) => c.$1 == 'emcfSelfTestRun').map((c) => c.$2).toList();
    expect(runs.map((r) => r['n']), List.generate(20, (i) => i + 1));
    expect(runs.firstWhere((r) => r['n'] == 6)['reference'], 'ABCDEFGHIJKLMNOPQRST0005');
    expect(runs.firstWhere((r) => r['n'] == 20)['reference'], 'ABCDEFGHIJKLMNOPQRST0019');
    expect(runs.firstWhere((r) => r['n'] == 1).containsKey('reference'), isFalse);
  });
}
