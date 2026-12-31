// Tampons et signatures scannés (serveur 0246) : liste des siens, signature proposée seulement à l'équipe,
// dépôt désactivé tant que l'image et le nom manquent, retrait par le serveur.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/my_stamps.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show FilledButton, GlobalMaterialLocalizations, MaterialApp, TextButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<String>> _pump(WidgetTester tester, Map<String, dynamic> mine) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <String>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add(name);
      return _ok(name == 'stampMine' ? mine : {'archived': true});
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
      home: const MyStampsScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('signature PNG reconnue', () {
    expect(isPng(Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0])), isTrue);
    expect(isPng(Uint8List.fromList(utf8.encode('GIF89a-----'))), isFalse);
  });

  testWidgets('membre : vide, pas de signature, dépôt désactivé sans image', (tester) async {
    await _pump(tester, {'stamps': [], 'canSign': false, 'admin': false});
    expect(find.byKey(const Key('stp-none')), findsOneWidget);
    expect(find.byKey(const Key('stp-kind')), findsNothing);
    expect(find.byKey(const Key('stp-public')), findsOneWidget);
    final btn = tester.widget<FilledButton>(find.byKey(const Key('stp-upload')));
    expect(btn.onPressed, isNull);
  });

  testWidgets('équipe : choix signature ; retrait d\'un tampon par le serveur', (tester) async {
    final calls = await _pump(tester, {
      'stamps': [
        {'id': '11111111-1111-4111-8111-111111111111', 'kind': 'signature', 'label': 'Ma signature'},
      ],
      'canSign': true,
      'admin': false,
    });
    expect(find.byKey(const Key('stp-kind')), findsOneWidget);
    expect(find.text('Ma signature'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byKey(const Key('stp-11111111-1111-4111-8111-111111111111')),
      matching: find.byType(TextButton),
    ));
    await tester.pumpAndSettle();
    expect(calls, contains('stampArchive'));
  });
}
