// Remboursements de l'équipe : étudier, accepter avec la faute, refuser, rembourser, ouvrir un dossier.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_refunds.dart';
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
        case 'refundClaimsList':
          return _ok({
            'ready': true,
            'counts': {'submitted': 1, 'validated': 0, 'rejected': 0},
            'claims': [
              {
                'id': _id,
                'order_id': 'o1',
                'status': 'submitted',
                'reason': 'Colis jamais reçu',
                'amount_paid_xof': 12000,
                'proofs': [],
                'own': false,
                'order': {'order_number': 'CMD-2026-0042', 'customer_name': 'Awa'},
                'preview': {
                  'client': {'refund': 9000},
                  'corabeille': {'refund': 12000},
                },
              },
            ],
            'without_claim': [
              {'id': 'o2', 'order_number': 'CMD-2026-0050', 'customer_name': 'Koffi', 'payment_issue': 'amount_mismatch'},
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
  testWidgets('accepter un dossier avec la faute de CORABEILLE', (tester) async {
    final calls = await _show(tester, const RefundsScreen());
    expect(find.text('CMD-2026-0042 · Awa'), findsOneWidget);
    expect(find.text('Montant payé différent du montant attendu'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rf-validate-$_id')));
    await tester.pumpAndSettle();
    expect(find.textContaining('12'), findsWidgets);
    await tester.tap(find.byKey(const Key('rf-fault-corabeille')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'refundReview').single.$2,
        {'claim_id': _id, 'decision': 'validated', 'fault': 'corabeille'});
  });

  testWidgets('refuser avec un motif ; ouvrir un dossier pour un débit sans dossier', (tester) async {
    final calls = await _show(tester, const RefundsScreen());
    await tester.tap(find.byKey(const Key('rf-reject-$_id')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rf-reason')), 'Livré et signé par le client');
    await tester.pump();
    await tester.tap(find.byKey(const Key('rf-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'refundReview').single.$2,
        {'claim_id': _id, 'decision': 'rejected', 'note': 'Livré et signé par le client'});
    await tester.tap(find.text('Ouvrir un dossier'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rfo-reason')), 'Débit au mauvais montant, à rendre');
    await tester.pump();
    await tester.tap(find.byKey(const Key('rfo-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'refundOpenFor').single.$2,
        {'order_id': 'o2', 'reason': 'Débit au mauvais montant, à rendre'});
  });
}
