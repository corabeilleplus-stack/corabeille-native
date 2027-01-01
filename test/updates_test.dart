// Mises à jour et guide de bienvenue (propriétaire, 04/12/2026).
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:crypto/crypto.dart';
import 'package:corabeille/core/updates.dart';
import 'package:corabeille/core/welcome.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/screens/welcome_screen.dart';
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

class FakeInstaller implements ApkInstaller {
  FakeInstaller(this.dir);
  final String dir;
  bool ok = false;
  int settingOpened = 0;
  String? installed;
  bool refuse = false;
  @override
  Future<String> folder() async => dir;
  @override
  Future<bool> allowed() async => ok;
  @override
  Future<void> openSetting() async => settingOpened++;
  @override
  Future<void> install(String path) async {
    if (refuse) throw const ProcessException('installateur', []);
    installed = path;
  }
}

Api apkServer(List<int> apk, String sum, {String platform = 'android'}) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    if (req.url.path == '/api/application/$platform') {
      return http.Response.bytes(apk, 200);
    }
    return http.Response(
      jsonEncode({
        'ready': true,
        'release': {
          'version': '0.7.0',
          'files': [
            {'platform': platform, 'url': '/api/application/$platform', 'sha256': sum},
          ],
        },
      }),
      200,
      headers: _json,
    );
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
    'ordinateur : nouvelle version proposée, puis téléchargée par le lien officiel',
    () async {
      Uri? opened;
      final u = Updates(
        serverWith(latest: '0.7.0'),
        current: '0.6.0',
        platform: 'windows',
        opener: (uri) async {
          opened = uri;
          return true;
        },
      );
      expect(await u.check(), isTrue);
      expect(u.showBanner, isTrue);
      expect(await u.install(), isTrue);
      expect(opened.toString(), 'https://exemple.test/api/application/windows');
      u.dismiss();
      expect(u.showBanner, isFalse);
    },
  );

  test('Android : téléchargée dans l\'application, vérifiée, installateur ouvert', () async {
    final apk = utf8.encode('fichier-apk-officiel');
    final sum = sha256.convert(apk).toString();
    final dir = Directory.systemTemp.createTempSync('maj');
    addTearDown(() => dir.deleteSync(recursive: true));
    final inst = FakeInstaller(dir.path);
    final notified = <String>[];
    final u = Updates(
      apkServer(apk, sum),
      current: '0.6.0',
      platform: 'android',
      installer: inst,
    )..onNewVersion = notified.add;
    expect(await u.check(), isTrue);
    await u.check();
    expect(notified, ['0.7.0']); // une seule notification par version
    // Autorisation d'installer absente : le réglage d'Android s'ouvre d'abord.
    expect(await u.install(), isTrue);
    expect(u.phase, UpdatePhase.needPermission);
    expect(inst.settingOpened, 1);
    inst.ok = true;
    expect(await u.install(), isTrue);
    expect(u.phase, UpdatePhase.ready);
    expect(inst.installed, '${dir.path}/CORABEILLE-0.7.0.apk');
    expect(File(inst.installed!).readAsBytesSync(), apk);
  });

  test('Android : fichier différent de celui publié → jamais installé', () async {
    final dir = Directory.systemTemp.createTempSync('maj');
    addTearDown(() => dir.deleteSync(recursive: true));
    final inst = FakeInstaller(dir.path)..ok = true;
    final u = Updates(
      apkServer(utf8.encode('fichier-modifie'), 'a' * 64),
      current: '0.6.0',
      platform: 'android',
      installer: inst,
    );
    await u.check();
    expect(await u.install(), isFalse);
    expect(u.phase, UpdatePhase.failed);
    expect(inst.installed, isNull);
    expect(File('${dir.path}/CORABEILLE-0.7.0.apk').existsSync(), isFalse);
  });

  test('Windows : téléchargée dans l\'application, vérifiée, installateur ouvert', () async {
    final exe = utf8.encode('installateur-officiel');
    final dir = Directory.systemTemp.createTempSync('maj');
    addTearDown(() => dir.deleteSync(recursive: true));
    final inst = FakeInstaller(dir.path)..ok = true;
    final opened = <Uri>[];
    Updates make(String sum) => Updates(
      apkServer(exe, sum, platform: 'windows'),
      current: '0.6.0',
      platform: 'windows',
      installer: inst,
      opener: (u) async {
        opened.add(u);
        return true;
      },
    );
    final u = make(sha256.convert(exe).toString());
    await u.check();
    expect(u.inApp, isTrue);
    expect(await u.install(), isTrue);
    expect(inst.installed, '${dir.path}/CORABEILLE-0.7.0.exe');
    expect(opened, isEmpty);
    // Fichier différent : jamais ouvert, ni ici ni par le navigateur.
    inst.installed = null;
    final bad = make('a' * 64);
    await bad.check();
    expect(await bad.install(), isFalse);
    expect(inst.installed, isNull);
    expect(opened, isEmpty);
    // Windows refuse l'installateur : le navigateur prend le relais.
    inst.refuse = true;
    final no = make(sha256.convert(exe).toString());
    await no.check();
    expect(await no.install(), isTrue);
    expect(no.phase, UpdatePhase.idle);
    expect(opened.single.path, '/api/application/windows');
  });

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

  testWidgets('mise à jour : ouverture comptée une fois pour la nouvelle version, plus jamais ensuite', (
    tester,
  ) async {
    final store = MemoryWelcomeStore(version: '0.1.0');
    await tester.pumpWidget(
      CorabeilleApp(api: serverWith(), auth: FakeAuth(), welcome: store),
    );
    await tester.pumpAndSettle();
    // Mouvement réduit (essais) : pas d'animation, l'application s'ouvre et la version est notée.
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.text('Fil'), findsWidgets);
    expect(store.version, kAppVersion);
  });
}
