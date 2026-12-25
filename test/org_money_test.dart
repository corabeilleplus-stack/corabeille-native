// Lot N5 (25/12/2026) : argent de l'organisation (comptes de versement, abonnement, pack, soutien) et
// argent d'un événement (séquestre, demande de versement).
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/media_upload.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/org_money.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _org = 'org-1';
const _prog = '11111111-2222-4333-8444-555555555555';

Map<String, dynamic> _partner({String tier = 'ambassador', String status = 'approved', List<Map<String, dynamic>> accounts = const []}) => {
      'id': _org, 'name': 'Ruche Verte SARL', 'org_status': status, 'org_tier': tier, 'my_role': 'owner',
      'pack_balance_xof': 12000, 'subscription': null, 'accounts': accounts, 'programs': [],
    };

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {Map<String, dynamic>? partner}) async {
  tester.view.physicalSize = const Size(1100, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  DeviceCaps.debugOverride = DeviceCaps.desktop;
  addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path.contains('/storage/')) return http.Response('{}', 200, headers: _json);
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgSpace' => _ok({'partners': [partner ?? _partner()], 'plans': [{'id': 'plan-1', 'label': 'Annuel', 'period': 'year', 'price_xof': 60000}]}),
        'orgDocUpload' => _ok({'bucket': 'partner-docs', 'path': 'u1/rib.pdf', 'token': 't', 'ref': 'partner-docs/u1/rib.pdf'}),
        'orgPayoutAccountAdd' => _ok({'id': 'acc-9', 'last4': '4567', 'status': 'code_sent', 'code_sent': true}),
        'orgSubscriptionStart' => _ok({'amount_xof': 0}),
        'orgSupportBoard' => _ok({'budgets': [{'id': 'bud-1', 'title': 'Fête du miel', 'raised_xof': 100000, 'total_xof': 500000, 'tiers': []}]}),
        'orgEscrow' => _ok({
            'state': {'collected_xof': 150000, 'refund_due_xof': 0, 'refunded_xof': 5000, 'paid_count': 30},
            'compute': {'collected_kept_xof': 145000, 'deposit_fees_xof': 2900, 'refund_fees_xof': 100, 'tools_xof': 10000, 'already_xof': 0, 'distributable_xof': 132000},
            'payouts': [{'id': 'po-1', 'kind': 'session', 'gross_xof': 20000, 'net_xof': 19500, 'status': 'sent', 'requested_at': '2027-02-11T10:00:00Z'}],
          }),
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ajouter un compte Mobile Money avec justificatif, puis saisir le code', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(800, 2)), 'rib.pdf', 'application/pdf');
    addTearDown(() => debugPickMedia = null);
    final calls = await _show(tester, const OrgMoneyScreen(partnerId: _org), partner: _partner(accounts: [
      {'id': 'acc-1', 'kind': 'momo', 'provider': 'MTN', 'holder_name': 'Ruche Verte', 'last4': '1234', 'status': 'code_sent'},
    ]));
    expect(find.text('Code à saisir'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('om-a-holder')), 'Ruche Verte SARL');
    await tester.enterText(find.byKey(const Key('om-a-number')), '0197000000');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('om-a-send'))).onPressed, isNull);
    await _tap(tester, 'om-a-proof');
    await _tap(tester, 'om-a-send');
    final a = calls.where((c) => c.$1 == 'orgPayoutAccountAdd').single.$2;
    expect(a, {'partner_id': _org, 'kind': 'momo', 'provider': 'MTN', 'holder_name': 'Ruche Verte SARL', 'number': '0197000000', 'proof_path': 'partner-docs/u1/rib.pdf'});

    await tester.enterText(find.byKey(const Key('om-code-acc-1')), '123456');
    await tester.pump();
    await _tap(tester, 'om-confirm-acc-1');
    expect(calls.where((c) => c.$1 == 'orgPayoutAccountConfirm').single.$2, {'account_id': 'acc-1', 'code': '123456'});
  });

  testWidgets('abonnement, pack et soutien : montant et référence demandés au serveur', (tester) async {
    final calls = await _show(tester, const OrgMoneyScreen(partnerId: _org));
    expect(find.textContaining('12'), findsWidgets);
    await _tap(tester, 'om-plan-buy-plan-1');
    expect(calls.where((c) => c.$1 == 'orgSubscriptionStart').single.$2, {'partner_id': _org, 'plan_id': 'plan-1'});
    expect(find.text("Rien n'est dû pour le moment."), findsOneWidget);
    expect(find.byKey(const Key('om-budget-bud-1')), findsOneWidget);
  });

  testWidgets('organisation non vérifiée et non ambassadrice : pas d\'abonnement ni de soutien', (tester) async {
    final calls = await _show(tester, const OrgMoneyScreen(partnerId: _org), partner: _partner(tier: 'temporary', status: 'pending'));
    expect(find.text("L'abonnement aux outils est réservé aux organisations ambassadrices."), findsOneWidget);
    expect(find.text("Le soutien s'ouvre une fois l'organisation vérifiée."), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'orgSupportBoard'), isEmpty);
  });

  testWidgets('argent d\'un événement : séquestre lu sur le serveur et demande de versement', (tester) async {
    final calls = await _show(
      tester,
      Scaffold(
        body: OrgProgramMoneyTab(program: const {'id': _prog}, partner: _partner(accounts: [
          {'id': 'acc-1', 'kind': 'momo', 'provider': 'MTN', 'last4': '1234', 'status': 'active', 'usable_from': '2026-01-01T00:00:00Z'},
        ])),
      ),
    );
    expect(find.byKey(const Key('om-e-distributable')), findsOneWidget);
    expect(find.byKey(const Key('om-payout-po-1')), findsOneWidget);
    await _tap(tester, 'om-e-send');
    expect(calls.where((c) => c.$1 == 'orgPayoutRequest').single.$2, {'program_id': _prog, 'kind': 'final', 'account_id': 'acc-1'});
  });

  testWidgets('argent d\'un événement : sans compte utilisable, pas de demande', (tester) async {
    await _show(
      tester,
      Scaffold(
        body: OrgProgramMoneyTab(program: const {'id': _prog}, partner: _partner(accounts: [
          {'id': 'acc-2', 'kind': 'momo', 'provider': 'MTN', 'last4': '9999', 'status': 'active', 'usable_from': '2099-01-01T00:00:00Z'},
        ])),
      ),
    );
    expect(find.byKey(const Key('om-e-noaccount')), findsOneWidget);
    expect(find.byKey(const Key('om-e-send')), findsNothing);
  });
}
