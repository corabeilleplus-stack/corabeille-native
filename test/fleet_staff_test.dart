// Livraisons et livreurs côté équipe : confier une course, suspendre un livreur, alerte traitée, versement.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_fleet.dart';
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
        case 'fleetBoard':
          return _ok({
            'deliveries': [
              {'id': _id, 'order_number': 'CMD-2026-0042', 'customer_name': 'Awa', 'status': 'awaiting_courier', 'distance_km': 4.2, 'fee_xof': 1500},
            ],
            'couriers': [
              {'user_id': 'c1', 'full_name': 'Koffi', 'status': 'active', 'vehicle': 'moto'},
            ],
          });
        case 'courierAlertsBoard':
          return _ok({'ready': true, 'alerts': [{'id': '22222222-3333-4444-8555-666666666666', 'kind': 'panne', 'courier_name': 'Koffi', 'created_at': '2026-12-10T10:00:00Z'}]});
        case 'staffCourierThreads':
          return _ok({'ready': true, 'threads': [
            {'courier_id': 'c9', 'name': 'Koffi', 'last_message_at': '2026-12-10T09:00:00Z', 'unread': 'courier', 'preview': 'Pneu crevé'},
          ]});
        case 'staffCourierRead':
          return _ok({'ready': true, 'open': true, 'messages': [
            {'id': 'm1', 'mine': false, 'author': 'Koffi', 'body': 'Pneu crevé', 'files': [], 'created_at': '2026-12-10T09:00:00Z'},
          ]});
        case 'staffCourierDocs':
          return _ok({
            'ready': true,
            'pending': [
              {'id': 'doc-1', 'kind': 'permis', 'courier_name': 'Koffi', 'doc_number': 'P-77', 'expires_on': '2030-01-01', 'url': null},
              {'id': 'doc-2', 'kind': 'assurance', 'courier_name': 'Awa', 'url': null},
            ],
          });
        case 'courierPayouts':
          return _ok([{'courier_id': 'c1', 'name': 'Koffi', 'balance_xof': 12000, 'paid_xof': 0}]);
        case 'courierProfileReviews':
          return _ok({'ready': true, 'items': []});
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
  testWidgets('confier une course, alerte traitée, préparer un versement', (tester) async {
    final calls = await _show(tester, const FleetStaffScreen());
    await tester.tap(find.byKey(const Key('fl-assign-$_id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-pick-c1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fleetDeliveryAction').single.$2,
        {'delivery_id': _id, 'action': 'assign', 'courier_id': 'c1'});
    await tester.tap(find.byKey(const Key('fl-tab-alertes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-handle-22222222-3333-4444-8555-666666666666')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierAlertHandle').single.$2, {'alert_id': '22222222-3333-4444-8555-666666666666'});
    await tester.ensureVisible(find.byKey(const Key('fl-tab-versements')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-tab-versements')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-prepare-c1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierPayoutCreate').single.$2, {'courier_id': 'c1'});
  });

  testWidgets('pièces des livreurs : une validée, une refusée avec motif', (tester) async {
    final calls = await _show(tester, const FleetStaffScreen());
    await tester.tap(find.byKey(const Key('fl-tab-pieces')));
    await tester.pumpAndSettle();
    expect(find.text('Koffi · Permis de conduire'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fl-doc-ok-doc-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-doc-no-doc-2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fl-reason')), 'Attestation illisible');
    await tester.pump();
    await tester.tap(find.byKey(const Key('fl-reason-ok')));
    await tester.pumpAndSettle();
    final r = calls.where((c) => c.$1 == 'staffCourierDocReview').map((c) => c.$2).toList();
    expect(r, [
      {'id': 'doc-1', 'status': 'validated'},
      {'id': 'doc-2', 'status': 'rejected', 'note': 'Attestation illisible'},
    ]);
  });

  testWidgets('messages des livreurs : discussion ouverte et réponse', (tester) async {
    final calls = await _show(tester, const FleetStaffScreen());
    expect(find.text('Messages (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fl-tab-messages')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fl-thread-c9')));
    await tester.pumpAndSettle();
    expect(find.text('Pneu crevé'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ch-input')), 'Un autre livreur prend la course.');
    await tester.tap(find.byKey(const Key('ch-send')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(calls.where((c) => c.$1 == 'staffCourierPost').single.$2,
        {'courier_id': 'c9', 'body': 'Un autre livreur prend la course.', 'files': []});
  });
}
