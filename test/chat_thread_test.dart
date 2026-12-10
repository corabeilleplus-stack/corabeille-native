// Discussions de commande et de livraison : lecture, message, pièce jointe (même circuit que le site).
import 'dart:convert';
import 'dart:typed_data' show Uint8List;
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/media_upload.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/chat_thread.dart';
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
const _del = '11111111-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {bool open = true}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.method == 'PUT') return http.Response('{}', 200, headers: _json);
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (name.endsWith('Read')) {
        return _ok({
          'ready': true,
          'open': open,
          'messages': [
            {'id': 'm1', 'mine': false, 'author': 'CORABEILLE · Awa', 'body': 'Votre colis part demain.', 'files': [], 'created_at': '2026-12-10T10:00:00Z'},
          ],
        });
      }
      if (name.endsWith('Upload')) return _ok({'path': 'o1/0123456789abcdef.pdf', 'token': 'jeton', 'bucket': 'order-chat'});
      return _ok({'id': 'm2'});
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
  tearDown(() => debugPickMedia = null);

  testWidgets('client : message puis facture PDF jointe dans la discussion de la commande', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(100, 1)), 'recu.pdf', 'application/pdf');
    final calls = await _show(tester, const ChatThreadScreen(kind: ChatKind.orderMember, id: 'o1', poll: false));
    expect(find.text('Votre colis part demain.'), findsOneWidget);
    expect(find.text('CORABEILLE · Awa'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ch-input')), 'Merci !');
    await tester.tap(find.byKey(const Key('ch-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ch-attach')));
    await tester.pumpAndSettle();
    final posts = calls.where((c) => c.$1 == 'orderChatMemberPost').map((c) => c.$2).toList();
    expect(posts, [
      {'id': 'o1', 'body': 'Merci !', 'files': []},
      {'id': 'o1', 'body': '', 'files': ['o1/0123456789abcdef.pdf']},
    ]);
    expect(calls.where((c) => c.$1 == 'orderChatMemberUpload').single.$2, {'id': 'o1', 'type': 'application/pdf', 'size': 100});
  });

  testWidgets('livreur : discussion de la livraison par l\'identifiant de course', (tester) async {
    final calls = await _show(tester, const ChatThreadScreen(kind: ChatKind.deliveryCourier, id: _del, poll: false));
    await tester.enterText(find.byKey(const Key('ch-input')), 'J\'arrive dans 5 minutes.');
    await tester.tap(find.byKey(const Key('ch-send')));
    await tester.pumpAndSettle();
    expect(calls.first.$1, 'deliveryChatCourierRead');
    expect(calls.first.$2, {'delivery_id': _del});
    expect(calls.where((c) => c.$1 == 'deliveryChatCourierPost').single.$2,
        {'delivery_id': _del, 'body': 'J\'arrive dans 5 minutes.', 'files': []});
  });

  testWidgets('discussion fermée : plus de zone d\'écriture', (tester) async {
    await _show(tester, const ChatThreadScreen(kind: ChatKind.orderStaff, id: 'o1', poll: false), open: false);
    expect(find.text('Discussion fermée.'), findsOneWidget);
    expect(find.byKey(const Key('ch-input')), findsNothing);
  });
}
