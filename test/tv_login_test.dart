// Connexion d'une télévision par QR ou code (lib/screens/tv_login.dart).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/ui/qr_view.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/tv_login.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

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
final tvAuth = FakeAuth();

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {FakeAuth? auth}) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.url.path == '/api/tv/v1/start') {
        return _raw({'login_id': _id, 'device_secret': _secret, 'user_code': 'K7Q2M4XB', 'display_code': 'K7Q2-M4XB', 'verify_url': 'https://corabeille.com/tv?code=K7Q2M4XB', 'interval': 1});
      }
      if (req.url.path == '/api/tv/v1/poll') {
        polls++;
        return _raw(polls < 2 ? {'state': 'pending'} : {'state': 'approved', 'token_hash': 'jeton-unique'});
      }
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

  testWidgets('téléphone : le code de la télévision est confirmé', (tester) async {
    final calls = await _show(tester, const TvApproveScreen(code: 'k7q2-m4xb'));
    await tester.tap(find.byKey(const Key('tva-approve')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'tvLoginApprove').single.$2, {'code': 'K7Q2M4XB'});
    expect(find.byKey(const Key('tva-done')), findsOneWidget);
  });
}
