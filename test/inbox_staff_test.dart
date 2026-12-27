// Boîtes de réception : boîtes, réponse envoyée, note interne, statut traité ; lot 4a (27/12/2026) :
// réponse type, confier, catégorie, transfert, historique, compteurs.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/media_upload.dart';
import 'dart:typed_data' show Uint8List;
import 'package:corabeille/screens/staff_inbox.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.method == 'PUT') return http.Response('{}', 200, headers: _json);
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (extra.containsKey(name)) return _ok(extra[name]!);
      switch (name) {
        case 'inboxOverview':
          return _ok({
            'mailboxes': [
              {'id': _id, 'label': 'Contact', 'address': 'contact@corabeille.com', 'unread': 3},
            ],
          });
        case 'inboxReplyUploadSlot':
          return _ok({'path': 'pending/11111111-2222-4333-8444-555555555555.pdf', 'token': 'jeton'});
        case 'inboxMessage':
          return _ok({
            'message': {'id': _id, 'sender_name': 'Awa', 'sender_email': 'awa@exemple.bj', 'subject': 'Commande en retard', 'body': 'Bonjour', 'status': 'nouveau', 'attachments': []},
            'features': {'assign': true},
            'replies': [],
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
  testWidgets('boîtes ouvertes avec nouveaux messages', (tester) async {
    await _show(tester, const InboxScreen());
    expect(find.text('Contact'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('répondre, noter, marquer traité', (tester) async {
    final calls = await _show(tester, const InboxMessageScreen(id: _id));
    await tester.enterText(find.byKey(const Key('ib-body')), 'Votre colis part demain.');
    await tester.tap(find.byKey(const Key('ib-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Note interne').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ib-body')), 'Client prévenu par téléphone.');
    await tester.tap(find.byKey(const Key('ib-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ib-set-traite')));
    await tester.pumpAndSettle();
    final replies = calls.where((c) => c.$1 == 'inboxReply').map((c) => c.$2).toList();
    expect(replies, [
      {'message_id': _id, 'kind': 'reponse', 'body': 'Votre colis part demain.', 'attachments': []},
      {'message_id': _id, 'kind': 'note', 'body': 'Client prévenu par téléphone.', 'attachments': []},
    ]);
    expect(calls.where((c) => c.$1 == 'inboxSetStatus').single.$2, {'id': _id, 'status': 'traite'});
  });

  testWidgets('réponse avec un devis PDF joint', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(500, 3)), 'devis.pdf', 'application/pdf');
    addTearDown(() => debugPickMedia = null);
    final calls = await _show(tester, const InboxMessageScreen(id: _id));
    await tester.tap(find.byKey(const Key('ib-attach')));
    await tester.pumpAndSettle();
    expect(find.text('devis.pdf'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ib-body')), 'Voici le devis.');
    await tester.tap(find.byKey(const Key('ib-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'inboxReplyUploadSlot').single.$2,
        {'message_id': _id, 'name': 'devis.pdf', 'type': 'application/pdf', 'size': 500});
    expect(calls.where((c) => c.$1 == 'inboxReply').single.$2, {
      'message_id': _id,
      'kind': 'reponse',
      'body': 'Voici le devis.',
      'attachments': [
        {'path': 'pending/11111111-2222-4333-8444-555555555555.pdf', 'name': 'devis.pdf', 'type': 'application/pdf', 'size': 500},
      ],
    });
    expect(find.text('devis.pdf'), findsNothing);
  });

  group('lot 4a', () {
    const box2 = '33333333-2222-4333-8444-555555555555';
    const other = '44444444-2222-4333-8444-555555555555';
    const cat = '55555555-2222-4333-8444-555555555555';
    const person = '66666666-2222-4333-8444-555555555555';
    final rich = <String, Object>{
      'inboxMessage': {
        'message': {
          'id': _id, 'mailbox_id': _id, 'sender_name': 'Awa', 'sender_email': 'awa@exemple.bj', 'subject': 'Commande en retard',
          'body': 'Bonjour', 'status': 'nouveau', 'attachments': [], 'category_id': null, 'assigned_to': person,
        },
        'features': {'assign': true, 'templates': true},
        'mailbox': {'id': _id, 'label': 'Contact'},
        'replies': [
          {'id': 'r1', 'kind': 'transfert', 'body': 'Transférée de « Devis » vers « Contact » : mauvaise boîte', 'created_at': '2026-12-26T10:00:00Z'},
        ],
      },
      'inboxTemplates': [
        {'id': 't1', 'title': 'Délai de livraison', 'body': 'Merci {nom}, votre commande arrive sous 48 h.'},
      ],
      'inboxAssignees': [
        {'id': person, 'name': 'Koffi'},
      ],
      'inboxCategories': {
        'ready': true,
        'items': [
          {'id': cat, 'label': 'Livraison', 'active': true},
        ],
      },
      'mailboxChoices': [
        {'id': _id, 'label': 'Contact'},
        {'id': box2, 'label': 'Devis'},
      ],
      'inboxPersonHistory': [
        {'id': other, 'subject': 'Question sur le miel', 'status': 'traite', 'created_at': '2026-11-02T09:00:00Z', 'case_number': 'CB-0042'},
      ],
    };

    testWidgets('réponse type : formule d\'appel + texte avec le nom', (tester) async {
      await _show(tester, const InboxMessageScreen(id: _id), extra: rich);
      await tester.tap(find.byKey(const Key('ib-tpl')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Délai de livraison').last);
      await tester.pumpAndSettle();
      final body = (tester.widget(find.byKey(const Key('ib-body'))) as dynamic).controller.text as String;
      expect(body, 'Bonjour Awa,\n\nMerci Awa, votre commande arrive sous 48 h.');
    });

    testWidgets('confier à une personne, puis libérer', (tester) async {
      final calls = await _show(tester, const InboxMessageScreen(id: _id), extra: rich);
      await tester.tap(find.byKey(const Key('ib-delegate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ib-to-$person')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'inboxAssign').last.$2, {'message_id': _id, 'assignee': person});
      await tester.tap(find.byKey(const Key('ib-delegate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ib-release')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'inboxAssign').last.$2, {'message_id': _id, 'assignee': null});
    });

    testWidgets('catégorie choisie', (tester) async {
      final calls = await _show(tester, const InboxMessageScreen(id: _id), extra: rich);
      await tester.tap(find.byKey(const Key('ib-cat')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Livraison').last);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'inboxSetCategory').last.$2, {'message_id': _id, 'category_id': cat});
    });

    testWidgets('transfert : boîte de destination (sans la boîte actuelle) et note obligatoire', (tester) async {
      final calls = await _show(tester, const InboxMessageScreen(id: _id), extra: rich);
      expect(find.textContaining('mauvaise boîte'), findsOneWidget);
      expect(find.textContaining('Transfert ·'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ib-transfer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ib-tr-to')));
      await tester.pumpAndSettle();
      expect(find.text('Contact').hitTestable(), findsNothing);
      await tester.tap(find.text('Devis').last);
      await tester.pumpAndSettle();
      final send = find.byKey(const Key('ib-tr-send'));
      expect((tester.widget(send) as dynamic).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('ib-tr-note')), 'Demande de prix');
      await tester.pumpAndSettle();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'inboxTransfer').single.$2, {'message_id': _id, 'mailbox_id': box2, 'note': 'Demande de prix'});
    });

    testWidgets('historique de la personne', (tester) async {
      await _show(tester, const InboxMessageScreen(id: _id), extra: rich);
      expect(find.byKey(const Key('ib-hist-$other')), findsOneWidget);
      expect(find.textContaining('CB-0042'), findsOneWidget);
    });

    testWidgets('options éteintes : pas de réponse type, pas de « Confier à »', (tester) async {
      await _show(tester, const InboxMessageScreen(id: _id));
      expect(find.byKey(const Key('ib-tpl')), findsNothing);
      expect(find.byKey(const Key('ib-delegate')), findsNothing);
      expect(find.byKey(const Key('ib-cat')), findsNothing);
      expect(find.byKey(const Key('ib-transfer')), findsNothing);
    });

    testWidgets('compteurs de la boîte', (tester) async {
      await _show(tester, const InboxBoxScreen(boxId: _id, title: 'Contact'), extra: {
        'inboxMessages': {'items': []},
        'inboxBoxCounts': {'nouveau': 2, 'en_cours': 1, 'traite': 5, 'en_retard': 1, 'response_hours': 24},
      });
      expect(find.text('2 nouveaux · 1 en cours · 1 en retard · Réponse attendue sous 24 h'), findsOneWidget);
    });
  });
}
