// Affichage et accessibilité : réglages gardés sur l'appareil, appliqués à toute l'application
// (taille du texte, thème, mouvement), et l'écran des réglages ouvert depuis le Fil.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/display.dart';
import 'package:corabeille/main.dart';
import 'package:flutter/widgets.dart' show MediaQuery;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show Icons, MaterialApp, ThemeMode;

import 'fakes.dart';

Api _api() => Api(
  base: 'https://exemple.test',
  client: MockClient(
    (req) async => http.Response(
      jsonEncode({
        'company': {},
        'products': [],
        'formations': [],
        'events': [],
        'posts': [],
        'items': [],
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    ),
  ),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  test('réglages gardés puis relus sur l\'appareil', () async {
    final store = MemoryDisplayStore();
    DisplayPrefs(store).update((p) {
      p.fontScale = FontScale.xlarge;
      p.highContrast = true;
      p.language = 'en';
    });
    await Future<void>.delayed(Duration.zero);
    final again = DisplayPrefs(store);
    await again.load();
    expect(again.fontScale, FontScale.xlarge);
    expect(again.highContrast, isTrue);
    expect(again.language, 'en');
  });

  testWidgets(
    'texte très grand, thème sombre et mouvement réduit appliqués partout',
    (tester) async {
      final prefs = DisplayPrefs()
        ..fontScale = FontScale.xlarge
        ..theme = ThemePref.dark
        ..reducedMotion = true;
      await tester.pumpWidget(
        CorabeilleApp(api: _api(), auth: FakeAuth(), display: prefs),
      );
      await tester.pumpAndSettle();
      final ctx = tester.element(find.text('Bienvenue chez CORABEILLE'));
      expect(MediaQuery.textScalerOf(ctx).scale(10), closeTo(13, 0.01));
      expect(MediaQuery.disableAnimationsOf(ctx), isTrue);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
    },
  );

  testWidgets('le bouton du Fil ouvre « Affichage et accessibilité »', (
    tester,
  ) async {
    await tester.pumpWidget(
      CorabeilleApp(api: _api(), auth: FakeAuth(), display: DisplayPrefs()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.accessibility_new));
    await tester.pumpAndSettle();
    expect(find.text('Affichage et accessibilité'), findsWidgets);
    expect(find.text('Contraste renforcé'), findsOneWidget);
  });
}
