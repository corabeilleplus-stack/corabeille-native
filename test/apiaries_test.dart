// Carnet de ruchers natif (parité du 28/12/2026) : mes ruchers, ruchers du réseau, fiche, visite.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/apiaries.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

const _apiary = {
  'id': 'a1', 'name': 'Rucher de Zinvié', 'commune': 'Abomey-Calavi', 'village': 'Zinvié', 'owner_kind': 'member',
  'hive_count': 12, 'active_colonies': 9, 'hive_types': ['kenyane'], 'mine': true, 'can_edit': true, 'can_visit': true,
  'lat': 6.6, 'lng': 2.3, 'public_map': true, 'photos': [],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, Object> data,
    {String lang = 'fr', Map<String, String> fail = const {}}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (fail.containsKey(name)) {
        return http.Response(jsonEncode({'ok': false, 'status': 403, 'error': fail[name]}), 403, headers: _json);
      }
      return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data[name] ?? <Object>[]}), 200, headers: _json);
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('membre non apiculteur : pas d\'ajout, explication', (tester) async {
    await _show(tester, const ApiariesScreen(), {'apiariesList': {'can_create': false, 'admin': false, 'apiaries': []}});
    expect(find.byKey(const Key('ap-add')), findsNothing);
    expect(find.textContaining('réservé aux apiculteurs'), findsOneWidget);
  });

  for (final lang in ['fr', 'en']) {
    testWidgets('apiculteur : ses ruchers ($lang)', (tester) async {
      await _show(tester, const ApiariesScreen(), {
        'apiariesList': {'can_create': true, 'admin': false, 'apiaries': [_apiary, {..._apiary, 'id': 'a2', 'mine': false}]},
      }, lang: lang);
      expect(find.byKey(const Key('ap-add')), findsOneWidget);
      expect(find.byKey(const Key('ap-card-a1')), findsOneWidget);
      expect(find.byKey(const Key('ap-card-a2')), findsNothing);
      expect(find.textContaining(lang == 'fr' ? '12 ruche(s)' : '12 hive(s)'), findsOneWidget);
    });
  }

  testWidgets('équipe : filtre et ajout d\'un rucher CORABEILLE (administration)', (tester) async {
    await _show(tester, const ApiariesScreen(manage: true), {
      'apiariesList': {
        'can_create': false, 'admin': true,
        'apiaries': [{..._apiary, 'mine': false}, {..._apiary, 'id': 'c1', 'owner_kind': 'corabeille', 'mine': false}],
      },
    });
    expect(find.byKey(const Key('ap-add-corabeille')), findsOneWidget);
    expect(find.byKey(const Key('ap-card-a1')), findsOneWidget);
    await tester.tap(find.text('CORABEILLE').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ap-card-a1')), findsNothing);
    expect(find.byKey(const Key('ap-card-c1')), findsOneWidget);
  });

  testWidgets('nouveau rucher : champs obligatoires, envoi strict', (tester) async {
    final calls = await _show(tester, const ApiaryFormScreen(), {'apiarySave': {'id': 'n1'}});
    expect(tester.widget<FilledButton>(find.byKey(const Key('ap-f-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ap-f-name')), 'Rucher du plateau');
    await tester.enterText(find.byKey(const Key('ap-f-commune')), 'Dassa-Zoumé');
    await tester.enterText(find.byKey(const Key('ap-f-hives')), '8');
    await tester.enterText(find.byKey(const Key('ap-f-lat')), '7,75');
    await tester.tap(find.byKey(const Key('ap-f-type-dadant')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ap-f-save')));
    await tester.pumpAndSettle();
    final sent = calls.firstWhere((c) => c.$1 == 'apiarySave').$2;
    expect(sent['owner_kind'], 'member');
    expect(sent['hive_count'], 8);
    expect(sent['lat'], 7.75);
    expect(sent['lng'], isNull);
    expect(sent['hive_types'], ['dadant']);
    expect(sent['public_map'], false);
  });

  testWidgets('fiche : visites, refus traduit', (tester) async {
    await _show(tester, const ApiaryDetailScreen(apiary: _apiary), {
      'apiaryVisits': [
        {'id': 'v1', 'visited_on': '2026-12-20', 'colony_strength': 'forte', 'queen_seen': true, 'harvest_honey_kg': 14, 'author_name': 'Koffi'},
      ],
    });
    expect(find.textContaining('20/12/2026 · Koffi'), findsOneWidget);
    expect(find.textContaining('Forte · reine vue · miel : 14 kg'), findsOneWidget);
  });

  testWidgets('fiche : refus du serveur traduit', (tester) async {
    await _show(tester, const ApiaryDetailScreen(apiary: _apiary), {}, fail: {'apiaryVisits': 'forbidden'});
    expect(find.text('Action réservée.'), findsOneWidget);
  });

  testWidgets('visite : seulement les valeurs données', (tester) async {
    final calls = await _show(tester, const VisitFormScreen(apiaryId: 'a1'), {'apiaryVisitAdd': {'id': 'v2'}});
    await tester.enterText(find.byKey(const Key('av-honey')), '12,5');
    await tester.enterText(find.byKey(const Key('av-notes')), 'Belle miellée');
    await tester.tap(find.byKey(const Key('av-save')));
    await tester.pumpAndSettle();
    final sent = calls.firstWhere((c) => c.$1 == 'apiaryVisitAdd').$2;
    expect(sent.keys.toSet(), {'apiary_id', 'visited_on', 'harvest_honey_kg', 'notes'});
    expect(sent['harvest_honey_kg'], 12.5);
  });
}
