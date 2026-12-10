// Rubriques « À faire » de l'équipe, toutes natives (10/12/2026) : diagnostics, articles,
// comptes de l'équipe (invitations, mandats, demandes de tâches, lieux de travail).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_accounts.dart';
import 'package:corabeille/screens/staff_articles.dart';
import 'package:corabeille/screens/staff_diagnostics.dart';
import 'package:corabeille/screens/staff_space.dart' show todoRoute;
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _tech = '22222222-3333-4444-8555-666666666666';

final _diag = {
  'id': 'd1',
  'user_id': 'u9',
  'requester_name': 'Koffi Agbo',
  'requester_email': 'koffi@exemple.bj',
  'description': 'Les abeilles quittent la ruche 3.',
  'apiary_location': 'Allada',
  'hive_count': 4,
  'photos': <String>[],
  'status': 'received',
  'assigned_user_id': null,
  'created_date': '2026-12-09T08:00:00Z',
  'profile_kind': 'apiculteur',
};

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home, {
  bool admin = false,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'diagnosticsList':
          return _ok({'items': [_diag], 'total': 1, 'has_more': false, 'is_admin': admin, 'me': _tech});
        case 'diagnosticTechnicians':
          return _ok([
            {'id': _tech, 'name': 'Afi Tech'},
          ]);
        case 'blogPostsList':
          return _ok({
            'items': [
              {'id': 'b1', 'title': 'Récolter en saison sèche', 'category': 'harvest_techniques', 'is_published': false, 'tags': ['récolte']},
            ],
            'total': 1,
            'has_more': false,
          });
        case 'blogPostSave':
          return _ok({'id': 'b1', 'title': 'Récolter', 'is_published': true});
        case 'listInvitations':
          return _ok([
            {
              'id': 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
              'value': {'email': 'awa@exemple.bj', 'role': 'shop_manager', 'status': 'pending', 'expires_at': '2026-12-17T00:00:00Z'},
            },
          ]);
        case 'taskRequestsPending':
          return _ok([
            {'id': 't1', 'title': 'Inventaire', 'status': 'pending', 'requested_status': 'done', 'requested_by_name': 'Awa', 'request_note': 'Fini hier'},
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('chaque rubrique « À faire » ouvre un écran de l\'application (jamais le site)', () {
    const admin = 'admin';
    for (final k in [
      'orders_to_prepare',
      'refunds_submitted',
      'low_stock',
      'diagnostics_new',
      'formations_draft',
      'blog_drafts',
      'contacts_new',
      'task_requests',
      'invitations_pending',
      'place_requests',
      'mandates_ending',
    ]) {
      expect(todoRoute(k, admin), isNotNull, reason: k);
      expect(todoRoute(k, admin)!.startsWith('/equipe'), isTrue, reason: k);
    }
    expect(todoRoute('blog_drafts', 'marketing_manager'), '/equipe/articles');
    expect(todoRoute('invitations_pending', 'shop_manager'), isNull);
  });

  testWidgets('diagnostics : liste par portée', (tester) async {
    final calls = await _show(tester, const DiagnosticsScreen());
    expect(find.text('Koffi Agbo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dg-scope-unassigned')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'diagnosticsList').last.$2['scope'], 'unassigned');
  });

  testWidgets('diagnostic : le technicien prend une demande libre', (tester) async {
    final calls = await _show(tester, DiagnosticDetailScreen(id: 'd1', initial: _diag));
    expect(find.text('Les abeilles quittent la ruche 3.'), findsOneWidget);
    expect(find.byKey(const Key('dg-report')), findsNothing); // pas encore à lui
    await tester.tap(find.byKey(const Key('dg-take')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'diagnosticAssign').single.$2, {'id': 'd1', 'assignee': _tech});
  });

  testWidgets('articles : liste des brouillons, publication', (tester) async {
    final calls = await _show(tester, const ArticlesScreen());
    expect(find.text('Récolter en saison sèche'), findsOneWidget);
    expect(calls.first.$2, {'view': 'drafts', 'page': 0});
    await tester.tap(find.text('Récolter en saison sèche'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ar-published')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ar-save')));
    await tester.tap(find.byKey(const Key('ar-save')));
    await tester.pumpAndSettle();
    final saved = calls.where((c) => c.$1 == 'blogPostSave').single.$2;
    expect(saved['id'], 'b1');
    expect((saved['values'] as Map)['is_published'], isTrue);
    expect((saved['values'] as Map)['category'], 'harvest_techniques');
  });

  testWidgets('comptes : annuler une invitation après confirmation d\'identité', (tester) async {
    final calls = await _show(tester, const TeamAccountsScreen(), admin: true);
    expect(find.textContaining('awa@exemple.bj'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ta-revoke-aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler l\'invitation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'revokeInvitation').single.$2, {'id': 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee'});
  });

  testWidgets('comptes : accepter une demande de tâche', (tester) async {
    final calls = await _show(tester, const TeamAccountsScreen(tab: 'taches'), admin: true);
    expect(find.textContaining('Awa demande de passer'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ta-task-ok-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'taskRequestReview').single.$2, {'task_id': 't1', 'accept': true});
  });
}
