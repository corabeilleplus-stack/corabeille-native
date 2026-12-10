// Directs et rediffusions dans l'application : programme, accès réservé, commentaires.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/lives_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _fn(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: _json,
);

const _id = '11111111-2222-3333-4444-555555555555';

Widget _app(Api api, Widget home, {bool signedIn = false}) => AppScope(
  api: api,
  auth: FakeAuth(signedIn: signedIn),
  cart: Cart(),
  messages: ServerMessages(),
  child: MaterialApp(
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  ),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets('programme : direct en cours et rediffusion', (tester) async {
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async => _fn({
        'items': [
          {'id': _id, 'title': 'Récolte en direct', 'status': 'live', 'can_watch': true},
          {
            'id': '99999999-2222-3333-4444-555555555555',
            'title': 'Formation essaimage',
            'status': 'ended',
            'has_replay': true,
            'can_watch': false,
          },
        ],
      })),
    );
    await tester.pumpWidget(_app(api, const Scaffold(body: LiveProgramList())));
    await tester.pumpAndSettle();
    expect(find.text('Récolte en direct'), findsOneWidget);
    expect(find.text('En direct'), findsOneWidget);
    expect(find.text('Rediffusion'), findsOneWidget);
  });

  testWidgets('direct réservé : explication, pas de lecteur', (tester) async {
    final calls = <String>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        calls.add(req.url.pathSegments.last);
        return _fn({
          'stream': {'id': _id, 'title': 'Formation privée', 'status': 'live', 'formation_id': 'f1'},
          'can_watch': false,
          'reason': 'registration',
          'player': null,
        });
      }),
    );
    await tester.pumpWidget(_app(api, const LiveWatchScreen(id: _id)));
    await tester.pumpAndSettle();
    expect(find.textContaining('inscrites à la formation'), findsOneWidget);
    expect(find.text('Ouvrir sur le site'), findsNothing);
    expect(find.text('Voir la formation'), findsOneWidget);
    expect(calls, ['directWatch']);
  });

  testWidgets('programmé : commentaires lus et envoyés par un membre', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final posted = <Map<String, dynamic>>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        final body = jsonDecode(req.body.isEmpty ? '{}' : req.body) as Map<String, dynamic>;
        switch (name) {
          case 'directWatch':
            return _fn({
              'stream': {'id': _id, 'title': 'Visite du rucher', 'status': 'scheduled', 'comments_mode': 'everyone'},
              'can_watch': true,
              'player': null,
            });
          case 'liveFeed':
            return _fn({
              'ready': true,
              'comments': [
                {'id': 4, 'author_name': 'Awa', 'body': 'Bonjour à tous'},
              ],
            });
          case 'liveCommentPost':
            posted.add(body);
            return _fn({'ok': true});
        }
        return _fn({});
      }),
    );
    await tester.pumpWidget(_app(api, const LiveWatchScreen(id: _id), signedIn: true));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour à tous'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('live-comment')), 'Merci !');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(posted.single, {'id': _id, 'body': 'Merci !'});
    await tester.pumpWidget(const SizedBox());
  });
}
