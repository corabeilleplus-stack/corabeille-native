// Studio des directs : créer un direct, modérer un commentaire, terminer.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_studio.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'studioBoard':
          return _ok({
            'configured': true,
            'streams': [
              {'id': _id, 'title': 'Récolte en direct', 'status': 'live', 'visibility': 'public'},
            ],
          });
        case 'studioSync':
          return _ok({'status': 'live'});
        case 'studioComments':
          return _ok({
            'ready': true,
            'comments': [
              {'id': 7, 'author_name': 'Awa', 'body': 'Bravo !', 'hidden': false, 'pinned': false},
            ],
          });
      }
      return _ok({'ok': true});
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
  testWidgets('créer un direct en brouillon', (tester) async {
    final calls = await _show(tester, const StudioScreen());
    expect(find.text('Récolte en direct'), findsOneWidget);
    await tester.tap(find.byKey(const Key('std-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('std-title')), 'Visite du rucher');
    await tester.tap(find.byKey(const Key('std-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'studioSave').single.$2, {
      'title': 'Visite du rucher',
      'kind': 'direct',
      'visibility': 'public',
      'comments_mode': 'everyone',
      'status': 'draft',
    });
  });

  testWidgets('masquer un commentaire, terminer le direct', (tester) async {
    final calls = await _show(
      tester,
      const StudioStreamScreen(streamId: _id, stream: {'id': _id, 'title': 'Récolte', 'status': 'live'}),
    );
    expect(find.text('Bravo !'), findsOneWidget);
    await tester.tap(find.byKey(const Key('std-c-menu-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masquer'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'studioCommentModerate').single.$2,
        {'id': _id, 'comment_id': 7, 'action': 'hide'});
    await tester.tap(find.byKey(const Key('std-end')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('std-end-ok')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'studioEnd'), isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
