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
import 'package:corabeille/screens/staff_formation_edit.dart';
import 'package:corabeille/screens/staff_space.dart' show todoRoute;
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, TextField;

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
        case 'adminUsers':
          return _ok({
            'registered': 42,
            'online_now': 3,
            'active_7d': 20,
            'suspended': 0,
            'users': [
              {'id': _tech, 'full_name': 'Afi Tech', 'email': 'afi@exemple.bj', 'roles': ['field_technician'], 'status': 'active'},
              {'id': '33333333-3333-4333-8333-333333333333', 'full_name': 'Membre simple', 'email': 'm@exemple.bj', 'roles': ['member'], 'status': 'active'},
            ],
          });
        case 'staffSecBoard':
          return _ok({
            'ready': true,
            'settings': {'grace_days': 7, 'place_valid_hours': 12},
            'rules': [
              {'role': 'shop_manager', 'require_secure': true, 'require_place': false},
            ],
            'places': [],
            'requests': [],
            'not_enrolled': [],
          });
        case 'formationStaffGet':
          return _ok({
            'id': 'f1',
            'title': 'Initiation',
            'price': 25000,
            'is_free': false,
            'modes': ['classroom'],
            'visibility': 'public',
            'payment_options': {'full': true, 'deposit_xof': 10000, 'on_site': true, 'organization': false},
            'questions': [
              {'id': 'q1', 'label': 'Avez-vous des ruches ?', 'required': true},
            ],
            'description': null,
          });
        case 'securityWatchBoard':
          return _ok({
            'ready': true,
            'settings': {'watch_enabled': true, 'burst_per_minute': null, 'block_minutes': null},
            'open': [
              {
                'id': '44444444-4444-4444-8444-444444444444',
                'severity': 'critique',
                'title': 'Espaces de fichiers publics',
                'detail': {'espaces': 'photos'},
                'opened_at': '2026-12-29T10:00:00Z',
                'last_seen_at': '2026-12-29T10:15:00Z',
                'seen_count': 2,
              },
            ],
            'recent': [],
            'blocked': [
              {'device': 'abcdefabcdef', 'reason': '25 essais refusés en une minute', 'blocked_at': '2026-12-29T10:00:00Z', 'until': '2026-12-29T11:00:00Z'},
            ],
          });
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
    final calls = await _show(tester, const TeamAccountsScreen(tab: 'invitations'), admin: true);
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

  testWidgets('membres : suspendre un compte de l\'équipe, avec motif et identité', (tester) async {
    final calls = await _show(tester, const TeamAccountsScreen(tab: 'membres'), admin: true);
    expect(find.text('Afi Tech'), findsOneWidget);
    expect(find.text('Membre simple'), findsNothing); // équipe seulement par défaut
    await tester.tap(find.text('Afi Tech'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ta-u-status')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ta-reason')), 'Absence prolongée');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ta-reason-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'adminSetUserStatus').single.$2, {
      'user_id': _tech,
      'status': 'suspended',
      'reason': 'Absence prolongée',
    });
  });

  testWidgets('sécurité : exigence de lieu pour un rôle, enregistrée avec identité', (tester) async {
    final calls = await _show(tester, const TeamAccountsScreen(tab: 'lieux'), admin: true);
    await tester.ensureVisible(find.byKey(const Key('ta-rule-place-shop_manager')));
    await tester.tap(find.byKey(const Key('ta-rule-place-shop_manager')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ta-rules-save')));
    await tester.tap(find.byKey(const Key('ta-rules-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'staffSecSaveRules').single.$2;
    final rules = (body['rules'] as List).cast<Map>();
    expect(rules.firstWhere((r) => r['role'] == 'shop_manager'), {
      'role': 'shop_manager',
      'require_secure': true,
      'require_place': true,
    });
    expect(body['grace_days'], 7);
    expect(rules.length, 7);
  });

  testWidgets('formation : la fiche modifiée garde les options non affichées', (tester) async {
    final calls = await _show(tester, const FormationEditor(id: 'f1'));
    expect(find.text('Initiation'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('fe-price')), '30000');
    await tester.tap(find.byKey(const Key('fe-mode-field')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('fe-save')));
    await tester.tap(find.byKey(const Key('fe-save')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'formationSave').single.$2;
    final v = body['values'] as Map;
    expect(body['id'], 'f1');
    expect(v['price'], 30000);
    expect(v['modes'], ['classroom', 'field']);
    expect((v['payment_options'] as Map)['deposit_xof'], 10000); // non affiché, gardé
    expect((v['questions'] as List).length, 1);
    expect(v.containsKey('description'), isTrue);
  });

  testWidgets('surveillance : incidents, seuils vides sans valeur proposée, levée d\'un blocage', (tester) async {
    final calls = await _show(tester, const TeamAccountsScreen(tab: 'surveillance'), admin: true);
    expect(find.text('Espaces de fichiers publics'), findsOneWidget);
    expect(find.text('espaces : photos'), findsOneWidget);
    final burst = tester.widget<TextField>(find.byKey(const Key('sw-burst')));
    expect(burst.controller!.text, '');
    expect(find.text('Riposte éteinte : les deux champs doivent être remplis.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sw-review-44444444-4444-4444-8444-444444444444')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'securityIncidentReview').single.$2, {'id': '44444444-4444-4444-8444-444444444444'});
    await tester.tap(find.byKey(const Key('sw-lift-abcdefabcdef')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'securityUnblock').single.$2, {'device': 'abcdefabcdef'});
    await tester.enterText(find.byKey(const Key('sw-burst')), '30');
    await tester.ensureVisible(find.byKey(const Key('sw-save')));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sw-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'securityThresholdsSave').single.$2, {'burst_per_minute': 30, 'block_minutes': null});
  });
}
