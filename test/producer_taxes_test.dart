// Mes taxes du producteur (0192), comme sur le site : reversements (statut, référence, quittance
// par lien court), ventes sans retenue avec leur raison, retenues récentes ; invisible si le
// serveur refuse. Valeurs d'exemple seulement.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/producer_taxes.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, ListView, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget child, {bool allowed = true}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      if (name == 'ptaxMine') {
        if (!allowed) {
          return http.Response(jsonEncode({'ok': false, 'status': 403, 'error': 'forbidden'}), 403, headers: _json);
        }
        return _ok({
          'lines': [
            {'id': 1, 'label': 'Acompte exemple', 'pct': 1, 'base_xof': 35400, 'amount_xof': 354, 'created_at': '2026-11-20T10:00:00Z'},
          ],
          'remittances': [
            {'id': 'r1', 'month': '2026-11-01', 'total_xof': 954, 'status': 'paid', 'paid_reference': 'QUITTANCE-EX-1', 'has_receipt': true},
          ],
          'not_withheld': {'no_mandate': 2},
        });
      }
      if (name == 'ptaxReceiptUrl') return _ok({'url': 'https://stockage.exemple/quittance.pdf?token=x'});
      return _ok(null);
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
      home: Scaffold(body: ListView(children: [child])),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('mois du reversement', () {
    expect(taxMonth('2026-11-01'), '11/2026');
    expect(taxMonth(null), '—');
  });

  testWidgets('reversement payé avec quittance ; raisons des ventes sans retenue', (tester) async {
    final opened = <String>[];
    final calls = await _show(tester, MyTaxesSection(opener: (u) async => opened.add(u)));
    expect(find.text('Mes taxes'), findsOneWidget);
    expect(find.textContaining('mandat non signé (2)'), findsOneWidget);
    expect(find.textContaining('QUITTANCE-EX-1'), findsOneWidget);
    expect(find.textContaining('Acompte exemple'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ptx-receipt-r1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'ptaxReceiptUrl').single.$2, {'id': 'r1'});
    expect(opened, ['https://stockage.exemple/quittance.pdf?token=x']);
  });

  testWidgets('compte non producteur : rien d\'affiché', (tester) async {
    await _show(tester, const MyTaxesSection(), allowed: false);
    expect(find.byKey(const Key('my-taxes')), findsNothing);
  });
}
