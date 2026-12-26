// Lot N7b (26/12/2026) : argent des organisations côté comptable et administration.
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
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, OutlinedButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

final _finance = {
  'accounts': [
    {'id': 'a1', 'partner_id': 'p1', 'kind': 'momo', 'provider': 'MTN', 'holder_name': 'Ruche Verte', 'last4': '4567', 'proof_path': 'partner-docs/u1/rib.pdf', 'status': 'review', 'added_at': '2026-12-20T10:00:00Z'},
    {'id': 'a2', 'partner_id': 'p1', 'kind': 'momo', 'provider': 'Moov', 'last4': '1111', 'status': 'active'},
  ],
  'payouts': [
    {'id': 'po1', 'partner_id': 'p1', 'kind': 'final', 'gross_xof': 100000, 'payout_fee_xof': 1000, 'net_xof': 99000, 'status': 'approved', 'requested_at': '2026-12-22T10:00:00Z'},
  ],
  'refunds': [
    {'id': 'r1', 'amount_xof': 5000, 'reason': 'session_cancelled', 'status': 'due', 'created_at': '2026-12-23T10:00:00Z'},
  ],
  'supports': [],
  'proofs': [
    {'id': 't1', 'program_id': 'g1', 'amount_xof': 20000, 'external_ref': 'VIR-001', 'file_path': 'partner-docs/u2/v.pdf', 'submitted_at': '2026-12-24T10:00:00Z', 'mine': true},
    {'id': 't2', 'program_id': 'g1', 'amount_xof': 15000, 'external_ref': 'VIR-002', 'file_path': 'partner-docs/u2/w.pdf', 'submitted_at': '2026-12-24T11:00:00Z', 'mine': false},
  ],
  'programs': [
    {'id': 'g1', 'partner_id': 'p1', 'title': 'Journée du miel', 'status': 'published', 'due_xof': 20000, 'balance_xof': 3000, 'last_end': '2026-12-01T18:00:00Z'},
  ],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, {bool admin = false}) async {
  tester.view.physicalSize = const Size(1280, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgStaffBoard' => _ok({
            'can': {'money': true, 'settings': admin},
            'partners': [{'id': 'p1', 'name': 'Ruche Verte SARL', 'org_status': 'approved', 'documents': []}],
            'programs': [],
            'invitations': [],
            'settings': {},
          }),
        'orgFinanceBoard' => _ok(_finance),
        _ => _ok(true),
      };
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
  await tester.tap(find.byKey(const Key('so-tab-money')));
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('comptable : compte à vérifier, envoi noté à la main, preuve d\'un autre', (tester) async {
    final calls = await _show(tester);
    expect(find.byKey(const Key('sm-acc-a1')), findsOneWidget);
    expect(find.byKey(const Key('sm-acc-a2')), findsNothing);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('sm-acc-no-a1'))).onPressed, isNull);
    await _tap(tester, 'sm-acc-ok-a1');
    expect(calls.where((c) => c.$1 == 'orgPayoutAccountReview').single.$2, {'account_id': 'a1', 'approve': true});

    // Pas d'envoi Mobile Money pour le comptable (administration seulement).
    expect(find.byKey(const Key('sm-po-send-po1')), findsNothing);
    await tester.enterText(find.byKey(const Key('sm-po-ref-po1')), 'BENIN-778');
    await tester.pump();
    await _tap(tester, 'sm-po-manual-po1');
    expect(calls.where((c) => c.$1 == 'orgPayoutManual').single.$2, {'payout_id': 'po1', 'reference': 'BENIN-778'});

    expect(find.byKey(const Key('sm-pr-mine-t1')), findsOneWidget);
    expect(find.byKey(const Key('sm-pr-ok-t1')), findsNothing);
    await _tap(tester, 'sm-pr-ok-t2');
    expect(calls.where((c) => c.$1 == 'orgTransferReview').single.$2, {'id': 't2', 'approve': true});
  });

  testWidgets('administration : envoi Mobile Money, dépôt et clôture avec référence', (tester) async {
    final calls = await _show(tester, admin: true);
    await _tap(tester, 'sm-rf-send-r1');
    expect(calls.where((c) => c.$1 == 'pawapaySend').single.$2, {'source': 'org_refund', 'ref': 'r1'});

    await tester.enterText(find.byKey(const Key('sm-dep-amount')), '20000');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('sm-dep-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('sm-dep-ref')), 'BORD-55');
    await tester.pump();
    await _tap(tester, 'sm-dep-send');
    expect(calls.where((c) => c.$1 == 'orgCreditDeposit').single.$2, {'program_id': 'g1', 'amount_xof': 20000, 'channel': 'bank', 'ref': 'BORD-55'});

    expect(tester.widget<OutlinedButton>(find.byKey(const Key('sm-cl-close-g1'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('sm-cl-ref-g1')), 'RET-9');
    await tester.pump();
    await _tap(tester, 'sm-cl-close-g1');
    expect(calls.where((c) => c.$1 == 'orgProgramClose').single.$2, {'id': 'g1', 'leftover': 'refund', 'ref': 'RET-9'});
  });
}
