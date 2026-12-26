// Lot N7a (26/12/2026) : organisations côté équipe (vérification, ambassadrices, invitations, événements).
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

Map<String, dynamic> _board(Map<String, bool> can, {Object? inviteDays = 14}) => {
      'can': can,
      'settings': {'invite_days': inviteDays},
      'partners': [
        {'id': 'p1', 'name': 'Ruche Verte SARL', 'org_status': 'pending', 'type': 'entreprise', 'legal_ids': {'ifu': '3202600000000'}, 'documents': ['partner-docs/u1/a.pdf'], 'created_at': '2026-12-20T10:00:00Z'},
        {'id': 'p2', 'name': 'Mairie de Bohicon', 'org_status': 'approved', 'org_tier': 'temporary', 'wish_ambassador': true, 'documents': [], 'created_at': '2026-12-01T10:00:00Z'},
      ],
      'invitations': [
        {'id': 'i1', 'org_name': 'Coopérative Miel', 'email': 'coop@exemple.bj', 'expires_at': '2027-01-10T00:00:00Z', 'state': 'open'},
      ],
      'programs': [
        {'id': 'g1', 'partner_id': 'p2', 'title': 'Journée du miel', 'status': 'submitted', 'source': 'own', 'target_kind': 'event', 'price_mode': 'corabeille_set', 'seats': 40, 'theme_status': 'pending', 'theme_other': 'Pollinisation', 'media_status': 'ok', 'tool_before_xof': 15000},
        {'id': 'g2', 'partner_id': 'p2', 'title': 'Atelier ancien', 'status': 'published', 'source': 'own', 'target_kind': 'event', 'price_mode': 'free', 'seats': 10, 'media_status': 'ok'},
      ],
    };

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Map<String, dynamic> board) async {
  tester.view.physicalSize = const Size(1280, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgStaffBoard' => _ok(board),
        'orgInviteCreate' => _ok({'id': 'i2', 'email_sent': false, 'whatsapp_sent': false, 'link': 'https://corabeille.com/organisation/invitation/${'A' * 43}'}),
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
  return calls;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  test('onglets selon les droits du serveur', () {
    expect(orgStaffTabs({'partners': true}), ['orgs']);
    expect(orgStaffTabs({'review': true}), ['programs']);
    expect(orgStaffTabs({'money': true, 'validate': true}), ['orgs', 'programs', 'budgets', 'money']);
    expect(orgStaffTabs({}), isEmpty);
  });

  testWidgets('vérifier une organisation : refuser exige un motif', (tester) async {
    final calls = await _show(tester, _board({'partners': true}));
    expect(find.byKey(const Key('so-tab-programs')), findsNothing);
    expect(find.byKey(const Key('so-org-p1')), findsOneWidget);
    expect(find.byKey(const Key('so-org-p2')), findsNothing);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('so-reject-p1'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('so-note-p1')), 'IFU illisible');
    await tester.pump();
    await _tap(tester, 'so-reject-p1');
    expect(calls.where((c) => c.$1 == 'orgPartnerReview').single.$2, {'partner_id': 'p1', 'approve': false, 'note': 'IFU illisible'});
  });

  testWidgets('ambassadrice et invitation (lien montré une fois)', (tester) async {
    final calls = await _show(tester, _board({'partners': true, 'ambassador': true, 'invite': true}));
    await _tap(tester, 'so-filter-approved');
    await _tap(tester, 'so-amb-p2');
    expect(calls.where((c) => c.$1 == 'orgAmbassadorSet').single.$2, {'partner_id': 'p2', 'on': true});

    await tester.enterText(find.byKey(const Key('so-inv-name')), 'Coopérative Abeille');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('so-inv-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('so-inv-phone')), '+229 0197000000');
    await tester.pump();
    await _tap(tester, 'so-inv-send');
    expect(calls.where((c) => c.$1 == 'orgInviteCreate').single.$2, {'org_name': 'Coopérative Abeille', 'phone': '+229 0197000000'});
    expect(find.byKey(const Key('so-inv-last')), findsOneWidget);
    expect(find.textContaining('transmettez ce lien'), findsOneWidget);
    await _tap(tester, 'so-inv-revoke-i1');
    expect(calls.where((c) => c.$1 == 'orgInviteRevoke').single.$2, {'id': 'i1'});
  });

  testWidgets('invitations bloquées tant que la durée n\'est pas réglée', (tester) async {
    await _show(tester, _board({'invite': true}, inviteDays: null));
    expect(find.byKey(const Key('so-inv-nodays')), findsOneWidget);
  });

  testWidgets('événements à examiner : thème, validation avec prix fixé par l\'équipe', (tester) async {
    final calls = await _show(tester, _board({'review': true, 'validate': true}));
    expect(find.byKey(const Key('so-tab-orgs')), findsNothing);
    expect(find.byKey(const Key('so-prog-g1')), findsOneWidget);
    expect(find.byKey(const Key('so-prog-g2')), findsNothing);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('so-theme-no-g1'))).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.byKey(const Key('so-validate-g1'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('so-price-g1')), '7500');
    await tester.pump();
    await _tap(tester, 'so-validate-g1');
    expect(calls.where((c) => c.$1 == 'orgProgramValidate').single.$2, {'id': 'g1', 'price_xof': 7500});
    await _tap(tester, 'so-p-all');
    expect(find.byKey(const Key('so-prog-g2')), findsOneWidget);
  });
}
