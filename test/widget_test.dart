// Tests de l'application native : serveur et connexion simulés (aucun appel réel).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/api.dart';
import 'package:corabeille/core/auth.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/screens/courier_space.dart';
import 'package:flutter/widgets.dart' show Key, Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show BackButton, NavigationRail, TextField;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _json);

const _product = {
  'id': 'p1',
  'name': 'Miel de Djougou',
  'description': 'Miel brut',
  'price_xof': 5000,
  'image': null,
  'in_stock': true,
};

/// Serveur simulé ; `seen` garde les en-têtes d'autorisation reçus.
Api fakeApi({bool up = true, List<String?>? seen}) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    seen?.add(req.headers['authorization']);
    if (!up) {
      return http.Response(
        jsonEncode({'ok': false, 'error': 'Service indisponible.'}),
        503,
        headers: _json,
      );
    }
    switch (req.url.path) {
      case '/api/version':
        return _ok({'build': 'abc123def456', 'releases': []});
      case '/api/app/v1/vitrine':
        return _ok({
          'announcements': [
            {'id': 'a1', 'title': 'Le meilleur de nos terres', 'body': 'Le vrai goût de la terre.', 'link_path': '/boutique', 'link_label': 'Goûter au vrai', 'pinned': true},
          ],
          'company': {
            'phone': '+2290169927070',
            'phone_label': '+229 01 69 92 70 70',
            'email': 'info@corabeille.com',
            'whatsapp': 'https://wa.me/2290169927070',
          },
          'products': [_product],
          'formations': [],
          'events': [],
          'posts': [],
        });
      case '/api/app/v1/catalogue/produits':
        return _ok({
          'items': [_product],
          'page': 0,
          'next_page': null,
        });
      case '/api/app/v1/fiche/produits/p1':
        return _ok({..._product, 'images': [], 'variants': []});
      case '/api/app/v1/moi':
        if (req.headers['authorization'] == null) {
          return http.Response(
            jsonEncode({
              'ok': false,
              'status': 401,
              'error': 'Connexion requise.',
            }),
            401,
            headers: _json,
          );
        }
        return _ok({
          'id': 'u1',
          'full_name': 'Awa Dossou',
          'phone': '+22901000000',
          'account': {'complete': true, 'missing': []},
          'role': 'courier',
          'spaces': ['membre', 'livreur'],
        });
    }
    return _ok({'items': [], 'page': 0, 'next_page': null});
  }),
);

Future<void> _open(WidgetTester tester, Api api, AuthService auth) async {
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

  testWidgets('fil : vitrine du serveur et contacts officiels', (tester) async {
    await _open(tester, fakeApi(), FakeAuth());
    expect(find.text('Bienvenue chez CORABEILLE'), findsOneWidget);
    // Annonce du Fil du site, épinglée, avec son bouton vers la boutique.
    expect(find.text('Le meilleur de nos terres'), findsOneWidget);
    expect(find.text('Goûter au vrai'), findsOneWidget);
    expect(find.text('Miel de Djougou'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('WhatsApp'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('WhatsApp'), findsOneWidget);
  });

  testWidgets('télévision : fil, directs et Moi seulement (ni boutique ni panier)', (tester) async {
    DeviceCaps.debugOverride = DeviceCaps.tv;
    addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(tester, fakeApi(), FakeAuth());
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.destinations.length, 3);
    await tester.tap(find.text('Directs').last);
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 1);
  });

  testWidgets('serveur injoignable : message du serveur et bouton Réessayer', (
    tester,
  ) async {
    await _open(tester, fakeApi(up: false), FakeAuth());
    expect(find.text('Service indisponible.'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
  });

  testWidgets('fiche produit : ajout au panier, total dans l\'onglet Panier', (
    tester,
  ) async {
    await _open(tester, fakeApi(), FakeAuth());
    await tester.ensureVisible(find.text('Miel de Djougou'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Miel de Djougou'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter au panier'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Panier'));
    await tester.pumpAndSettle();
    expect(find.text('Total indicatif'), findsOneWidget);
    expect(find.text('Miel de Djougou'), findsOneWidget);
  });

  testWidgets('Moi : connexion par téléphone, puis compte et espaces du rôle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final seen = <String?>[];
    final auth = FakeAuth();
    await _open(tester, fakeApi(seen: seen), auth);
    await tester.tap(find.text('Connexion').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('login-phone')),
      '+22901000000',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('login-phone-go')));
    await tester.tap(find.byKey(const Key('login-phone-go')));
    await tester.pumpAndSettle();
    expect(auth.lastPhone, '+22901000000');
    await tester.enterText(find.byKey(const Key('login-code')), '123456');
    await tester.ensureVisible(find.byKey(const Key('login-phone-go')));
    await tester.tap(find.byKey(const Key('login-phone-go')));
    await tester.pumpAndSettle();
    // Un livreur arrive directement dans son espace ; le retour mène à son compte.
    expect(find.byType(CourierSpace), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    // Carte profil : nom et rôle ; l'espace Livreur figure aussi dans « Compte ».
    expect(find.text('Awa Dossou'), findsOneWidget);
    expect(find.text('Livreur'), findsWidgets);
    expect(find.byKey(const Key('me-space-livreur')), findsOneWidget);
    expect(seen.contains('Bearer a.b.c'), isTrue);
  });

  testWidgets(
    'création de compte : nom et prénoms, puis code ; Google proposé',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = FakeAuth();
      await _open(tester, fakeApi(), auth);
      await tester.tap(find.text('Connexion').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('login-google')), findsOneWidget);
      await tester.tap(find.text('Nouveau compte'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nom de famille'),
        'Dossou',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Prénom(s)'),
        'Awa',
      );
      await tester.enterText(
        find.byKey(const Key('login-phone')),
        '+22901000000',
      );
      await tester.pumpAndSettle();
      // Règles : le bouton attend la case (jamais cochée d'avance).
      await tester.ensureVisible(find.byKey(const Key('login-phone-go')));
      await tester.tap(find.byKey(const Key('login-phone-go')));
      await tester.pumpAndSettle();
      expect(auth.lastSignupName, isNull);
      await tester.ensureVisible(find.byKey(const Key('lg-consent')));
      await tester.tap(find.byKey(const Key('lg-consent')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('login-phone-go')));
      await tester.tap(find.byKey(const Key('login-phone-go')));
      await tester.pumpAndSettle();
      expect(auth.lastSignupName, 'Awa Dossou');
      expect(find.byKey(const Key('login-code')), findsOneWidget);
    },
  );

  test('messages du serveur traduits avec la table du site', () {
    final m = ServerMessages({
      'Connexion requise.': 'Sign-in required.',
      'à {a} km': '{a} km away',
      'Essaim': 'Swarm',
    });
    expect(m.tr('Connexion requise.'), 'Sign-in required.');
    expect(m.tr('à 3 km'), '3 km away');
    expect(m.tr('URG-1 · Essaim · à 3 km'), 'URG-1 · Swarm · 3 km away');
    expect(m.tr('Inconnu'), 'Inconnu');
    expect(
      m.tr('Certains champs ne sont pas acceptés : phone.'),
      'Some fields are not accepted: phone.',
    );
  });
}
