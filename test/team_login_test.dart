// Connexion de l'équipe : demande de liaison, page de gestion ouverte dans le navigateur,
// session reçue du serveur après l'accord, puis arrivée dans l'espace de l'équipe.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/team_login.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, Scaffold;

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _fn(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: _json,
);

Api server(List<String> statuses, List<http.Request> seen) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    seen.add(req);
    switch (req.url.path) {
      case '/api/app/v1/fn/gestionLinkCreate':
        return _fn({
          'link_id': '00000000-0000-4000-8000-000000000001',
          'code': 'c' * 32,
          'poll': 'p' * 32,
          'seconds': 120,
        });
      case '/api/app/v1/fn/gestionLinkPoll':
        final st = statuses.isEmpty ? 'en_attente' : statuses.removeAt(0);
        return _fn({
          'status': st,
          if (st == 'approuve') 'token_hash': 'jeton-de-session-unique',
        });
    }
    return _fn({});
  }),
);

Future<void> pumpSheet(
  WidgetTester tester,
  Api api,
  FakeAuth auth,
  List<Uri> opened,
) async {
  await tester.pumpWidget(
    AppScope(
      api: api,
      auth: auth,
      cart: Cart(),
      messages: ServerMessages(),
      child: MaterialApp(
        home: Scaffold(
          body: TeamLoginSheet(
            pollEvery: const Duration(milliseconds: 50),
            openUrl: (u) async {
              opened.add(u);
              return true;
            },
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  test('adresse de la page de gestion', () {
    expect(
      teamLinkUrl('c' * 32).toString(),
      '$kServer/gestion/lier?c=${'c' * 32}&app=1',
    );
  });

  testWidgets('accord dans la gestion : session ouverte avec le jeton du serveur', (
    tester,
  ) async {
    final seen = <http.Request>[];
    final opened = <Uri>[];
    final auth = FakeAuth();
    await pumpSheet(
      tester,
      server(['en_attente', 'approuve'], seen),
      auth,
      opened,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.byKey(const Key('team-waiting')), findsOneWidget);
    expect(opened.single.queryParameters['app'], '1');
    expect(opened.single.path, '/gestion/lier');
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
    expect(auth.lastTokenHash, 'jeton-de-session-unique');
    expect(auth.signedIn, isTrue);
    // L'application se présente au serveur (appareil reconnu dans la gestion).
    expect(
      seen.first.headers['user-agent'],
      startsWith('CORABEILLE-App/'),
    );
    final poll = seen.firstWhere((r) => r.url.path.endsWith('gestionLinkPoll'));
    expect(jsonDecode(poll.body), {
      'link_id': '00000000-0000-4000-8000-000000000001',
      'poll': 'p' * 32,
    });
  });

  testWidgets('refus ou expiration : rien n\'est connecté, on peut recommencer', (
    tester,
  ) async {
    final auth = FakeAuth();
    await pumpSheet(tester, server(['refuse'], []), auth, []);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byKey(const Key('team-denied')), findsOneWidget);
    expect(find.byKey(const Key('team-retry')), findsOneWidget);
    expect(auth.signedIn, isFalse);
  });
}
