// Lot N7c (26/12/2026) : budgets de CORABEILLE, prestations, réglages et thèmes côté équipe.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_orgs.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Map<String, dynamic> _board(Map<String, bool> can) => {
      'can': can,
      'partners': [],
      'programs': [],
      'invitations': [],
      'budgets': [
        {'id': 'b1', 'title': 'Fête du miel', 'status': 'published', 'total_xof': 500000, 'raised_xof': 100000, 'target_kind': 'event', 'lines': [], 'tiers': []},
      ],
      'services': [],
      'fee_grid': [],
      'rules': [],
      'plans': [],
      'themes': [{'code': 'apiculture', 'label_fr': 'Apiculture', 'label_en': 'Beekeeping', 'active': true, 'position': 10}],
      'settings': {'access_days': null, 'invite_days': 14, 'late_cancel_fee_pct': 10, 'postpone_reply_days': 7, 'payout_hold_hours': 48, 'reminder_hours': [24, 2]},
    };

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Map<String, bool> can, String tab) async {
  tester.view.physicalSize = const Size(1280, 5000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return name == 'orgStaffBoard' ? _ok(_board(can)) : _ok({'id': 'x'});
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
      home: const StaffOrgsScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('so-tab-$tab')));
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

void main() {
  test('onglets : réglages pour l\'administration, thèmes seuls sinon', () {
    expect(orgStaffTabs({'budgets': true, 'services': true, 'settings': true}), ['budgets', 'services', 'settings']);
    expect(orgStaffTabs({'themes': true}), ['themes']);
    expect(orgStaffTabs({'money': true}), ['orgs', 'budgets', 'money']);
  });

  testWidgets('budget : total = somme des postes ; annulation avec motif', (tester) async {
    final calls = await _show(tester, {'budgets': true, 'budgetCancel': true}, 'budgets');
    await _tap(tester, 'sb-new');
    await _type(tester, 'sb-f-ref', 'evt-42');
    await _type(tester, 'sb-f-title', 'Fête du miel 2027');
    await _type(tester, 'sb-f-line-0', 'Salle');
    await _type(tester, 'sb-f-amount-0', '300000');
    await _tap(tester, 'sb-f-addline');
    await _type(tester, 'sb-f-line-1', 'Sonorisation');
    await _type(tester, 'sb-f-amount-1', '200000');
    await _tap(tester, 'sb-f-save');
    final b = calls.where((c) => c.$1 == 'corabBudgetSave').single.$2;
    expect(b['total_xof'], 500000);
    expect(b['evenement_id'], 'evt-42');
    expect(b['lines'], [{'label': 'Salle', 'amount_xof': 300000}, {'label': 'Sonorisation', 'amount_xof': 200000}]);
    expect(b['tiers'], isEmpty);

    expect(tester.widget<FilledButton>(find.byKey(const Key('sb-cancel-b1'))).onPressed, isNull);
    await _type(tester, 'sb-reason-b1', 'Pluie annoncée');
    await _tap(tester, 'sb-cancel-b1');
    expect(calls.where((c) => c.$1 == 'corabBudgetCancel').single.$2, {'id': 'b1', 'reason': 'Pluie annoncée'});
  });

  testWidgets('prestation : un kit exige la référence du produit', (tester) async {
    final calls = await _show(tester, {'services': true}, 'services');
    await _tap(tester, 'ss-new');
    await _type(tester, 'ss-f-label', 'Kit de démarrage');
    await _type(tester, 'ss-f-price', '15000');
    await tester.tap(find.byKey(const Key('ss-f-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kit (produit)').last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ss-f-save'))).onPressed, isNull);
    await _type(tester, 'ss-f-product', 'prod-kit-1');
    await _tap(tester, 'ss-f-save');
    expect(calls.where((c) => c.$1 == 'orgServiceSave').single.$2,
        {'kind': 'kit', 'label': 'Kit de démarrage', 'unit': 'per_seat', 'price_xof': 15000, 'product_id': 'prod-kit-1', 'active': true});
  });

  testWidgets('durées : seuls les champs modifiés partent, les autres réglages restent', (tester) async {
    final calls = await _show(tester, {'settings': true}, 'settings');
    expect(tester.widget<FilledButton>(find.byKey(const Key('st-fee-save'))).onPressed, isNull);
    await _type(tester, 'st-d-invite_days', '');
    await _type(tester, 'st-d-advance_max_pct', '30');
    await _tap(tester, 'st-d-save');
    expect(calls.where((c) => c.$1 == 'orgMoneySettingsSave').single.$2, {'invite_days': null, 'advance_max_pct': 30});
  });

  testWidgets('sans droit de réglage : seulement les thèmes', (tester) async {
    final calls = await _show(tester, {'themes': true}, 'themes');
    expect(find.byKey(const Key('st-themes')), findsOneWidget);
    expect(find.byKey(const Key('st-fee')), findsNothing);
    expect(find.byKey(const Key('st-durations')), findsNothing);
    await _tap(tester, 'st-theme-apiculture');
    expect(calls.where((c) => c.$1 == 'orgThemeSave').single.$2,
        {'code': 'apiculture', 'label_fr': 'Apiculture', 'label_en': 'Beekeeping', 'active': false, 'position': 10});
  });
}
