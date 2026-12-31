// Assistance par chat (Chatwoot, serveur 0243) : écran natif, fermé tant que le serveur ne l'ouvre pas,
// conversations du compte, nouvelle question puis messages relus par le serveur.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/support_chat.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home,
  Map<String, Object? Function(Map<String, dynamic>)> answers,
) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      final f = answers[name];
      return _ok(f == null ? {'ok': true} : f(body));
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
  testWidgets('fermée tant que le serveur ne l\'ouvre pas', (tester) async {
    await _show(tester, const SupportChatScreen(), {'supportThreads': (_) => {'open': false, 'threads': []}});
    expect(find.byKey(const Key('sup-closed')), findsOneWidget);
    expect(find.byKey(const Key('sup-new')), findsNothing);
  });

  testWidgets('conversations du compte', (tester) async {
    await _show(tester, const SupportChatScreen(), {
      'supportThreads': (_) => {
            'open': true,
            'threads': [
              {'id': 12, 'status': 'open', 'last': {'content': 'Bonjour, ma commande ?'}},
            ],
          },
    });
    expect(find.byKey(const Key('sup-thread-12')), findsOneWidget);
    expect(find.text('Bonjour, ma commande ?'), findsOneWidget);
    expect(find.text('En cours'), findsOneWidget);
  });

  testWidgets('nouvelle question : premier message, puis relecture par le serveur', (tester) async {
    final calls = await _show(tester, const SupportThreadScreen(), {
      'supportSend': (_) => {'conversation_id': 7, 'message': {'id': 1, 'content': 'Aide', 'mine': true}},
      'supportMessages': (_) => {
            'messages': [
              {'id': 1, 'content': 'Aide', 'mine': true},
              {'id': 2, 'content': 'Nous regardons.', 'mine': false, 'author': 'Koffi'},
            ],
          },
    });
    expect(find.byKey(const Key('sup-empty')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('sup-input')), 'Aide');
    await tester.tap(find.byKey(const Key('sup-send')));
    await tester.pumpAndSettle();
    final send = calls.firstWhere((c) => c.$1 == 'supportSend');
    expect(send.$2, {'conversation_id': null, 'content': 'Aide'});
    expect(calls.any((c) => c.$1 == 'supportMessages' && c.$2['conversation_id'] == 7), isTrue);
    expect(find.text('Nous regardons.'), findsOneWidget);
    expect(find.text('Koffi'), findsOneWidget);
    expect(find.text('Conversation n° 7'), findsOneWidget);
  });
}
