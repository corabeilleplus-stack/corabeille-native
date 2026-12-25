// Lot N6 (25/12/2026) : attestations d'un événement d'organisation.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/org_attestations.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _prog = '11111111-2222-4333-8444-555555555555';

Map<String, dynamic> _program(DateTime end) => {
      'id': _prog,
      'sessions': [
        {'id': 's1', 'starts_at': end.subtract(const Duration(hours: 3)).toIso8601String(), 'ends_at': end.toIso8601String()},
      ],
    };

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Map<String, dynamic> program) async {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgAttestations' => _ok({
            'participants': [
              {'id': 'b1', 'name': 'Awa', 'pay_status': 'paid', 'attestation': null},
              {'id': 'b2', 'name': '', 'pay_status': 'due', 'attestation': null},
              {'id': 'b3', 'name': 'Koffi', 'pay_status': null, 'attestation': {'id': 'att-3', 'code': 'ATT-7Q2K', 'issued_at': '2027-02-11T10:00:00Z'}},
            ],
          }),
        'orgAttestationIssue' => _ok({'issued': 1}),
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
      home: Scaffold(body: OrgAttestationsTab(program: program)),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('événement terminé seulement quand toutes les séances non annulées sont finies', () {
    final now = DateTime.utc(2027, 2, 11, 12);
    expect(orgProgramEnded({'sessions': []}, now: now), isFalse);
    expect(orgProgramEnded({'sessions': [{'ends_at': '2027-02-11T11:00:00Z'}]}, now: now), isTrue);
    expect(orgProgramEnded({'sessions': [{'ends_at': '2027-02-11T11:00:00Z'}, {'ends_at': '2027-02-12T11:00:00Z'}]}, now: now), isFalse);
    expect(orgProgramEnded({'sessions': [{'ends_at': '2027-02-11T11:00:00Z'}, {'ends_at': '2027-02-12T11:00:00Z', 'cancelled_at': '2027-02-01T00:00:00Z'}]}, now: now), isTrue);
  });

  testWidgets('avant la fin : rien à délivrer, aucun appel', (tester) async {
    final calls = await _show(tester, _program(DateTime.now().add(const Duration(days: 2))));
    expect(find.byKey(const Key('oat-after')), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('après la fin : délivrer une, à tous, et retirer avec motif', (tester) async {
    final calls = await _show(tester, _program(DateTime.now().subtract(const Duration(hours: 2))));
    expect(find.byKey(const Key('oat-unpaid-b2')), findsOneWidget);
    expect(find.text('Participant'), findsOneWidget);
    expect(find.text('ATT-7Q2K'), findsOneWidget);
    await tester.tap(find.byKey(const Key('oat-issue-b1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgAttestationIssue').first.$2, {'beneficiary_id': 'b1'});
    await tester.tap(find.byKey(const Key('oat-all')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgAttestationIssue').last.$2, {'program_id': _prog});
    expect(find.text('1 attestation délivrée.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('oat-revoke-b3')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('oat-reason-b3')), 'ok');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('oat-revoke-yes-b3'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('oat-reason-b3')), 'Absent à la séance');
    await tester.pump();
    await tester.tap(find.byKey(const Key('oat-revoke-yes-b3')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgAttestationRevoke').single.$2, {'id': 'att-3', 'reason': 'Absent à la séance'});
  });
}
