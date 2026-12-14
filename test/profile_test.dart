// Accueil selon le profil : chaque personne connectée arrive dans son espace, comme sur le site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/profile.dart';
import 'package:corabeille/core/guide_store.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/screens/guide_screen.dart';
import 'package:corabeille/screens/staff_space.dart';
import 'package:corabeille/screens/producer_space.dart';
import 'package:corabeille/screens/field_space.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:material_ui/material_ui.dart' show BackButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _raw(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _json);
http.Response _ok(Object data) => _raw({'ok': true, 'status': 200, 'data': data});

Api server(
  String role, {
  List<String>? calls,
  bool blocked = false,
}) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    calls?.add(req.url.path);
    if (req.url.path.startsWith('/api/app/v1/fn/') && blocked) {
      return http.Response(
        jsonEncode({
          'ok': false,
          'error': 'Vérification de sécurité requise avant de continuer.',
        }),
        423,
        headers: _json,
      );
    }
    switch (req.url.path) {
      case '/api/app/v1/moi':
        return _raw({
          'id': 'u1',
          'full_name': 'Gédéon Agbo',
          'account': {'complete': true, 'missing': []},
          'role': role,
          'spaces': ['membre', 'equipe'],
        });
      case '/api/app/v1/fn/dashboardTodo':
        return _ok([
          {'key': 'orders_to_prepare', 'path': '/admin/preparation', 'count': 3},
          {'key': 'low_stock', 'path': '/admin/boutique', 'count': 0},
        ]);
      case '/api/app/v1/fn/myTasks':
        return _ok([
          {
            'id': 't1',
            'title': 'Inventaire du dépôt',
            'priority': 'high',
            'status': 'open',
            'due_date': '2026-12-10',
          },
        ]);
      case '/api/app/v1/fn/dashboardPulse':
        return _ok({
          'sales': {
            'revenue': {'value': 125000, 'previous': 90000, 'series': []},
            'paid_orders': {'value': 7, 'previous': 5, 'series': []},
          },
          'orders': {
            'to_handle': {'value': 4},
          },
        });
      case '/api/app/v1/fn/producerHome':
        return _ok({
          'settings': {'enabled': true},
          'profile': {'status': 'verified'},
          'products': [
            {'product_id': 'a', 'status': 'approved'},
            {'product_id': 'b', 'status': 'proposed'},
          ],
          'pickups': [
            {'id': 'c1', 'status': 'to_prepare'},
          ],
          'statements': [
            {'id': 's1', 'status': 'issued'},
            {'id': 's2', 'status': 'paid'},
          ],
        });
      case '/api/app/v1/fn/fieldHome':
        return _ok({
          'is_agent': true,
          'missions': [
            {'id': 'm1', 'title': 'Visite rucher Allada', 'status': 'planned'},
            {'id': 'm2', 'title': 'Ancienne', 'status': 'done'},
          ],
          'alerts': [
            {'id': 'a1', 'resolved_at': null},
          ],
        });
    }
    return _raw({'items': [], 'page': 0, 'next_page': null});
  }),
);

Future<void> openSignedIn(WidgetTester tester, Api api) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuth(signedIn: true);
  api.useToken(auth.token);
  await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  test('même règle que le site (homeFor)', () {
    for (final r in kStaffRoles) {
      expect(homeRouteForRole(r), '/equipe');
    }
    expect(homeRouteForRole('courier'), '/livreur');
    expect(homeRouteForRole('producer'), '/producteur');
    expect(homeRouteForRole('field_technician'), '/terrain');
    expect(homeRouteForRole('member'), '/fil');
    expect(homeRouteForRole('partner'), '/fil');
    expect(homeRouteForRole('inconnu'), '/fil');
  });

  testWidgets('responsable boutique : arrive dans l\'espace de l\'équipe', (
    tester,
  ) async {
    await openSignedIn(tester, server('shop_manager'));
    expect(find.byType(StaffSpace), findsOneWidget);
    expect(find.text('Bonjour Gédéon 👋'), findsOneWidget);
    expect(find.text('Gestionnaire boutique'), findsOneWidget);
    // « À traiter aujourd'hui » : seulement les rubriques non nulles, avec leur nombre.
    expect(find.text('Commandes à préparer'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('todo-orders_to_prepare')), matching: find.text('3')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('todo-low_stock')), findsNothing);
    // Espaces de travail en tuiles regroupées, pastille sur la préparation.
    expect(find.text('Commerce'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('work-preparation')), matching: find.text('3')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('quick-scan')), findsOneWidget);
    expect(find.text('Inventaire du dépôt'), findsOneWidget);
    expect(find.byKey(const Key('pulse-sales-revenue')), findsOneWidget);
    expect(find.textContaining('125'), findsOneWidget);
    expect(find.byKey(const Key('pulse-orders-to_handle')), findsOneWidget);
    // Chiffres absents pour ce rôle : pas de case vide.
    expect(find.byKey(const Key('pulse-social-published')), findsNothing);
  });

  testWidgets('équipe bloquée par la sécurité : explication, pas d\'erreur', (
    tester,
  ) async {
    await openSignedIn(tester, server('marketing_manager', blocked: true));
    expect(find.byType(StaffSpace), findsOneWidget);
    expect(find.byKey(const Key('staff-security')), findsOneWidget);
    expect(find.text('Vérification de sécurité requise'), findsOneWidget);
  });

  testWidgets('producteur : son espace avec ses vrais chiffres', (tester) async {
    await openSignedIn(tester, server('producer'));
    expect(find.byType(ProducerSpace), findsOneWidget);
    expect(find.text('Producteur partenaire'), findsOneWidget);
    expect(find.text('Produits en vente'), findsOneWidget);
    expect(find.text('Colis à préparer'), findsOneWidget);
    expect(find.byKey(const Key('open-full-space')), findsNothing);
  });

  testWidgets('technicien terrain : missions à faire seulement', (tester) async {
    await openSignedIn(tester, server('field_technician'));
    expect(find.byType(FieldSpace), findsOneWidget);
    expect(find.text('Visite rucher Allada'), findsOneWidget);
    expect(find.byKey(const Key('mission-m1')), findsOneWidget);
    // Mission terminée : seulement dans « Missions récentes », sans bouton.
    expect(find.byKey(const Key('mission-m2')), findsNothing);
    expect(find.byKey(const Key('open-full-space')), findsNothing);
  });

  testWidgets('membre : reste sur le Fil', (tester) async {
    final calls = <String>[];
    await openSignedIn(tester, server('member', calls: calls));
    expect(find.byType(StaffSpace), findsNothing);
    expect(find.byType(ProducerSpace), findsNothing);
    expect(calls.where((c) => c.contains('dashboard')), isEmpty);
  });

  testWidgets('compte de travail : pas de « Mes commandes » d\'achat', (tester) async {
    await openSignedIn(tester, server('shop_manager'));
    // Retour au Fil depuis l'espace de l'équipe.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Mes commandes'), findsNothing);
  });

  testWidgets('guide du profil : une fois après la connexion, adapté au profil', (tester) async {
    final before = guideStore;
    final mem = MemoryGuideStore();
    guideStore = mem;
    addTearDown(() => guideStore = before);
    await openSignedIn(tester, server('producer'));
    expect(find.byType(GuideScreen), findsOneWidget);
    expect(find.text('Guide : Producteur partenaire'), findsOneWidget);
    expect(mem.done, isNotEmpty);
  });
}
