// Studio, suite : programmes (publier, ordre de passage), modification d'un direct sans perdre
// ses liens, boutons, invitations, présence avec motif.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/live_sync.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_studio.dart';
import 'package:corabeille/screens/studio_more.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _p = '11111111-2222-4333-8444-555555555555';
const _st = '22222222-2222-4333-8444-555555555555';
const _u1 = '33333333-2222-4333-8444-555555555555';
const _u2 = '44444444-2222-4333-8444-555555555555';
const _f = '55555555-2222-4333-8444-555555555555';

Map<String, dynamic> _board() => {
  'branches': [
    {'id': 'b1', 'category': 'ruche', 'label': 'Miel', 'active': true},
  ],
  'programs': [
    {
      'id': _p,
      'title': 'Semaine du miel',
      'category': 'ruche',
      'status': 'published',
      'starts_on': '2026-12-14',
      'ends_on': '2026-12-20',
      'slot_minutes': 10,
      'producers': [
        {'user_id': _u1, 'name': 'Rucher Adjo', 'status': 'accepted'},
        {'user_id': _u2, 'name': 'Miel Koffi', 'status': 'accepted'},
      ],
      'streams': [
        {'id': _st, 'title': 'Direct du lundi', 'status': 'scheduled', 'scheduled_at': '2026-12-14T17:00:00Z', 'slots': []},
      ],
    },
  ],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {Size size = const Size(900, 2400)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  LiveSync.instance.resetForTest();
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'programsBoard':
          return _ok(_board());
        case 'programPublish':
          return _ok({'invited': 12, 'announced': 40});
        case 'studioSync':
          return _ok({'id': _st});
        case 'studioComments':
          return _ok({'ready': true, 'comments': []});
        case 'studioBoard':
          return _ok({'configured': true, 'destinations': [], 'streams': []});
        case 'studioButtons':
          return _ok({'ready': true, 'buttons': []});
        case 'studioButtonTargets':
          return _ok({
            'products': [
              {'id': 'p1', 'label': 'Miel de karité 500 g', 'url': '/boutique/p1'},
            ],
            'formations': [],
            'evenements': [],
          });
        case 'studioParticipants':
          return _ok({
            'ready': true,
            'participants': [
              {'id': _u2, 'user_id': _u2, 'role': 'guest', 'origin': 'request', 'status': 'pending', 'full_name': 'Awa'},
            ],
          });
        case 'liveAttendance':
          return _ok({
            'ready': true,
            'status': 'ended',
            'duration': 3600,
            'presence_pct': 80,
            'people': [
              {'user_id': _u1, 'full_name': 'Koffi', 'seconds': 1200, 'present': false},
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
  tearDown(() => LiveSync.instance.resetForTest());

  testWidgets('programmes : publier, puis ordre de passage des producteurs qui ont accepté', (tester) async {
    final calls = await _show(tester, const StudioProgramsScreen());
    expect(find.text('Semaine du miel'), findsOneWidget);
    expect(find.textContaining('2 producteur(s) sur 2 ont accepté'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sp-program-$_p')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-sp-publish')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sp-confirm-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'programPublish').single.$2, {'id': _p});
    expect(find.textContaining('12 invitation(s)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sp-stream-$_st')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sp-slot-add-$_u2')));
    await tester.tap(find.byKey(const Key('sp-slot-add-$_u1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sp-slots-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'programSlotsSave').single.$2, {
      'stream_id': _st,
      'slots': [
        {'user_id': _u2, 'minutes': 10},
        {'user_id': _u1, 'minutes': 10},
      ],
    });
  });

  testWidgets('nouveau programme : période de 3 mois au plus vérifiée avant l\'envoi', (tester) async {
    final calls = await _show(tester, const StudioProgramsScreen());
    await tester.tap(find.byKey(const Key('sp-new-program')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('sp-p-title')), 'Fruits de saison');
    await tester.tap(find.byKey(const Key('sp-p-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 mois au plus'), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'programSave'), isEmpty);
  });

  testWidgets('un direct : modifier sans perdre ses liens, boutons, invitation acceptée, présence avec motif',
      (tester) async {
    final calls = await _show(
      tester,
      const StudioStreamScreen(streamId: _st, stream: {
        'id': _st,
        'title': 'Formation : récolte',
        'status': 'ended',
        'kind': 'formation',
        'visibility': 'registrants',
        'formation_id': _f,
        'session_id': 'sess',
        'cover_url': 'https://img.test/a.jpg',
        'program_id': _p,
        'replay_enabled': true,
        'presence_pct': 80,
      }),
      size: const Size(1200, 2600),
    );
    // Terminé : plus de modification, la rediffusion se coupe.
    expect(find.byKey(const Key('std-edit')), findsNothing);
    await tester.tap(find.byKey(const Key('std-replay')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'studioReplay').single.$2, {'id': _st, 'enabled': false});

    // Participation demandée : acceptée.
    await tester.tap(find.byKey(Key('sp-part-ok-$_u2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'studioParticipantDecide').single.$2, {'participant_id': _u2, 'decision': 'accept'});

    // Présence corrigée à la main : motif obligatoire.
    await tester.ensureVisible(find.byKey(Key('sp-att-mark-$_u1')));
    await tester.tap(find.byKey(Key('sp-att-mark-$_u1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sp-att-reason')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('sp-att-reason')), 'Connexion coupée, présent en salle');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sp-att-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'liveAttendanceMark').single.$2, {
      'id': _st,
      'user_id': _u1,
      'present': true,
      'reason': 'Connexion coupée, présent en salle',
    });

    // Bouton produit : choisi dans la liste, masqué tant qu'on ne le montre pas.
    await tester.tap(find.byKey(const Key('sp-btn-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sp-b-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Miel de karité 500 g').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sp-b-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'studioButtonSave').single.$2, {
      'id': _st,
      'kind': 'product',
      'ref_id': 'p1',
      'url': '/boutique/p1',
      'label': 'Miel de karité 500 g',
      'visible': false,
      'position': 0,
    });
  });

  testWidgets('modifier un direct programmé : formation, image et programme gardés', (tester) async {
    final calls = await _show(
      tester,
      const StudioStreamScreen(streamId: _st, stream: {
        'id': _st,
        'title': 'Formation : récolte',
        'status': 'scheduled',
        'kind': 'formation',
        'visibility': 'registrants',
        'formation_id': _f,
        'session_id': 'sess',
        'cover_url': 'https://img.test/a.jpg',
        'program_id': _p,
        'tags': ['miel'],
        'presence_pct': 80,
      }),
    );
    await tester.tap(find.byKey(const Key('std-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('sp-e-title')), 'Formation : la récolte du miel');
    await tester.ensureVisible(find.byKey(const Key('sp-e-save')));
    await tester.tap(find.byKey(const Key('sp-e-save')));
    await tester.pumpAndSettle();
    final sent = calls.where((c) => c.$1 == 'studioSave').single.$2;
    expect(sent['title'], 'Formation : la récolte du miel');
    expect(sent['formation_id'], _f);
    expect(sent['session_id'], 'sess');
    expect(sent['cover_url'], 'https://img.test/a.jpg');
    expect(sent['program_id'], _p);
    expect(sent['visibility'], 'registrants');
    expect(sent['tags'], ['miel']);
    expect(sent['presence_pct'], 80);
  });
}
