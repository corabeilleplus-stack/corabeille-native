// Espace producteur : quantité, retrait de la vente, colis prêt, remise avec code, messages ;
// « Mes tâches » : changer l'état d'une tâche.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/media_upload.dart';
import 'dart:typed_data' show Uint8List;
import 'package:corabeille/screens/my_tasks.dart';
import 'package:corabeille/screens/producer_space.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show TabBar, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: _json,
);
const _pk = '11111111-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.method == 'PUT') return http.Response('{}', 200);
      calls.add((
        name,
        req.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(req.body) as Map<String, dynamic>,
      ));
      switch (name) {
        case 'producerHome':
          return _ok({
            'settings': {
              'enabled': true,
              'commission': {'ruche': 20},
              'statement_days': 7,
            },
            'profile': {'status': 'approved'},
            'products': [
              {
                'product_id': 'p1',
                'status': 'approved',
                'category': 'ruche',
                'stock_location': 'producteur',
                'product': {
                  'name': 'Miel de karité',
                  'price_xof': 5000,
                  'stock': 4,
                },
              },
            ],
            'pickups': [
              {
                'id': _pk,
                'status': 'to_prepare',
                'created_at': '2026-12-09T08:00:00Z',
                'items': [
                  {'product_id': 'p1', 'name': 'Miel de karité', 'qty': 2},
                ],
              },
            ],
            'sales': [],
            'statements': [
              {
                'id': 's1',
                'code': 'REL-1',
                'net_xof': 8000,
                'status': 'issued',
                'issued_at': '2026-12-01T00:00:00Z',
                'lines_count': 2,
              },
            ],
            'moves': [],
          });
        case 'producerConfirmCollection':
          return _ok({'ok': true});
        case 'producerPickupHandover':
          return _ok({'code': '482913'});
        case 'producerChatUpload':
          return _ok({'path': 'p1/abc.jpg', 'token': 'jeton', 'bucket': 'producer-chat'});
        case 'producerThread':
          return _ok({'ready': true, 'messages': [], 'announcements': []});
        case 'myTasks':
          return _ok([
            {
              'id': 't1',
              'title': 'Vérifier les relevés',
              'status': 'pending',
              'priority': 'normal',
              'description': 'Relevés de novembre',
            },
            {
              'id': 'order:o1',
              'title': 'Commande CMD-9',
              'status': 'confirmed',
              'priority': 'high',
              'url': '/admin/commandes?q=CMD-9',
            },
          ]);
      }
      return _ok({'ok': true});
    }),
  );
  await tester.pumpWidget(
    AppScope(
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
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('part du producteur : prix moins la commission de la catégorie', () {
    final r = producerShare(5000, 'ruche', {'ruche': 20});
    expect(r.net, 4000);
    expect(r.fee, 1000);
  });

  testWidgets('produits : quantité disponible puis retrait confirmé', (
    tester,
  ) async {
    final calls = await _show(tester, const ProducerSpace(poll: false));
    expect(find.text('Relevés à payer'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Produits')));
    await tester.pumpAndSettle();
    expect(find.textContaining('vous recevez'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pr-qty-p1')), '9');
    await tester.tap(find.byKey(const Key('pr-qty-save-p1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerSetAvailable').single.$2, {
      'product_id': 'p1',
      'qty': 9,
    });
    await tester.tap(find.byKey(const Key('pr-withdraw-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-withdraw-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerWithdrawProduct').single.$2, {
      'product_id': 'p1',
    });
  });

  testWidgets('retraits : colis prêt, puis remise avec le code du livreur', (
    tester,
  ) async {
    final calls = await _show(tester, const ProducerSpace(poll: false));
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Retraits')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-ready-$_pk')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerMarkReady').single.$2, {
      'pickup_id': _pk,
    });
    await tester.enterText(find.byKey(const Key('pr-code-$_pk')), '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-handover-$_pk')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerConfirmCollection').single.$2, {
      'pickup_id': _pk,
      'code': '123456',
    });
    expect(find.text('482913'), findsOneWidget);
  });

  testWidgets('messages : écrire à l\'équipe', (tester) async {
    final calls = await _show(tester, const ProducerSpace(poll: false));
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Messages')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('pr-msg-input')),
      'Bonjour, colis prêt demain.',
    );
    await tester.tap(find.byKey(const Key('pr-msg-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerMessagePost').single.$2, {
      'body': 'Bonjour, colis prêt demain.',
      'files': [],
    });
  });

  testWidgets('messages : envoyer une photo à l\'équipe', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(900, 4)), 'miel.jpg', 'image/jpeg');
    addTearDown(() => debugPickMedia = null);
    final calls = await _show(tester, const ProducerSpace(poll: false));
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Messages')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-attach')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerChatUpload').single.$2, {'type': 'image/jpeg', 'size': 900});
    expect(calls.where((c) => c.$1 == 'producerMessagePost').single.$2, {
      'body': '',
      'files': ['p1/abc.jpg'],
    });
  });

  testWidgets('mes tâches : passer une tâche « en cours »', (tester) async {
    final calls = await _show(tester, const MyTasksScreen());
    expect(find.text('Relevés de novembre'), findsOneWidget);
    expect(find.byKey(const Key('task-open-order:o1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('task-t1-in_progress')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'updateAssignedTask').single.$2, {
      'id': 't1',
      'status': 'in_progress',
    });
  });
}
