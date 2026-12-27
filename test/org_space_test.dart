// Lots N2 et N3 (25/12/2026) : Mon organisation (inscription avec pièces), invitation d'ambassadeur,
// jour de l'événement (partage de position, annonces), liens corabeille.com reconnus.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/media_upload.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/screens/org_space.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, FilledButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
final _token = 'A' * 43;
const _prog = '11111111-2222-4333-8444-555555555555';
const _sess = '22222222-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home,
    {List<Map<String, dynamic>> partners = const [], String state = 'open', bool signedIn = true}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path.contains('/storage/')) return http.Response('{}', 200, headers: _json);
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgSpace' => _ok({'partners': partners, 'plans': []}),
        'orgDocUpload' => _ok({'bucket': 'partner-docs', 'path': 'u1/abc.pdf', 'token': 'tok', 'ref': 'partner-docs/u1/abc.pdf'}),
        'orgRegister' => _ok({'id': 'org-9', 'org_status': 'pending'}),
        'orgInvitePeek' => _ok({'org_name': 'Mairie de Bohicon', 'state': state}),
        'orgInviteAccept' => _ok({'org_tier': 'ambassador'}),
        'orgLiveBoard' => _ok({'live': [], 'updates': [{'id': 'u1', 'kind': 'notice', 'text': 'Bus à 8 h', 'created_at': '2027-02-10T07:00:00Z'}], 'participants': 12}),
        'orgSessionNotice' => _ok({'told': 12}),
        _ => _ok(true),
      };
    }),
  );
  await tester.pumpWidget(AppScope(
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
  ));
  await tester.pumpAndSettle();
  return calls;
}

Map<String, dynamic> _program({required DateTime start}) => {
  'id': _prog, 'title': 'Journée du miel', 'status': 'published', 'source': 'own',
  'sessions': [
    {'id': _sess, 'title': 'Matinée', 'mode': 'onsite', 'starts_at': start.toIso8601String(), 'ends_at': start.add(const Duration(hours: 3)).toIso8601String()},
  ],
};

