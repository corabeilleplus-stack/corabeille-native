// Demandes de retrait des livreurs (0201, propriétaire 21/12/2026) : solde, demande, retrait, refus.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/courier_payout.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show FilledButton, GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home,
  Map<String, http.Response Function()> replies,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return (replies[name] ?? () => _ok(true))();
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


Widget _home() => const Scaffold(body: SingleChildScrollView(child: PayoutRequestCard()));
const _p = '11111111-1111-4111-8111-111111111111';

void main() {
  testWidgets('solde : demande de tout le solde, montant trop grand refusé', (tester) async {
    final calls = await _show(tester, _home(), {
      'courierWallet': () => _ok({'active': true, 'phone_tail': '3456', 'balance_xof': 5000, 'payouts': []}),
      'courierPayoutRequest': () => _ok({'id': _p}),
    });
    expect(find.textContaining('3456'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cw-amount')), '9000');
    await tester.pump();
    expect(find.text('Le montant doit être entre 1 FCFA et votre solde.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('cw-ask'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('cw-amount')), '');
    await tester.pump();
    await tester.tap(find.byKey(const Key('cw-ask')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierPayoutRequest').single.$2, {'amount_xof': null});
    expect(find.text("Demande envoyée à l'équipe CORABEILLE."), findsOneWidget);
  });

  testWidgets('demande en attente : retirable ; refus avec sa raison', (tester) async {
    final calls = await _show(tester, _home(), {
      'courierWallet': () => _ok({
            'active': true,
            'balance_xof': 5000,
            'payouts': [
              {'id': _p, 'status': 'requested', 'amount_xof': 5000, 'requested_at': '2026-12-21T10:00:00Z', 'self_requested': true},
              {'id': 'p2', 'status': 'rejected', 'amount_xof': 3000, 'reject_reason': 'Contrôle des courses', 'requested_at': '2026-12-20T10:00:00Z'},
            ],
          }),
      'courierPayoutWithdraw': () => _ok({'withdrawn': true}),
    });
    expect(find.byKey(const Key('cw-ask')), findsNothing);
    expect(find.textContaining('Raison : Contrôle des courses'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cw-withdraw')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierPayoutWithdraw').single.$2, {'id': _p});
  });

  testWidgets('dossier non validé : pas de demande', (tester) async {
    await _show(tester, _home(), {
      'courierWallet': () => _ok({'active': false, 'balance_xof': 5000, 'payouts': []}),
    });
    expect(find.textContaining('pas encore validé'), findsOneWidget);
    expect(find.byKey(const Key('cw-ask')), findsNothing);
  });
}
