// Urgences abeilles, lot 2 : fiche (assistante, forces, secours, payeur, organisme, équipe), signalement, réglages, organismes.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_bee_alerts.dart';
import 'package:corabeille/screens/staff_bee_more.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, IconButton, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';
Map<String, dynamic>? _detail;

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.method == 'PUT') return http.Response('{}', 200, headers: _json);
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'beeAlertBoard':
          return _ok({
            'items': [
              {'id': _id, 'code': 'UA-0042', 'city': 'Parakou', 'district': 'Zongo', 'status': 'a_assigner', 'danger': true, 'place_kind': 'unknown'},
            ],
          });
        case 'beeAlertProofUpload':
          return _ok({'path': 'proofs/$_id/0123456789abcdef0123456789abcdef.mp4', 'token': 'jeton', 'bucket': 'bee-alerts'});
        case 'beeAlertSettings':
          return _ok({
            'settings': {'enabled': true, 'team_phone': '+22901000000', 'forces_auto': false, 'payout_grid': null, 'proof_days': 7},
            'services': [
              {'id': 's1', 'name': 'Caserne de Parakou', 'kind': 'pompiers', 'city': 'Parakou', 'active': true},
            ],
          });
        case 'beeAlertBodies':
          return _ok({
            'ready': true,
            'bodies': [
              {'id': 'b1', 'name': 'Mairie de Parakou', 'kind': 'commune', 'city': 'Parakou', 'active': true},
            ],
            'statements': [
              {'id': 'st1', 'body_id': 'b1', 'month': '2026-11', 'sent_at': '2026-12-01T08:00:00Z', 'paid_at': null},
            ],
            'partners': [{'id': 'p1', 'name': 'Commune de Parakou (fiche)'}],
          });
        case 'beeAlertDetail':
          if (_detail != null) return _ok(_detail!);
          return _ok({
            'staff': true,
            'alert': {'id': _id, 'code': 'UA-0042', 'status': 'assigne', 'city': 'Parakou', 'responder_id': 'r1', 'place_kind': 'public', 'media': []},
            'responders': [
              {'user_id': 'r1', 'name': 'Koffi', 'km': 2.5, 'phone': '+22901000001'},
              {'user_id': 'r2', 'name': 'Awa', 'km': 4.1, 'phone': null},
            ],
            'events': [
              {'kind': 'created', 'at': '2026-12-10T10:00:00Z', 'note': null},
            ],
            'payout': null,
            'services': [
              {'id': 's1', 'name': 'Caserne de Parakou', 'kind': 'pompiers', 'km': 1.2, 'phone': '+22901000009', 'whatsapp': null, 'email': null},
            ],
            'body': {
              'body': {'id': 'b1', 'name': 'Mairie de Parakou', 'price_xof': 15000},
              'chosen': false,
              'options': [
                {'id': 'b1', 'name': 'Mairie de Parakou', 'city': 'Parakou'},
              ],
            },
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
  testWidgets('fiche : secours appelé, payeur et organisme enregistrés', (tester) async {
    final calls = await _show(tester, const BeeAlertStaffDetail(id: _id));
    expect(find.text('Mairie de Parakou · 15 000 F CFA'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('bm-svc-call-s1')));
    await tester.tap(find.byKey(const Key('bm-svc-call-s1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertServiceAlert').single.$2, {'id': _id, 'service_id': 's1', 'message': false, 'call': true});
    // Pas de WhatsApp ni d'e-mail : pas de message possible.
    expect(tester.widget<IconButton>(find.byKey(const Key('bm-svc-msg-s1'))).onPressed, isNull);

    await tester.ensureVisible(find.byKey(const Key('bm-payer-edit')));
    await tester.tap(find.byKey(const Key('bm-payer-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bm-payer-name')), 'Mairie de Parakou');
    await tester.enterText(find.byKey(const Key('bm-payer-phone')), '+22901020304');
    await tester.tap(find.byKey(const Key('bm-payer-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertPayerSet').single.$2, {'id': _id, 'name': 'Mairie de Parakou', 'phone': '+22901020304'});

    await tester.ensureVisible(find.byKey(const Key('bm-body-save')));
    await tester.tap(find.byKey(const Key('bm-body-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertBodySet').single.$2, {'id': _id, 'body_id': null, 'place_type': null});
  });

  testWidgets('fiche : équipe à 100 % seulement', (tester) async {
    final calls = await _show(tester, const BeeAlertStaffDetail(id: _id));
    await tester.ensureVisible(find.byKey(const Key('bm-crew-add-r2')));
    await tester.tap(find.byKey(const Key('bm-crew-add-r2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bm-crew-pct-0')), '70');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('bm-crew-save')));
    expect(tester.widget<FilledButton>(find.byKey(const Key('bm-crew-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('bm-crew-pct-1')), '30');
    await tester.pump();
    await tester.tap(find.byKey(const Key('bm-crew-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertCrewSet').single.$2, {
      'id': _id,
      'crew': [
        {'user_id': 'r1', 'share_pct': 70.0},
        {'user_id': 'r2', 'share_pct': 30.0},
      ],
    });
  });

  testWidgets('signalement saisi par l\'équipe', (tester) async {
    final calls = await _show(tester, const BeeAlertsStaffScreen());
    await tester.tap(find.byKey(const Key('bs-report')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bm-r-save')));
    await tester.pump();
    expect(find.text('Indiquez au moins une adresse ou une ville.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bm-r-city')), 'Parakou');
    await tester.enterText(find.byKey(const Key('bm-r-phone')), '+22901000007');
    await tester.tap(find.byKey(const Key('bm-r-save')));
    await tester.pumpAndSettle();
    final r = calls.where((c) => c.$1 == 'beeAlertStaffReport').single.$2;
    expect(r['source'], 'phone');
    expect(r['kind'], 'essaim');
    expect(r['city'], 'Parakou');
    expect(r['phone'], '+22901000007');
  });

  testWidgets('réglages : forces et barème', (tester) async {
    final calls = await _show(tester, const BeeSettingsScreen());
    await tester.enterText(find.byKey(const Key('bm-s-forces_delay_min')), '5');
    await tester.ensureVisible(find.byKey(const Key('bm-s-forces-save')));
    await tester.tap(find.byKey(const Key('bm-s-forces-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertForcesSettingsSave').single.$2, {'forces_auto': false, 'verify_phone': false, 'forces_delay_min': 5});
    await tester.enterText(find.byKey(const Key('bm-grid-free')), '10');
    await tester.enterText(find.byKey(const Key('bm-grid-base-essaim')), '8000');
    await tester.ensureVisible(find.byKey(const Key('bm-grid-save')));
    await tester.tap(find.byKey(const Key('bm-grid-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertPayoutGridSave').single.$2, {
      'payout_grid': {
        'free_km': 10.0,
        'kinds': {
          'essaim': {'base': 8000, 'per_km': 0},
        },
      },
      'proof_days': 7,
    });
    expect(find.text('Caserne de Parakou'), findsOneWidget);
  });

  testWidgets('organismes : relevé marqué payé avec référence', (tester) async {
    final calls = await _show(tester, const BeeBodiesScreen());
    expect(find.text('Mairie de Parakou · 2026-11'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bm-stmt-paid-st1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bm-stmt-field')), 'VIR-2026-118');
    await tester.pump();
    await tester.tap(find.byKey(const Key('bm-stmt-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertStatementPaid').single.$2, {'statement_id': 'st1', 'reference': 'VIR-2026-118'});
  });

  testWidgets('organismes : relié à sa fiche organisation', (tester) async {
    final calls = await _show(tester, const BeeBodiesScreen());
    await tester.tap(find.byKey(const Key('bm-bd-link-b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bm-bd-pick-p1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgBodyLink').single.$2, {'body_id': 'b1', 'partner_id': 'p1'});
  });
}
