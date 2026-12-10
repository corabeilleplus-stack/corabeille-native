// Ressources de l'appareil (propriétaire, 10/12/2026) : chaque écran ne montre que ce que
// l'appareil sait faire (lib/core/capabilities.dart).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/device.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/scanner_screen.dart';
import 'package:corabeille/screens/staff_studio.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, TextField;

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
            'obs_profile': 'economy',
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
  tearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);

  test('ressources par appareil', () {
    final phone = DeviceCaps.forDevice(DeviceForm.phone);
    expect((phone.cameraScan, phone.liveCamera, phone.liveScreenShare, phone.liveEncoder), (true, true, true, false));
    final pc = DeviceCaps.forDevice(DeviceForm.desktop);
    expect((pc.cameraScan, pc.keyboardScanner, pc.pairedPhoneScan, pc.externalCameraScan), (false, true, true, false));
    expect((pc.liveCamera, pc.liveEncoder, pc.takePhoto), (false, true, false));
    expect(DeviceCaps.forDevice(DeviceForm.desktop, mac: true).externalCameraScan, isTrue);
    final tv = DeviceCaps.forDevice(DeviceForm.tv);
    expect((tv.canScan, tv.liveStudio, tv.takePhoto), (false, false, false));
    expect(DeviceCaps.forDevice(DeviceForm.tablet).keyboardScanner, isTrue);
  });

  const stream = StudioStreamScreen(streamId: _id, stream: {'id': _id, 'title': 'Récolte', 'status': 'live'});

  testWidgets('direct sur téléphone : caméra de l\'appareil, pas de clés OBS', (tester) async {
    DeviceCaps.debugOverride = DeviceCaps.phone;
    await _show(tester, stream);
    expect(find.byKey(const Key('std-camera')), findsOneWidget);
    expect(find.byKey(const Key('std-keys')), findsNothing);
    expect(find.byKey(const Key('std-obs')), findsNothing);
    expect(find.byKey(const Key('std-out-add')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('direct sur ordinateur : OBS (clés et réglages), pas de bouton caméra', (tester) async {
    DeviceCaps.debugOverride = DeviceCaps.desktop;
    await _show(tester, stream);
    expect(find.byKey(const Key('std-camera')), findsNothing);
    expect(find.byKey(const Key('std-keys')), findsOneWidget);
    expect(find.byKey(const Key('std-obs')), findsOneWidget);
    expect(find.textContaining('854 × 480'), findsOneWidget);
    expect(find.byKey(const Key('std-out-add')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('scanner sur ordinateur : douchette, pas de caméra, le champ garde la main', (tester) async {
    DeviceCaps.debugOverride = DeviceCaps.desktop;
    await _show(tester, const ScannerScreen());
    expect(find.byKey(const Key('scan-desk-scanner')), findsOneWidget);
    expect(find.byKey(const Key('scan-external-camera')), findsNothing);
    expect(find.byTooltip('Lampe'), findsNothing);
    final field = tester.widget<TextField>(find.byKey(const Key('scan-manual')));
    expect(field.autofocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
