// Annonces du fil et pages du site dans l'application.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_contents.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Tab;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'feedAnnouncementsAdmin' => _ok({'ready': true, 'items': [
          {'id': 'a1', 'title': 'Récolte de décembre', 'body': 'Le miel nouveau est là.', 'status': 'published', 'likes': 12},
        ]}),
        'siteContentAdmin' => _ok([
          {'slug': 'accueil', 'is_published': true, 'content': {'titre': 'Le miel du Bénin', 'badge': 'Nouveau'}},
        ]),
        _ => _ok(true),
      };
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
      home: const ContentsScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('annonce : lien et texte du bouton ensemble, puis publication', (tester) async {
    final calls = await _show(tester);
    expect(find.text('Récolte de décembre'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ct-ann-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ct-a-title')), 'Formation de janvier');
    await tester.enterText(find.byKey(const Key('ct-a-body')), 'Inscriptions ouvertes.');
    await tester.enterText(find.byKey(const Key('ct-a-path')), '/formations');
    await tester.ensureVisible(find.byKey(const Key('ct-a-save')));
    await tester.tap(find.byKey(const Key('ct-a-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'feedAnnounce'), isEmpty);
    await tester.enterText(find.byKey(const Key('ct-a-label')), "S'inscrire");
    await tester.ensureVisible(find.byKey(const Key('ct-a-save')));
    await tester.tap(find.byKey(const Key('ct-a-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'feedAnnounce').single.$2, {
      'title': 'Formation de janvier',
      'body': 'Inscriptions ouvertes.',
      'link_path': '/formations',
      'link_label': "S'inscrire",
      'pinned': false,
    });
  });

  testWidgets("page d'accueil : contenu gardé et enregistré", (tester) async {
    final calls = await _show(tester);
    await tester.tap(find.widgetWithText(Tab, 'Accueil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ct-accueil-sous_titre')), 'Récolté avec soin.');
    await tester.ensureVisible(find.byKey(const Key('ct-save-accueil')));
    await tester.tap(find.byKey(const Key('ct-save-accueil')));
    await tester.pumpAndSettle();
    final sent = calls.where((c) => c.$1 == 'siteContentSave').single.$2;
    expect(sent['slug'], 'accueil');
    expect(sent['is_published'], true);
    expect(sent['content']['titre'], 'Le miel du Bénin');
    expect(sent['content']['badge'], 'Nouveau');
    expect(sent['content']['sous_titre'], 'Récolté avec soin.');
  });
}