void main() {
  testWidgets('sans organisation : inscription avec une pièce obligatoire', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(500, 1)), 'ifu.pdf', 'application/pdf');
    addTearDown(() => debugPickMedia = null);
    final calls = await _show(tester, const OrgSpaceScreen());
    await tester.enterText(find.byKey(const Key('os-f-name')), 'Ruche Verte SARL');
    await tester.enterText(find.byKey(const Key('os-f-ifu')), '3202600000000');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('os-send'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('os-doc')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgDocUpload').single.$2, {'ext': 'pdf', 'size': 500});
    await tester.ensureVisible(find.byKey(const Key('os-send')));
    await tester.tap(find.byKey(const Key('os-send')));
    await tester.pumpAndSettle();
    final r = calls.where((c) => c.$1 == 'orgRegister').single.$2;
    expect(r['name'], 'Ruche Verte SARL');
    expect(r['legal_ids'], {'ifu': '3202600000000'});
    expect(r['documents'], ['partner-docs/u1/abc.pdf']);
  });

  testWidgets('avec organisation : fiche et événements publiés pour le jour J', (tester) async {
    await _show(tester, const OrgSpaceScreen(), partners: [
      {'id': 'org-1', 'name': 'Ruche Verte SARL', 'org_status': 'approved', 'org_tier': 'ambassador', 'my_role': 'owner',
        'programs': [_program(start: DateTime.now().add(const Duration(days: 3))), {'id': 'p2', 'title': 'Brouillon', 'status': 'draft', 'sessions': []}]},
    ]);
    expect(find.byKey(const Key('os-partner-org-1')), findsOneWidget);
    expect(find.byKey(const Key('os-prog-$_prog')), findsOneWidget);
    expect(find.byKey(const Key('os-prog-p2')), findsNothing);
    expect(find.text('Ambassadrice'), findsOneWidget);
  });

  testWidgets('invitation : accepter pour une organisation déjà dirigée', (tester) async {
    final calls = await _show(tester, OrgInvitationScreen(token: _token), partners: [
      {'id': 'org-1', 'name': 'Mairie de Bohicon', 'org_status': 'approved', 'my_role': 'owner', 'programs': []},
    ]);
    expect(find.text('Pour Mairie de Bohicon'), findsOneWidget);
    await tester.tap(find.byKey(const Key('oi-accept-org-1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgInviteAccept').single.$2, {'token': _token, 'partner_id': 'org-1'});
    expect(find.byKey(const Key('oi-done')), findsOneWidget);
  });

  testWidgets('invitation expirée : message, aucune action', (tester) async {
    await _show(tester, OrgInvitationScreen(token: _token), state: 'expired');
    expect(find.byKey(const Key('oi-state')), findsOneWidget);
    expect(find.byKey(const Key('os-send')), findsNothing);
  });

  testWidgets('jour J : partage de la position pendant la fenêtre, annonce à tous', (tester) async {
    orgCurrentPosition = () async => Position(latitude: 6.36, longitude: 2.45, timestamp: DateTime(2027), accuracy: 9, altitude: 0,
        altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0);
    final before = orgCurrentPosition;
    addTearDown(() => orgCurrentPosition = before);
    final calls = await _show(tester, OrgLiveScreen(program: _program(start: DateTime.now().add(const Duration(hours: 1)))));
    await tester.tap(find.byKey(const Key('ol-share-$_sess')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls.where((c) => c.$1 == 'orgLivePosition').first.$2, {'session_id': _sess, 'lat': 6.36, 'lng': 2.45, 'accuracy': 9});
    await tester.tap(find.byKey(const Key('ol-stop-$_sess')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls.where((c) => c.$1 == 'orgLiveStop').single.$2, {'session_id': _sess});
    await tester.enterText(find.byKey(const Key('ol-text')), 'Rendez-vous devant la mairie');
    await tester.pump();
    await tester.tap(find.byKey(const Key('ol-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgSessionNotice').single.$2, {'program_id': _prog, 'session_id': null, 'text': 'Rendez-vous devant la mairie'});
  });

  testWidgets('jour J : hors fenêtre, pas de partage', (tester) async {
    await _show(tester, OrgLiveScreen(program: _program(start: DateTime.now().add(const Duration(days: 2)))));
    expect(find.byKey(const Key('ol-share-$_sess')), findsNothing);
    expect(find.text('Bus à 8 h'), findsOneWidget);
  });

  test('liens corabeille.com reconnus par l\'application', () {
    expect(understandScan('https://corabeille.com/organisation/invitation/$_token').value, '/organisation/invitation/$_token');
    expect(understandScan('https://corabeille.com/e/journee-miel').value, '/e/journee-miel');
    // Lien court (27/12/2026) : <adresse>.corabeille.com → page de l'événement ; mots réservés et faux hôtes ignorés.
    expect(understandScan('https://journee-miel.corabeille.com').value, '/e/journee-miel');
    expect(understandScan('https://Journee-Miel.corabeille.com/x?utm_source=share').value, '/e/journee-miel');
    expect(understandScan('https://miel.corabeille.com/').value, isNot('/e/miel'));
    expect(understandScan('https://gestion.corabeille.com/').value, isNot('/e/gestion'));
    expect(understandScan('https://a.b.corabeille.com/').value, isNot(startsWith('/e/')));
    expect(understandScan('https://journee.corabeille.com.evil.net/').value, isNot(startsWith('/e/')));
    expect(understandScan('https://corabeille.com/places-offertes/$_prog').value, '/places-offertes/$_prog');
    expect(understandScan('https://corabeille.com/mon-inscription/$_prog').value, '/mon-inscription/$_prog');
    expect(understandScan('https://corabeille.com/membre/organisation').value, '/organisation');
  });
}
