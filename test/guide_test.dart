// Guide du profil (étapes selon le rôle, « Essayer » ouvre le vrai écran) et assistante
// (questions suggérées, réponse avec écran proposé, passage de main à l'équipe).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/assistant_screen.dart';
import 'package:corabeille/screens/guide_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<(List<(String, Map<String, dynamic>)>, GoRouter)> _show(WidgetTester tester, String start, {String role = 'accountant'}) async {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path == '/api/app/v1/moi') {
        return http.Response(jsonEncode({'id': 'u1', 'role': role}), 200, headers: _json);
      }
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (name == 'appGuideStatus') {
        return _ok({
          'available': true,
          'role': role,
          'screens': [
            {'route': '/equipe/finances', 'label': 'Finances'},
          ],
        });
      }
      if (name == 'appGuideAsk') {
        return _ok({'answer': 'Ouvrez Finances, onglet Soldes.', 'route': '/equipe/finances', 'handoff': false});
      }
      return _ok({});
    }),
  );
  final router = GoRouter(initialLocation: start, routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Accueil'))),
    GoRoute(path: '/guide', builder: (_, _) => const GuideScreen()),
    GoRoute(path: '/assistant', builder: (_, _) => const AssistantScreen()),
    GoRoute(path: '/equipe/finances', builder: (_, _) => const Scaffold(body: Text('Écran Finances'))),
    GoRoute(path: '/equipe', builder: (_, _) => const Scaffold(body: Text('Écran Équipe'))),
  ]);
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp.router(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    ),
  ));
  await tester.pumpAndSettle();
  return (calls, router);
}

void main() {
  test('étapes du guide selon le profil', () {
    final acc = guideSteps('accountant').map((s) => s.route).toList();
    expect(acc, containsAll(['/equipe', '/equipe/taches', '/equipe/finances']));
    expect(acc, isNot(contains('/equipe/studio')));
    expect(guideSteps('courier').every((s) => s.route == '/livreur'), isTrue);
    expect(guideSteps('member').map((s) => s.route), contains('/urgence'));
  });

  testWidgets('guide : « Essayer » ouvre le vrai écran', (tester) async {
    final (_, router) = await _show(tester, '/');
    router.push('/guide');
    await tester.pumpAndSettle();
    expect(find.text('Guide : Comptable'), findsOneWidget);
    await tester.tap(find.byKey(const Key('guide-try-g_staff1')));
    await tester.pumpAndSettle();
    expect(find.text('Écran Équipe'), findsOneWidget);
  });

  testWidgets('assistante : question suggérée, réponse et écran proposé', (tester) async {
    final (calls, _) = await _show(tester, '/assistant');
    await tester.tap(find.byKey(const Key('a-sug-Que dois-je faire aujourd\'hui ?')));
    await tester.pumpAndSettle();
    final ask = calls.where((c) => c.$1 == 'appGuideAsk').single.$2;
    expect(ask['locale'], 'fr');
    expect(ask['history'], isEmpty);
    expect(find.text('Ouvrez Finances, onglet Soldes.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('a-open-/equipe/finances')));
    await tester.pumpAndSettle();
    expect(find.text('Écran Finances'), findsOneWidget);
  });
}

