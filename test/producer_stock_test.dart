// Dépôts des producteurs : mouvement enregistré, contrôle qualité avec refus motivé, colis.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_producer_direct.dart';
import 'package:corabeille/screens/staff_producer_messages.dart';
import 'package:corabeille/screens/staff_producer_stock.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _p = '33333333-2222-4333-8444-555555555555';
const _m = '44444444-2222-4333-8444-555555555555';

final _board = <String, dynamic>{
  'scope': 'full',
  'settings': {'producer_unsold_days': 30},
  'profiles': [
    {'user_id': _p, 'display_name': 'Rachidi', 'status': 'verified', 'farm_name': 'Rucher de Nikki'},
  ],
  'products': [
    {'id': 'miel', 'name': 'Miel de karité', 'stock': 4},
  ],
  'links': [
    {'producer_id': _p, 'product_id': 'miel', 'status': 'approved', 'stock_location': 'depot'},
  ],
  'moves': [
    {
      'id': 'm0', 'code': 'DEP-0001', 'kind': 'deposit', 'producer_id': _p, 'created_at': '2026-09-01T10:00:00Z',
      'producer_move_lines': [
        {'product_id': 'miel', 'qty': 10},
      ],
    },
  ],
  'pickups': [
    {'id': 'k1', 'producer_id': _p, 'status': 'ready', 'code': '482913', 'code_attempts': 1, 'items': [
      {'product_id': 'miel', 'name': 'Miel de karité', 'qty': 2},
    ]},
  ],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'qualityPending':
          return _ok({
            'ready': true,
            'lines': [
              {'move_id': _m, 'product_id': 'miel', 'producer_id': _p, 'code': 'DEP-0002', 'qty': 6, 'created_at': '2026-12-13T10:00:00Z'},
            ],
          });
        case 'producerRecordMove':
          return _ok({'code': 'DEP-0003', 'units': 5});
        case 'directBoard':
          return _ok({
            'ready': true, 'can_review_proofs': true, 'can_review_analyses': true, 'can_plan': true, 'is_admin': true, 'me': 'moi',
            'proofs': [
              {'id': 'pr1', 'product_id': 'miel', 'producer_id': _p, 'photo_urls': [], 'lot_url': null},
            ],
            'analyses': [],
            'ratings': {},
            'spots': [
              {'id': 'sp1', 'producer_id': _p, 'planned_for': '2026-12-18', 'technician': 'moi'},
            ],
          });
        case 'producerInbox':
          return _ok({
            'ready': true,
            'can_announce': true,
            'threads': [
              {'producer_id': _p, 'unread': 2, 'last': {'body': 'Le miel est prêt', 'created_at': '2026-12-14T09:00:00Z'}},
            ],
          });
        case 'producerThread':
          return _ok({'messages': [
            {'body': 'Le miel est prêt', 'mine': false, 'created_at': '2026-12-14T09:00:00Z'},
          ]});
        case 'producerAnnounce':
          return _ok({'recipients': 7});
        case 'qualityCheck':
          return _ok({'accepted': 5, 'refused': 1, 'lot_code': 'LOT-77'});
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
  test('invendus anciens', () {
    expect(unsoldItems(_board, now: DateTime.utc(2026, 12, 14)).length, 1);
    expect(unsoldItems(_board, now: DateTime.utc(2026, 9, 10)), isEmpty);
  });

  testWidgets('dépôt enregistré avec quantité annoncée et reçue', (tester) async {
    final calls = await _show(tester, Scaffold(body: ProducerDepositsTab(board: _board, onChanged: () async {})));
    expect(find.byKey(const Key('pst-unsold')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pst-declared-miel')), '6');
    await tester.enterText(find.byKey(const Key('pst-qty-miel')), '5');
    await tester.tap(find.byKey(const Key('pst-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerRecordMove').single.$2, {
      'producer_id': _p,
      'kind': 'deposit',
      'lines': [
        {'product_id': 'miel', 'qty': 5, 'qty_declared': 6},
      ],
    });
  });

  testWidgets('contrôle qualité : refus motivé obligatoire', (tester) async {
    final calls = await _show(tester, Scaffold(body: ProducerDepositsTab(board: _board, onChanged: () async {})));
    await tester.enterText(find.byKey(const Key('pq-refused-miel')), '1');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('pq-save-miel')));
    expect(find.text('Valider (5 acceptés)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pq-save-miel')));
    await tester.pump();
    expect(calls.where((c) => c.$1 == 'qualityCheck'), isEmpty);
    await tester.enterText(find.byKey(const Key('pq-reason-miel')), 'Pot fêlé');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pq-save-miel')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'qualityCheck').single.$2, {
      'move_id': _m,
      'product_id': 'miel',
      'grid': {'aspect': 'ok', 'etiquetage': 'ok', 'emballage': 'ok'},
      'refused': 1,
      'reason': 'Pot fêlé',
    });
  });

  testWidgets('colis : code de remise', (tester) async {
    await _show(tester, Scaffold(body: ProducerPickupsTab(board: _board)));
    expect(find.text('482913'), findsOneWidget);
    expect(find.text('Essais de code erronés : 1'), findsOneWidget);
  });

  testWidgets('messages : fil d\'un producteur et annonce à tous', (tester) async {
    final calls = await _show(tester, Scaffold(body: ProducerInboxTab(board: _board)));
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pm-announce')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pm-title')), 'Collecte du mois');
    await tester.enterText(find.byKey(const Key('pm-body')), 'Passage le 20 décembre.');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pm-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerAnnounce').single.$2, {'title': 'Collecte du mois', 'body': 'Passage le 20 décembre.'});
    expect(find.text('Annonce envoyée à 7 producteurs.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pm-thread-$_p')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerThread').last.$2, {'producer_id': _p});
    await tester.enterText(find.byKey(const Key('pr-msg-input')), 'Merci, on passe demain.');
    await tester.tap(find.byKey(const Key('pr-msg-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerMessagePost').single.$2, {'producer_id': _p, 'body': 'Merci, on passe demain.', 'files': []});
  });

  testWidgets('vente directe : preuve refusée avec motif, visite surprise notée', (tester) async {
    final calls = await _show(tester, Scaffold(body: DirectChecksTab(board: _board)));
    await tester.tap(find.byKey(const Key('pdc-no-pr1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pdc-reject-reason')), 'Étiquette du lot illisible');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pdc-reject-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'directProofReview').single.$2, {'id': 'pr1', 'decision': 'rejected', 'note': 'Étiquette du lot illisible'});
    await tester.tap(find.byKey(const Key('pdc-record-sp1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pdc-spot-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'directSpotRecord').single.$2, {'id': 'sp1', 'result': 'favorable'});
  });
}
