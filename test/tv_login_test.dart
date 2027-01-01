// Connexion d'une télévision par QR ou code (lib/screens/tv_login.dart).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/ui/qr_view.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/device.dart';
import 'package:corabeille/screens/login_screen.dart';
import 'package:corabeille/screens/tv_login.dart';
import 'package:corabeille/core/tv_presence.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Focus, Key, SizedBox, Widget;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show AppBar, GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
http.Response _raw(Map<String, Object?> body) =>
    http.Response(jsonEncode({'ok': true, ...body}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';
const _pair = '22222222-3333-4444-8555-666666666666';
const _secret = 'abcdefghijABCDEFGHIJ0123456789_-abcdefghijk';

int polls = 0;
int startStatus = 200;
bool far = false;
bool tvGuest = false;
final tvAuth = FakeAuth();

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {FakeAuth? auth, Size size = const Size(900, 2200), GoRouter? router}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.url.path == '/api/tv/v1/start') {
        if (startStatus != 200) return http.Response('{"ok":false,"error":"too_many"}', startStatus, headers: _json);
        return _raw({'login_id': _id, 'device_secret': _secret, 'user_code': 'K7Q2M4XB', 'display_code': 'K7Q2-M4XB', 'verify_url': 'https://corabeille.com/tv?code=K7Q2M4XB', 'interval': 1});
      }
      if (req.url.path == '/api/tv/v1/poll') {
        polls++;
        return _raw(polls < 2 ? {'state': 'pending'} : tvGuest ? {'state': 'guest'} : {'state': 'approved', 'token_hash': 'jeton-unique'});
      }
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'tvLoginCode':
          return _ok({'sent': true, 'to': 'a•••@exemple.bj'});
        case 'tvLoginPreview':
          return _ok({'kind': 'tv', 'brand': 'Hisense', 'city': 'Cotonou', 'country': 'BJ', 'far': far, 'at': '2027-01-01T20:00:00Z'});
        case 'studioBoard':
          return _ok({
            'configured': true,
            'obs_profile': 'economy',
            'streams': [
              {'id': _id, 'title': 'Récolte en direct', 'status': 'live', 'visibility': 'public'},
            ],
          });
        case 'scanPairStart':
          return _ok({'pairing_id': _pair, 'secret': _secret, 'channel': 'c' * 32});
        case 'scanPairJoin':
          return _ok({'channel': 'c' * 32});
        case 'scanRelaySend':
          return _ok({'id': 7});
        case 'scanRelayPoll':
          final after = (jsonDecode(req.body) as Map)['after'];
          return _ok({'codes': after == 0 ? [{'id': 3, 'code': 'CB7K3MQ9ZX2PM'}] : []});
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
    auth: auth ?? FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: router != null
        ? MaterialApp.router(
            locale: const Locale('fr'),
            supportedLocales: const [Locale('fr'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
          )
        : MaterialApp(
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
  test('QR d\'une télévision lu par le téléphone : confirmer la connexion', () {
    final t = understandScan('https://corabeille.com/tv?code=K7Q2M4XB');
    expect((t.kind, t.value), (ScanKind.route, '/tv-connecter?code=K7Q2M4XB'));
  });

  testWidgets('télévision : QR et code affichés, puis session ouverte après confirmation', (tester) async {
    polls = 0;
    final auth = FakeAuth();
    await _show(tester, const Scaffold(body: SingleChildScrollView(child: TvLoginPanel(pollEvery: Duration(seconds: 1)))), auth: auth);
    expect(find.byType(QrView), findsOneWidget);
    expect(find.text('K7Q2-M4XB'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(auth.lastTokenHash, 'jeton-unique');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('télévision : accès public, directs ouverts sans aucun compte', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    polls = 0;
    tvGuest = true;
    addTearDown(() => tvGuest = false);
    final auth = FakeAuth();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: SingleChildScrollView(child: TvLoginPanel(pollEvery: Duration(seconds: 1))))),
      GoRoute(path: '/directs', builder: (_, _) => const SizedBox(key: Key('directs'))),
    ]);
    addTearDown(router.dispose);
    await _show(tester, const SizedBox(), auth: auth, router: router);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('directs')), findsOneWidget);
    expect(auth.signedIn, isFalse);
  });

  testWidgets('télévision Android (960 × 540 points) : reconnue, QR, code et bouton visibles sans défiler', (tester) async {
    isTelevision = true;
    DeviceCaps.debugOverride = null; // vraie détection
    addTearDown(() {
      isTelevision = false;
      DeviceCaps.debugOverride = DeviceCaps.phone;
    });
    polls = -1000;
    await _show(tester, Scaffold(appBar: AppBar(), body: const LoginView()), auth: FakeAuth(), size: const Size(960, 540));
    expect(DeviceCaps.of(tester.element(find.byType(LoginView))).form, DeviceForm.tv);
    for (final f in [find.byType(QrView), find.byKey(const Key('tvl-code')), find.byKey(const Key('tvl-new'))]) {
      final r = tester.getRect(f);
      expect(r.top >= 0 && r.bottom <= 540, isTrue, reason: '$f $r');
    }
    expect(Focus.of(tester.element(find.text('Nouveau code'))).hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('télévision : service occupé, message puis nouveau code tout seul', (tester) async {
    polls = -1000;
    startStatus = 429;
    addTearDown(() => startStatus = 200);
    await _show(tester, const Scaffold(body: SingleChildScrollView(child: TvLoginPanel())), auth: FakeAuth());
    expect(find.byKey(const Key('tvl-problem')), findsOneWidget);
    startStatus = 200;
    await tester.pump(const Duration(minutes: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('K7Q2-M4XB'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('téléphone : appareil et lieu montrés, puis la télévision est confirmée', (tester) async {
    final calls = await _show(tester, const TvApproveScreen(code: 'k7q2-m4xb'));
    await tester.tap(find.byKey(const Key('tva-check')));
    await tester.pumpAndSettle();
    expect(find.text('Appareil : Télévision Hisense'), findsOneWidget);
    expect(find.text('Lieu approximatif : Cotonou, BJ'), findsOneWidget);
    expect(find.byKey(const Key('tva-far')), findsNothing);
    expect(calls.where((c) => c.$1 == 'tvLoginApprove'), isEmpty);
    await tester.tap(find.byKey(const Key('tva-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('a•••@exemple.bj'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tva-approve')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'tvLoginApprove'), isEmpty, reason: 'sans code unique, rien ne part');
    await tester.enterText(find.byKey(const Key('tva-confirm')), '123456');
    await tester.pump();
    await tester.tap(find.byKey(const Key('tva-approve')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'tvLoginApprove').single.$2, {'code': 'K7Q2M4XB', 'confirm': '123456'});
    expect(find.byKey(const Key('tva-done')), findsOneWidget);
  });

  testWidgets('téléphone : autre pays, avertissement ; confirmer le dit au serveur, refuser annule', (tester) async {
    far = true;
    addTearDown(() => far = false);
    for (final (key, fn, body) in [
      ('tva-approve', 'tvLoginApprove', {'code': 'K7Q2M4XB', 'confirm': '123456', 'far': true}),
      ('tva-refuse', 'tvLoginRefuse', {'code': 'K7Q2M4XB'}),
    ]) {
      final calls = await _show(tester, TvApproveScreen(key: Key(fn), code: 'K7Q2M4XB'));
      await tester.tap(find.byKey(const Key('tva-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tva-far')), findsOneWidget);
      if (key == 'tva-approve') {
        await tester.tap(find.byKey(const Key('tva-send')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('tva-confirm')), '123456');
        await tester.pump();
      }
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(calls.last.$1, fn);
      expect(calls.last.$2, body);
    }
    expect(find.byKey(const Key('tva-refused')), findsOneWidget);
  });

  testWidgets('téléphone sans compte : le QR scanné ouvre seulement l\'accès public', (tester) async {
    final calls = await _show(tester, const TvApproveScreen(code: 'K7Q2M4XB'), auth: FakeAuth());
    await tester.tap(find.byKey(const Key('tva-guest')));
    await tester.pumpAndSettle();
    expect(calls.single.$1, 'tvGuestApprove');
    expect(find.byKey(const Key('tva-guest-done')), findsOneWidget);
  });

  test('télévision déconnectée par le serveur : le compte est oublié, une seule fois', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    var state = 'active';
    var out = 0;
    final seen = <http.Request>[];
    final api = Api(base: 'https://exemple.test', client: MockClient((req) async {
      seen.add(req);
      return _raw({'state': state});
    }));
    await TvPresence.instance.start(api, () async => out++);
    expect(seen, isEmpty, reason: 'pas encore connectée');
    await TvPresence.instance.enroll(_id, _secret);
    expect(seen.single.url.path, '/api/tv/v1/pulse');
    expect(seen.single.headers['user-agent'], startsWith('CORABEILLE-App/'));
    expect(out, 0);
    state = 'ended';
    await TvPresence.instance.tick();
    await TvPresence.instance.tick();
    expect((out, seen.length), (1, 2));
  });
}
