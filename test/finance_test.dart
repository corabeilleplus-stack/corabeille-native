// Finances : soldes, journal, contre-signature (jamais sa propre proposition).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_finance.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

void main() {
  testWidgets('soldes, journal, valider la proposition d\'un autre, refuser avec motif', (tester) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <(String, Map<String, dynamic>)>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
        calls.add((name, body));
        switch (name) {
          case 'financeBoard':
            return _ok({
              'me': 'u-moi',
              'settings': {'engine_mode': 'mirror', 'kill_switch': false},
              'events': {'posted': 12, 'rejected': 0},
              'accounts': [
                {'code': 'CAISSE_MOMO', 'ledger': 'Trésorerie', 'syscohada': '521', 'name_fr': 'Mobile Money', 'balance': 150000},
              ],
              'proposals': [
                {'id': 'p-autre', 'kind': 'account_code', 'payload': {'code': 'VENTE_MIEL', 'syscohada': '701'}, 'status': 'pending', 'proposed_by': 'u-autre', 'proposed_at': '2026-12-09T08:00:00Z'},
                {'id': 'p-moi', 'kind': 'settings', 'payload': {'cap_day_xof': 500000}, 'status': 'pending', 'proposed_by': 'u-moi', 'proposed_at': '2026-12-09T09:00:00Z'},
              ],
            });
          case 'financeJournal':
            return _ok([
              {'id': '7c9e6679-7425-40de-944b-e07fc1f90ae7', 'code': 'E-0001', 'memo': 'Vente CMD-0042', 'mode': 'mirror', 'posted_at': '2026-12-08T10:00:00Z', 'lines': [
                {'account': 'CAISSE_MOMO', 'syscohada': '521', 'name_fr': 'Mobile Money', 'debit': 12000, 'credit': 0},
              ]},
            ]);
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
        home: const FinanceScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mode miroir'), findsOneWidget);
    expect(find.text('Mobile Money'), findsOneWidget);

    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('E-0001'), findsOneWidget);

    // Contre-passation proposée avec motif, après confirmation d'identité.
    await tester.tap(find.textContaining('E-0001'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fin-reverse-E-0001')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fin-rev-reason')), 'Écriture en double');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fin-rev-reason-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'financePropose').single.$2, {
      'kind': 'reverse',
      'payload': {'entry_id': '7c9e6679-7425-40de-944b-e07fc1f90ae7'},
      'note': 'Écriture en double',
    });

    await tester.tap(find.text('À valider'));
    await tester.pumpAndSettle();
    expect(find.text('Votre proposition : une autre personne doit la valider.'), findsOneWidget);
    expect(find.byKey(const Key('fin-approve-p-moi')), findsNothing);
    await tester.tap(find.byKey(const Key('fin-approve-p-autre')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'financeDecide').last.$2, {'proposal_id': 'p-autre', 'approve': true});

    await tester.tap(find.byKey(const Key('fin-reject-p-autre')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fin-reason')), 'Compte en double');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fin-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'financeDecide').last.$2,
        {'proposal_id': 'p-autre', 'approve': false, 'note': 'Compte en double'});
  });
}
