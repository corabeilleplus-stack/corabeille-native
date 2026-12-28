// Formulaires et enquêtes natifs (parité du 28/12/2026).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_forms.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, Object> data,
    {String lang = 'fr', Map<String, String> fail = const {}}) async {
  tester.view.physicalSize = const Size(900, 3000);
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
      return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data[name] ?? <String, Object>{}}), 200, headers: _json);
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






const _form = {
  'id': 'f1', 'title': 'Satisfaction formation', 'category': 'survey', 'is_published': false, 'is_anonymous': false,
  'questions': [
    {'id': 'q1', 'type': 'single_choice', 'label': 'Contenu utile ?', 'required': true, 'options': ['Oui', 'Non']},
    {'id': 'q2', 'type': 'textarea', 'label': 'Remarques', 'required': false, 'options': []},
  ],
};

void main() {
  for (final lang in ['fr', 'en']) {
    testWidgets('liste et publication ($lang)', (tester) async {
      final calls = await _show(tester, const StaffFormsScreen(), {'surveyFormsStaff': {'items': [_form]}}, lang: lang);
      expect(find.text('Satisfaction formation'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sf-pub-f1')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'businessCommand').single.$2,
          {'entity': 'SurveyForm', 'action': 'update', 'id': 'f1', 'values': {'is_published': true}});
    });
  }

  testWidgets('constructeur : titre et intitulés obligatoires', (tester) async {
    await _show(tester, const FormBuilderScreen(), {});
    await tester.tap(find.byKey(const Key('sf-f-save')));
    await tester.pumpAndSettle();
    expect(find.text('Le titre est obligatoire.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('sf-f-title')), 'Données ruchers');
    await tester.tap(find.byKey(const Key('sf-add-q')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sf-f-save')));
    await tester.pumpAndSettle();
    expect(find.text('Chaque question doit avoir un intitulé.'), findsOneWidget);
  });

  testWidgets('réponses : répartition des choix et réponses libres', (tester) async {
    final calls = await _show(tester, const FormResponsesScreen(form: _form), {
      'surveyResponsesStaff': {'items': [
        {'id': 'r1', 'respondent_name': 'Awa', 'answers': [{'question_id': 'q1', 'value': 'Oui'}, {'question_id': 'q2', 'value': 'Très bien'}], 'created_date': '2026-12-28T10:00:00Z'},
        {'id': 'r2', 'respondent_name': '', 'answers': [{'question_id': 'q1', 'value': 'Oui'}], 'created_date': '2026-12-28T11:00:00Z'},
        {'id': 'r3', 'respondent_name': '', 'answers': [{'question_id': 'q1', 'value': 'Non'}], 'created_date': '2026-12-28T12:00:00Z'},
      ]},
    });
    expect(calls.single.$2, {'form_id': 'f1'});
    expect(find.text('3 réponse(s)'), findsOneWidget);
    expect(find.text(' 2 (67 %)'), findsOneWidget);
    expect(find.text('• Très bien'), findsOneWidget);
    expect(find.byKey(const Key('sf-csv')), findsOneWidget);
  });

  test('lien public du formulaire', () {
    expect(publicFormUrl('f1'), 'https://corabeille.com/formulaire/f1');
  });
}
