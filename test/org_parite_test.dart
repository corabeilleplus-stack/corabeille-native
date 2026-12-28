// Parité de l'espace organisation (28/12/2026) : jour de l'événement (changer, annuler une séance),
// décision sur une candidature, places offertes sur une formation ou un événement de CORABEILLE.
// Modification sur tablette ou ordinateur seulement, comme le site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/org_editor.dart';
import 'package:corabeille/screens/org_space.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _prog = '11111111-2222-4333-8444-555555555555';
const _s1 = '22222222-2222-4333-8444-555555555555';
const _s2 = '33333333-2222-4333-8444-555555555555';

Map<String, dynamic> _program() => {
      'id': _prog, 'title': 'Journée du miel', 'status': 'published', 'source': 'own',
      'sessions': [
        {'id': _s1, 'title': 'Matinée', 'mode': 'onsite', 'place_label': 'Bohicon', 'starts_at': '2099-02-10T08:00:00Z', 'ends_at': '2099-02-10T11:00:00Z'},
        {'id': _s2, 'title': 'Après-midi', 'mode': 'online', 'starts_at': '2099-02-10T13:00:00Z', 'ends_at': '2099-02-10T16:00:00Z'},
      ],
    };

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {bool desktop = true, Map<String, Object?> data = const {}}) async {
  tester.view.physicalSize = desktop ? const Size(1280, 2400) : const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  DeviceCaps.debugOverride = desktop ? DeviceCaps.desktop : DeviceCaps.phone;
  addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return _ok(data[name] ?? {'participants': 0, 'updates': [], 'live': []});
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
  testWidgets('téléphone : séances en lecture seule', (tester) async {
    await _show(tester, OrgLiveScreen(program: _program()), desktop: false);
    expect(find.byKey(const Key('ol-change-$_s1')), findsNothing);
    expect(find.textContaining('sur tablette ou ordinateur'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('ordinateur : changer une séance prévient les inscrits', (tester) async {
    final calls = await _show(tester, OrgLiveScreen(program: _program()), data: {
      'orgSessionChange': {'after': {'place_label': 'Abomey'}, 'told': 12},
    });
    await tester.tap(find.byKey(const Key('ol-change-$_s1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ol-ch-place')), 'Abomey');
    await tester.tap(find.byKey(const Key('ol-ch-postpone')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ol-ch-save')));
    await tester.pumpAndSettle();
    final sent = calls.firstWhere((c) => c.$1 == 'orgSessionChange').$2;
    expect(sent['session_id'], _s1);
    expect(sent['place_label'], 'Abomey');
    expect(sent['postpone'], true);
    expect(sent['starts_at'], '2099-02-10T09:00:00+01:00');
    expect(find.byKey(const Key('ol-change-$_s1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('annuler une séance : motif exigé, confirmation, séance barrée', (tester) async {
    final calls = await _show(tester, OrgLiveScreen(program: _program()), data: {
      'orgSessionCancel': {'refunds': 3, 'told': 12},
    });
    await tester.tap(find.byKey(const Key('ol-cancel-$_s2')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ol-cancel-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ol-cancel-reason')), 'Orage annoncé');
    await tester.pump();
    await tester.tap(find.byKey(const Key('ol-cancel-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ox-confirm')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'orgSessionCancel').$2, {'session_id': _s2, 'reason': 'Orage annoncé'});
    // Plus qu'une séance active : elle ne s'annule plus ici (c'est l'événement qu'on annule).
    expect(find.byKey(const Key('ol-cancel-$_s1')), findsNothing);
    expect(find.byKey(const Key('ol-change-$_s2')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('places offertes : choix de la formation, envoi pour validation', (tester) async {
    final calls = await _show(tester, const OrgSponsorCreateScreen(partner: {'id': 'org-1', 'invoice_allowed': false}), data: {
      'orgCorabeilleTargets': {
        'formations': [{'id': 'f1', 'title': 'Apiculture moderne', 'price_xof': 25000}],
        'events': [],
      },
      'orgProgramSave': {'id': _prog},
      'orgProgramSubmit': {'auto': null},
    });
    expect(tester.widget<FilledButton>(find.byKey(const Key('osp-submit'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('osp-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Apiculture moderne').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('osp-seats')), '4');
    await tester.enterText(find.byKey(const Key('osp-title')), 'Bourses jeunes apiculteurs');
    await tester.pump();
    expect(find.textContaining('pour 4 places'), findsOneWidget);
    await tester.tap(find.byKey(const Key('osp-submit')));
    await tester.pumpAndSettle();
    final save = calls.firstWhere((c) => c.$1 == 'orgProgramSave').$2;
    expect(save['source'], 'corabeille');
    expect(save['formation_id'], 'f1');
    expect(save['seats'], 4);
    expect(save['collect_fields'], ['full_name', 'city']);
    expect(calls.any((c) => c.$1 == 'orgProgramSubmit' && c.$2['id'] == _prog), isTrue);
  });
}
