// Caisses et charges (0181/0182) : administrateur et comptable, numéros masqués, compte de
// réception confirmé par code, charge et taux envoyés au serveur.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_treasury.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Map<String, dynamic> _board(String role) => {
  'me': 'u1',
  'is_admin': role == 'admin',
  'is_accountant': role == 'accountant',
  'boxes': [
    {
      'code': 'taxes',
      'label': 'Taxes et impôts',
      'description': "Pour l'État.",
      'fin_account': 'FUND_TAXES',
      'receiver': {'channel': 'momo', 'operator': 'mtn', 'number': '•••• 0001'},
    },
    {'code': 'benefice', 'label': 'Bénéfice', 'description': 'Au propriétaire.', 'fin_account': 'FUND_PROFIT', 'receiver': null},
  ],
  'activities': [
    {'code': 'boutique', 'label': 'Boutique'},
  ],
  'costs': [
    {
      'id': 'c1',
      'label': 'Ordinateur exemple',
      'nature': 'depreciation',
      'activity': 'boutique',
      'purchase_xof': 1000,
      'life_months': 3,
      'monthly_cost_xof': 334,
      'start_on': '2026-12-01',
      'active': true,
    },
  ],
  'summary': {
    'byActivity': {'boutique': 334},
    'common': 0,
    'total': 334,
    'running': 1,
  },
  'rates': [
    {'activity': 'boutique', 'fund': 'FUND_CHARGES', 'pct': 10},
  ],
  'margin_funds': kMarginFunds,
  'funds': [
    {'code': 'FUND_CHARGES', 'name_fr': 'Plateforme'},
    {'code': 'FUND_PROFIT', 'name_fr': 'Bénéfice'},
  ],
  'settings': {'reserve_target_months': 3},
};

Future<List<(String, Map<String, dynamic>)>> _pump(WidgetTester tester, String role) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      if (name == 'treasuryBoard') return _ok(_board(role));
      return _ok({'ok': true});
    }),
  );
  await tester.pumpWidget(
    AppScope(
      api: api,
      auth: FakeAuth(signedIn: true),
      cart: Cart(),
      messages: ServerMessages(),
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const TreasuryScreen(balances: {'FUND_TAXES': 0}),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('reste au Bénéfice', () {
    expect(profitShare({'A': 12.5, 'B': 3.3}), 84.2);
    expect(profitShare({}), 100);
  });

  testWidgets('administrateur : caisses masquées, charges, réserve, taux ; compte confirmé par code', (tester) async {
    final calls = await _pump(tester, 'admin');
    expect(find.textContaining('•••• 0001'), findsOneWidget);
    expect(find.textContaining('Aucun compte de réception'), findsOneWidget);
    expect(find.text('Ordinateur exemple'), findsOneWidget);
    expect(find.byKey(const Key('trs-receiver-taxes')), findsOneWidget);
    expect(find.text('3 mois de charges en cours.'), findsOneWidget);
    expect(find.text('90 %'), findsOneWidget);

    await tester.tap(find.byKey(const Key('trs-receiver-taxes')));
    await tester.pumpAndSettle();
    final ok = find.byKey(const Key('trs-receiver-ok'));
    expect(tester.widget<FilledButton>(ok).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('trs-number')), '0100000000');
    await tester.pumpAndSettle();
    await tester.tap(ok);
    await tester.pumpAndSettle();
    // Le code est demandé avant toute écriture.
    expect(calls.any((c) => c.$1 == 'accountSendCode' && c.$2['purpose'] == 'treasury'), isTrue);
    expect(calls.any((c) => c.$1 == 'treasuryReceiverSave'), isFalse);
  });

  testWidgets('comptable : pas de compte de réception ; charge et taux envoyés', (tester) async {
    final calls = await _pump(tester, 'accountant');
    expect(find.byKey(const Key('trs-receiver-taxes')), findsNothing);

    await tester.tap(find.byKey(const Key('trs-cost-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('trs-cost-label')), 'Hébergement exemple');
    await tester.enterText(find.byKey(const Key('trs-cost-monthly')), '500');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trs-cost-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'treasuryCostSave').single.$2, {
      'label': 'Hébergement exemple',
      'nature': 'platform',
      'activity': null,
      'monthly_xof': 500,
      'active': true,
    });

    await tester.tap(find.byKey(const Key('trs-propose-boutique')));
    await tester.pumpAndSettle();
    expect(find.text('Reste au Bénéfice : 90 %'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('trs-rate-FUND_CHARGES')), '20');
    await tester.pumpAndSettle();
    expect(find.text('Reste au Bénéfice : 80 %'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('trs-rate-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('trs-rate-note')), 'Révision mensuelle');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('trs-rate-send')));
    await tester.tap(find.byKey(const Key('trs-rate-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'treasuryRatesPropose').single.$2, {
      'activity': 'boutique',
      'rates': {'FUND_CHARGES': 20},
      'note': 'Révision mensuelle',
    });
  });
}
