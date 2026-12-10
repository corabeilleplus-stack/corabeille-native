// Boîtes de réception : boîtes, réponse envoyée, note interne, statut traité.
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

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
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
}
