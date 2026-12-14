// Lot 1 du plan unifié : événements complets (équipe) et billets (participant).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/event_admin.dart';
import 'package:corabeille/screens/event_tickets.dart';
import 'package:corabeille/screens/staff_events.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, FilledButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _ev = 'ev-miel-2026';
const _type = '11111111-2222-4333-8444-555555555555';
const _tk = '22222222-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'evenementsStaffList' => _ok([
          {'id': _ev, 'titre': 'Journée du miel', 'date_debut': '2026-12-20T09:00:00Z', 'is_published': true},
        ]),
        'eventTicketingAdmin' => _ok({
          'event': {'ticketing_enabled': true},
          'types': [
            {'id': _type, 'label': 'Standard', 'price_xof': 2000, 'seats': 100, 'taken': 3, 'active': true, 'installments_allowed': false},
          ],
          'tickets': [
            {'id': _tk, 'code': 'CB-TK-0A1B2C3D4E', 'full_name': 'Afi', 'status': 'paid', 'paid_xof': 2000, 'total_xof': 2000, 'ticket_type_id': _type},
          ],
        }),
        'eventAccessGet' => _ok({'ready': true, 'audience': 'public', 'can_register': true, 'signed_in': true}),
        'eventTicketing' => _ok({'ready': true, 'enabled': true, 'types': [
          {'id': _type, 'label': 'Standard', 'price_xof': 2000, 'seats_left': 97, 'installments_allowed': false},
        ]}),
        'ticketReserve' => _ok({'id': _tk, 'status': 'pending', 'code': 'CB-TK-0A1B2C3D4E'}),
        'ticketView' => _ok({
          'id': _tk, 'code': 'CB-TK-0A1B2C3D4E', 'full_name': 'Afi', 'status': 'pending', 'plan': 'full',
          'total_xof': 2000, 'paid_xof': 0, 'due_today_xof': 2000, 'event': {'titre': 'Journée du miel'}, 'type': {'label': 'Standard'}, 'payments': [],
        }),
        'ticketBadge' => _ok({'entered': false}),
        'ticketPayNext' => _ok({'id': _tk, 'due_now_xof': 2000, 'payment_context': 'ctx-1'}),
        'pawapayInfo' => _ok({'enabled': true, 'mode': 'live'}),
        'pawapayStart' => _ok({'depositId': 'dep-1', 'provider': 'MTN_MOMO_BEN'}),
        'pawapayStatus' => _ok({'state': 'completed'}),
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

void main() {
  testWidgets('équipe : billetterie (places au moins celles prises), annulation avec motif', (tester) async {
    final calls = await _show(tester, const TicketingScreen(eventId: _ev, title: 'Journée du miel'));
    await tester.enterText(find.byKey(const Key('ea-t-seats-0')), '2');
    await tester.tap(find.byKey(const Key('ea-t-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'eventTicketingSave'), isEmpty);
    await tester.enterText(find.byKey(const Key('ea-t-seats-0')), '120');
    await tester.tap(find.byKey(const Key('ea-t-save')));
    await tester.pumpAndSettle();
    final sent = calls.where((c) => c.$1 == 'eventTicketingSave').single.$2;
    expect(sent['enabled'], true);
    expect(sent['types'], [
      {'id': _type, 'label': 'Standard', 'price_xof': 2000, 'seats': 120, 'seat_from': null, 'installments_allowed': false, 'active': true, 'position': 0},
    ]);
    await tester.tap(find.byKey(const Key('ea-tk-cancel-$_tk')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ea-tk-reason')), 'Doublon de réservation');
    await tester.pump();
    await tester.tap(find.byKey(const Key('ea-tk-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'ticketCancel').single.$2, {'id': _tk, 'reason': 'Doublon de réservation'});
  });

  testWidgets('équipe : échéancier enregistré seulement à 100 %', (tester) async {
    final calls = await _show(tester, const Scaffold(body: ScheduleSheet(kind: 'evenement', targetId: _ev)));
    await tester.enterText(find.byKey(const Key('ea-s-deposit')), '50');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ea-s-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ea-s-deposit')), '100');
    await tester.pump();
    await tester.tap(find.byKey(const Key('ea-s-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'paymentScheduleSave').single.$2,
        {'kind': 'evenement', 'target_id': _ev, 'deposit_pct': 100, 'steps': []});
  });

  testWidgets('équipe : liste et fiche d\'un événement avec ses actions', (tester) async {
    await _show(tester, const StaffEventsScreen());
    expect(find.byKey(const Key('ev-new')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ev-$_ev')));
    await tester.pumpAndSettle();
    for (final k in ['quick-ev-ticketing', 'quick-ev-audience', 'quick-ev-schedule', 'quick-ev-entry-qr', 'quick-ev-delete']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
  });

  testWidgets('participant : réserver, puis payer par Mobile Money et confirmer', (tester) async {
    final calls = await _show(tester, const Scaffold(body: EventTicketsSection(eventId: _ev)));
    await tester.tap(find.byKey(const Key('tk-reserve-$_type')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tk-name')), 'Afi Kodjo');
    await tester.enterText(find.byKey(const Key('tk-phone')), '+229 01 97 12 34 56');
    await tester.tap(find.byKey(const Key('tk-confirm')));
    await tester.pumpAndSettle();
    final r = calls.where((c) => c.$1 == 'ticketReserve').single.$2;
    expect(r['type_id'], _type);
    expect(r['full_name'], 'Afi Kodjo');
    expect(r['plan'], 'full');

    await _show(tester, const TicketScreen(ref: _tk));
    await tester.tap(find.byKey(const Key('tk-pay')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('mm-phone')), '0197123456');
    await tester.pump();
    await tester.tap(find.byKey(const Key('mm-pay')));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mm-close')), findsOneWidget);
  });
}
