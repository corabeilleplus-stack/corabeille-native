// Mon compte : mêmes fonctions et mêmes codes que le centre de compte du site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/account_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

http.Response _ok(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

final _account = {
  'full_name': 'Awa Houngbo',
  'phone': '+22997000000',
  'phone_verified': true,
  'email': 'awa@exemple.test',
  'city': 'Cotonou',
  'district': 'Akpakpa',
  'private': {'profession': 'Apicultrice', 'id_last4': null},
  'pending_name': null,
};

Future<List<(String, Map<String, dynamic>)>> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      switch (name) {
        case 'accountGet':
          return _ok(_account);
        case 'accountSendCode':
          return _ok({'sent': true, 'channel': 'phone', 'to': '+229 97 •• •• 00'});
        case 'accountVerifyCode':
          return _ok({'ticket': '11111111-1111-4111-8111-111111111111'});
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
      home: const AccountScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('affiche le compte comme le site', (tester) async {
    await _open(tester);
    expect(find.text('Awa Houngbo'), findsOneWidget);
    expect(find.textContaining('Vérifié'), findsOneWidget);
    expect(find.text('Akpakpa, Cotonou'), findsOneWidget);
    expect(find.text('1 sur 7 renseignées'), findsOneWidget);
  });

  testWidgets('mot de passe avec le mot de passe actuel', (tester) async {
    final calls = await _open(tester);
    await tester.tap(find.byKey(const Key('acc-row-password')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avec mon mot de passe actuel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('acc-current')), 'Ancien#2026');
    await tester.enterText(find.byKey(const Key('acc-password')), 'Nouveau#2026');
    await tester.tap(find.byKey(const Key('acc-form-ok')));
    await tester.pumpAndSettle();
    final sent = calls.where((c) => c.$1 == 'accountPassword').single.$2;
    expect(sent, {'password': 'Nouveau#2026', 'current_password': 'Ancien#2026'});
  });

  testWidgets('nouveau numéro : code sur l\'ancien, puis code sur le nouveau', (tester) async {
    final calls = await _open(tester);
    await tester.tap(find.byKey(const Key('acc-row-phone')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('acc-phone')), '+229 96 11 22 33');
    await tester.tap(find.byKey(const Key('acc-form-ok')));
    await tester.pumpAndSettle();
    // Code reçu sur l'ancien numéro, vérifié par le serveur.
    await tester.enterText(find.byKey(const Key('acc-code')), '123456');
    await tester.tap(find.byKey(const Key('acc-code-ok')));
    await tester.pumpAndSettle();
    // Code reçu sur le nouveau numéro : vérifié par accountPhoneConfirm.
    await tester.enterText(find.byKey(const Key('acc-code')), '654321');
    await tester.tap(find.byKey(const Key('acc-code-ok')));
    await tester.pumpAndSettle();
    final names = calls.map((c) => c.$1).toList();
    expect(names.where((n) => n != 'accountGet').toList(), [
      'accountSendCode',
      'accountVerifyCode',
      'accountSendCode',
      'accountPhoneConfirm',
    ]);
    expect(calls[1].$2, {'purpose': 'phone_old'});
    expect(calls[3].$2, {'purpose': 'phone_new', 'target': '+22996112233'});
    expect(calls[4].$2, {'code': '654321', 'ticket_old': '11111111-1111-4111-8111-111111111111'});
  });
}
