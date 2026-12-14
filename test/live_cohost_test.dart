// Directs de présentation des producteurs : invitation à co-animer acceptée, producteur présenté,
// demande de participation ; côté producteur, invitation au programme acceptée et filières.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/live_stage_screen.dart';
import 'package:corabeille/screens/lives_screen.dart';
import 'package:corabeille/screens/producer_lives.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SingleChildScrollView, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';
const _prog = '22222222-2222-4333-8444-555555555555';
Map<String, dynamic> _feed = {};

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
        case 'directWatch':
          return _ok({
            'stream': {'id': _id, 'title': 'Miels du Borgou', 'status': 'scheduled', 'scheduled_at': '2026-12-20T17:00:00Z', 'join_mode': 'request'},
            'can_watch': true,
            'player': {},
          });
        case 'liveFeed':
          return _ok(_feed);
        case 'myPrograms':
          return _ok({
            'ready': true,
            'items': [
              {
                'program_id': _prog,
                'status': 'pending',
                'program': {'title': 'Semaine du miel', 'status': 'published', 'category_label': 'Apiculture'},
                'passes': [
                  {'stream_id': _id, 'title': 'Miels du Borgou', 'status': 'scheduled', 'starts_at': '2026-12-20T17:20:00Z', 'minutes': 15, 'share_url': 'https://corabeille.com/directs/$_id'},
                ],
              },
            ],
          });
        case 'producerBranches':
          return _ok({
            'ready': true,
            'categories': ['apiculture'],
            'selected': [],
            'branches': [
              {'id': 'b1', 'category': 'apiculture', 'label': 'Miel de karité'},
              {'id': 'b2', 'category': 'maraichage', 'label': 'Tomate'},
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
  testWidgets('invitation à co-animer acceptée, producteur présenté', (tester) async {
    _feed = {
      'ready': true,
      'join_mode': 'request',
      'comments': [],
      'buttons': [],
      'me': [
        {'id': 'p1', 'role': 'cohost', 'origin': 'invitation', 'status': 'pending', 'message': 'Venez présenter votre miel'},
      ],
      'current_producer': {
        'name': 'Rachidi',
        'farm': 'Rucher de Nikki',
        'products': [
          {'id': 'prod1', 'name': 'Miel de karité 500 g', 'price_xof': 3500, 'image': null},
        ],
      },
    };
    final calls = await _show(tester, const LiveWatchScreen(id: _id));
    expect(find.text('Vous êtes invité à co-animer.'), findsOneWidget);
    expect(find.text('Rachidi'), findsOneWidget);
    expect(find.text('Miel de karité 500 g'), findsOneWidget);
    await tester.tap(find.byKey(const Key('li-accept')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'liveInvitationRespond').single.$2, {'participant_id': 'p1', 'decision': 'accept'});
  });

  testWidgets('demander à participer', (tester) async {
    _feed = {'ready': true, 'join_mode': 'request', 'comments': [], 'buttons': [], 'me': []};
    final calls = await _show(tester, const LiveWatchScreen(id: _id));
    await tester.tap(find.byKey(const Key('li-ask')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'liveJoinRequest').single.$2, {'id': _id, 'role': 'guest'});
  });

  testWidgets('producteur : invitation au programme acceptée, passage prévu', (tester) async {
    final calls = await _show(tester, const Scaffold(body: SingleChildScrollView(child: ProducerLivesSection())));
    expect(find.text('Semaine du miel'), findsOneWidget);
    expect(find.textContaining('Votre passage'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pl-accept-$_prog')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'programRespond').single.$2, {'program_id': _prog, 'accept': true});
  });

  testWidgets('producteur : filières de ses catégories seulement', (tester) async {
    final calls = await _show(tester, const ProducerBranchesScreen());
    expect(find.text('Tomate'), findsNothing);
    await tester.tap(find.byKey(const Key('pl-branch-b1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pl-branches-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerBranchesSave').single.$2, {
      'branches': ['b1'],
    });
  });

  testWidgets('co-animateur accepté : bouton du plateau ; plateau sur téléphone seulement', (tester) async {
    _feed = {
      'ready': true,
      'join_mode': 'request',
      'comments': [],
      'buttons': [],
      'me': [
        {'id': 'p1', 'role': 'cohost', 'origin': 'invitation', 'status': 'accepted'},
      ],
    };
    await _show(tester, const LiveWatchScreen(id: _id));
    expect(find.byKey(const Key('li-stage')), findsOneWidget);
    final calls = await _show(tester, const LiveStageScreen(streamId: _id));
    // Banc d'essai (ordinateur) : pas de module Daily, explication, aucun appel au serveur.
    expect(find.text("Le plateau se rejoint depuis un téléphone ou une tablette (caméra et micro)."), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'liveStageJoin'), isEmpty);
  });
}
