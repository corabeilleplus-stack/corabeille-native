// Bulle abeille et Urgence abeilles natives (propriétaire, 08/12/2026).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/core/media_upload.dart';
import 'dart:typed_data' show Uint8List;
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};

Api server({bool enabled = true, List<Map<String, dynamic>>? sent}) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    Object body;
    switch (req.url.path) {
      case '/api/urgence-abeilles':
        body = {
          'ok': true,
          'data': {
            'enabled': enabled,
            'team_phone': '+2290169927070',
            'safety': {
              'numbers': {'pompiers': '118', 'police': '117'},
              'advice': ['Éloignez-vous calmement.'],
            },
          },
        };
      case '/api/urgence-abeilles/signalement':
        sent?.add(jsonDecode(req.body) as Map<String, dynamic>);
        body = {
          'ok': true,
          'data': {'code': 'URG-42', 'follow_token': 'tok', 'responders': 2},
        };
      case '/api/urgence-abeilles/fichier':
        body = {
          'ok': true,
          'data': {'path': 'pending/11111111-2222-4333-8444-555555555555.jpg', 'token': 'jeton', 'bucket': 'bee-alerts'},
        };
      case '/api/urgence-abeilles/suivi':
        body = {
          'ok': true,
          'data': {'code': 'URG-42', 'status': 'a_assigner', 'steps': []},
        };
      case '/api/urgence-abeilles/analyse':
        body = {'ok': true, 'data': {}};
      case '/api/app/v1/vitrine':
        body = {
          'company': {},
          'products': [],
          'formations': [],
          'events': [],
          'posts': [],
        };
      default:
        body = {
          'items': [],
          'page': 0,
          'next_page': null,
          'build': 'x',
          'releases': [],
        };
    }
    return http.Response(jsonEncode(body), 200, headers: _json);
  }),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets(
    'bulle : accès rapide puis Urgence abeilles, signalement et suivi',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sent = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        CorabeilleApp(
          api: server(sent: sent),
          auth: FakeAuth(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bee-bubble')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bubble-emergency')));
      await tester.pumpAndSettle();
      expect(find.text("La sécurité d'abord"), findsOneWidget);
      expect(find.text('Pompiers 118'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Ville'),
        'Abomey-Calavi',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Numéro de téléphone'),
        '+22901000000',
      );
      await tester.pumpAndSettle();
      debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(1200, 7)), 'essaim.jpg', 'image/jpeg');
      addTearDown(() => debugPickMedia = null);
      await tester.ensureVisible(find.byKey(const Key('bee-media')));
      await tester.tap(find.byKey(const Key('bee-media')));
      await tester.pumpAndSettle();
      expect(find.text('1 fichier(s) joint(s)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('bee-send')));
      await tester.tap(find.byKey(const Key('bee-send')));
      await tester.pumpAndSettle();
      expect(sent.single, containsPair('city', 'Abomey-Calavi'));
      expect(sent.single['kind'], 'essaim');
      expect(sent.single['media'], ['pending/11111111-2222-4333-8444-555555555555.jpg']);
      expect(find.text('Signalement URG-42 reçu'), findsOneWidget);
      expect(find.textContaining("recherche d'un apiculteur"), findsOneWidget);
    },
  );

  testWidgets(
    'signalement en ligne fermé : secours et message, pas de formulaire',
    (tester) async {
      await tester.pumpWidget(
        CorabeilleApp(api: server(enabled: false), auth: FakeAuth()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bee-bubble')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bubble-emergency')));
      await tester.pumpAndSettle();
      expect(find.text('Pompiers 118'), findsOneWidget);
      expect(
        find.textContaining('signalement en ligne est fermé'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('bee-send')), findsNothing);
    },
  );
}
