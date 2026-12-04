import 'dart:convert';

import 'package:corabeille/api.dart';
import 'package:corabeille/main.dart';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Api fakeApi({bool up = true}) => Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        if (!up) return http.Response('err', 503);
        if (req.url.path == '/api/version') {
          return http.Response(
            jsonEncode({
              'build': 'abc123def456',
              'releases': [
                {
                  'date': '2026-11-24',
                  'items': [
                    {'for': ['all'], 'fr': 'Écran de bienvenue', 'en': 'Welcome screen'},
                    {'for': ['staff'], 'fr': 'Réservé équipe', 'en': 'Staff only'},
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets('accueil : nouveautés publiques du serveur, pas celles de l\'équipe', (tester) async {
    await tester.pumpWidget(CorabeilleApp(api: fakeApi()));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue chez CORABEILLE'), findsOneWidget);
    expect(find.text('Écran de bienvenue'), findsOneWidget);
    expect(find.text('Réservé équipe'), findsNothing);
  });

  testWidgets('serveur injoignable : message et bouton Réessayer', (tester) async {
    await tester.pumpWidget(CorabeilleApp(api: fakeApi(up: false)));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsOneWidget);
  });

  testWidgets('onglet À propos : version du serveur', (tester) async {
    await tester.pumpWidget(CorabeilleApp(api: fakeApi()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('À propos'));
    await tester.pumpAndSettle();
    expect(find.text('abc123def456'), findsOneWidget);
  });
}
