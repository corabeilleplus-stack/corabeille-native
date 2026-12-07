// Mises à jour et guide de bienvenue (propriétaire, 04/12/2026).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/updates.dart';
import 'package:corabeille/core/welcome.dart';
import 'package:corabeille/main.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};

Api serverWith({String latest = '0.7.0', bool up = true}) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    if (!up) return http.Response('{}', 503, headers: _json);
    final body = switch (req.url.path) {
      '/api/application' => {
        'ready': true,
        'release': {
          'version': latest,
          'files': [
            {'platform': 'android', 'url': '/api/application/android'},
            {'platform': 'windows', 'url': '/api/application/windows'},
          ],
        },
      },
      '/api/app/v1/vitrine' => {
        'company': {},
        'products': [],
        'formations': [],
        'events': [],
        'posts': [],
      },
      '/api/version' => {'build': 'abc', 'releases': []},
      _ => {'items': [], 'page': 0, 'next_page': null},
    };
    return http.Response(jsonEncode(body), 200, headers: _json);
  }),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  test('versions comparées chiffre par chiffre', () {
    expect(isNewer('0.10.0', '0.9.9'), isTrue);
    expect(isNewer('0.6.0', '0.6.0'), isFalse);
    expect(isNewer('0.5.9', '0.6.0'), isFalse);
  });

  test(
    'nouvelle version : proposée, puis téléchargée par le lien officiel',
    () async {
      Uri? opened;
      final u = Updates(
        serverWith(latest: '0.7.0'),
        current: '0.6.0',
        platform: 'android',
        opener: (uri) async {
          opened = uri;
          return true;
        },
      );
      expect(await u.check(), isTrue);
      expect(u.showBanner, isTrue);
      expect(await u.install(), isTrue);
      expect(opened.toString(), 'https://exemple.test/api/application/android');
      u.dismiss();
      expect(u.showBanner, isFalse);
    },
  );

  test('déjà à jour, ou plateforme sans fichier : rien', () async {
    expect(
      await Updates(
        serverWith(latest: '0.6.0'),
        current: '0.6.0',
        platform: 'android',
      ).check(),
      isFalse,
    );
    expect(
      await Updates(
        serverWith(latest: '0.9.0'),
        current: '0.6.0',
        platform: 'linux',
      ).check(),
      isFalse,
    );
    expect(
      await Updates(serverWith(), current: '0.6.0', platform: null).check(),
      isFalse,
    );
  });

  test(
    'serveur injoignable : erreur remontée pour la vérification demandée',
    () async {
      final u = Updates(
        serverWith(up: false),
        current: '0.6.0',
        platform: 'android',
      );
      await expectLater(u.check(), throwsA(isA<ApiError>()));
      expect(u.checking, isFalse);
    },
  );

  testWidgets('bandeau « Mettre à jour » dans l\'application', (tester) async {
    final api = serverWith(latest: '0.7.0');
    final u = Updates(
      api,
      current: '0.6.0',
      platform: 'windows',
      opener: (_) async => true,
    );
    await tester.runAsync(u.check);
    await tester.pumpWidget(
      CorabeilleApp(api: api, auth: FakeAuth(), updates: u),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle version 0.7.0 disponible'), findsOneWidget);
    await tester.tap(find.byKey(const Key('update-now')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Le fichier officiel se télécharge'),
      findsOneWidget,
    );
  });

  testWidgets('première ouverture : guide de bienvenue, puis l\'application', (
    tester,
  ) async {
    final store = MemoryWelcomeStore();
    await tester.pumpWidget(
      CorabeilleApp(api: serverWith(), auth: FakeAuth(), welcome: store),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue chez CORABEILLE'), findsOneWidget);
    expect(find.text('Suivant'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Toujours à jour'), findsOneWidget);
    await tester.tap(find.text('Commencer'));
    await tester.pumpAndSettle();
    expect(store.value, isTrue);
    expect(find.text('Fil'), findsWidgets);
  });

  testWidgets('guide déjà vu : l\'application s\'ouvre directement', (
    tester,
  ) async {
    await tester.pumpWidget(
      CorabeilleApp(
        api: serverWith(),
        auth: FakeAuth(),
        welcome: MemoryWelcomeStore(value: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Passer'), findsNothing);
    expect(find.text('Fil'), findsWidgets);
  });
}
