// Direct avec la caméra de l'appareil (lib/core/live_publisher.dart) : moteur simulé.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/live_publisher.dart';
import 'package:corabeille/screens/live_camera_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget, Container;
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
        case 'studioIngest':
          return _ok({'rtmps_url': 'rtmps://live.cloudflare.com:443/live/', 'rtmps_key': 'cle-secrete'});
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

class FakePublisher extends LivePublisher {
  final log = <String>[];
  @override
  String get engine => 'essai';
  @override
  Future<void> prepare(LiveQuality quality, String server, String key) async {
    log.add('prepare ${rtmpsTarget(server, key)} ${quality.height}');
    state.value = LiveState.ready;
  }

  @override
  Widget preview() => Container();
  @override
  Future<void> start() async {
    log.add('start');
    state.value = LiveState.live;
  }

  @override
  Future<void> stop() async {
    log.add('stop');
    state.value = LiveState.ready;
  }

  @override
  Future<void> switchCamera() async => log.add('switch');
  @override
  Future<void> setMuted(bool value) async {
    log.add('muted $value');
    muted.value = value;
  }

  @override
  Future<void> dispose() async => log.add('dispose');
}

void main() {
  test('adresse d\'envoi et qualité', () {
    expect(rtmpsTarget('rtmps://live.cloudflare.com:443/live/', 'k'), 'rtmps://live.cloudflare.com:443/live/k');
    expect(rtmpsTarget('rtmps://x/live', 'k'), 'rtmps://x/live/k');
    expect(rtmpsTarget('', 'k'), '');
    expect(LiveQuality.of('hd').height, 1080);
    expect(LiveQuality.of('economy').height, 480);
    expect(LiveQuality.of('?').height, 720);
  });

  testWidgets('lancer, changer de caméra, couper le micro, arrêter', (tester) async {
    final fake = FakePublisher();
    LivePublisher.debugFactory = () => fake;
    addTearDown(() => LivePublisher.debugFactory = null);
    final calls = await _show(tester, const LiveCameraScreen(streamId: _id, profile: 'economy', askPermissions: false));
    expect(calls.where((c) => c.$1 == 'studioIngest').single.$2, {'id': _id});
    expect(fake.log.first, 'prepare rtmps://live.cloudflare.com:443/live/cle-secrete 480');
    expect(find.textContaining('cle-secrete'), findsNothing); // la clé n'est jamais affichée
    await tester.tap(find.byKey(const Key('lc-go')));
    await tester.pumpAndSettle();
    expect(find.text('EN DIRECT'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lc-switch')));
    await tester.tap(find.byKey(const Key('lc-mute')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lc-go')));
    await tester.pumpAndSettle();
    expect(fake.log.sublist(1), ['start', 'switch', 'muted true', 'stop']);
    await tester.pumpWidget(const SizedBox());
    expect(fake.log.last, 'dispose');
  });

  testWidgets('aucun moteur sur l\'appareil : la page caméra du site en secours', (tester) async {
    LivePublisher.debugFactory = () => throw StateError('aucun');
    addTearDown(() => LivePublisher.debugFactory = null);
    await _show(tester, const LiveCameraScreen(streamId: _id, askPermissions: false));
    expect(find.byKey(const Key('lc-site')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
