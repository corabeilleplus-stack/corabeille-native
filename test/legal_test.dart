// Règles : case jamais cochée d'avance, lecture dans l'application, accord enregistré (native).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/ui/common.dart';
import 'package:corabeille/ui/legal.dart';
import 'package:flutter/widgets.dart' show Key, Widget, Builder, Navigator;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp, Scaffold, TextButton, Text, Checkbox, FilledButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {List<String> missing = const ['general', 'member']}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  LegalDocs.resetForTest();
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (name == 'documents-legaux') {
        return http.Response(
          jsonEncode({
            'regles': {
              'general': {'title': 'Politique générale', 'version': '2026-12-10', 'body': '### En quelques mots\n\n- Nous ne vendons **jamais** vos données.'},
            },
            'a_propos': {'short': '', 'body': 'Tout a commencé en 2022.'},
          }),
          200,
          headers: _json,
        );
      }
      final data = switch (name) {
        'legalStatus' => {'ready': true, 'missing': missing, 'updated': <String>[]},
        'legalAccept' => {'ready': true, 'missing': <String>[], 'updated': <String>[]},
        _ => {'ok': true},
      };
      return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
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
  testWidgets('accord demandé après la connexion : case obligatoire, texte lu dans l\'application, preuve « native »',
      (tester) async {
    late Api api;
    final calls = await _show(
      tester,
      Scaffold(
        body: Builder(builder: (context) {
          api = AppScope.of(context).api;
          return TextButton(
            key: const Key('go'),
            onPressed: () => checkLegal(context, api),
            child: const Text('ouvrir'),
          );
        }),
      ),
    );
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
    expect(find.text('Avant de continuer'), findsOneWidget);
    final accept = find.byKey(const Key('lg-accept'));
    expect(tester.widget<Checkbox>(find.byKey(const Key('lg-consent'))).value, isFalse);
    expect(tester.widget<FilledButton>(accept).onPressed, isNull);

    // Le texte s'ouvre dans l'application (aucun navigateur).
    await tester.tapOnText(find.textRange.ofSubstring('politique générale et confidentialité'));
    await tester.pumpAndSettle();
    expect(find.textContaining('jamais'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('jamais'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('lg-consent')));
    await tester.pump();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'legalAccept').single.$2, {
      'documents': ['general', 'member'],
      'channel': 'native',
      'context': 'signup',
    });
    expect(find.text('Avant de continuer'), findsNothing);
  });

  testWidgets('rien à accepter : aucune fenêtre', (tester) async {
    await _show(
      tester,
      Scaffold(
        body: Builder(builder: (context) {
          return TextButton(
            key: const Key('go'),
            onPressed: () => checkLegal(context, AppScope.of(context).api),
            child: const Text('ouvrir'),
          );
        }),
      ),
      missing: const [],
    );
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
    expect(find.text('Avant de continuer'), findsNothing);
  });
}
