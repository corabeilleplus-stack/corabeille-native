// Contrôle des entrées : compteurs, scan accepté puis refusé (raison du serveur), sortie.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_entry.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

void main() {
  testWidgets('billet accepté, billet refusé, sortie', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <(String, Map<String, dynamic>)>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        calls.add((name, body));
        if (name == 'entryBoard') return _ok({'valid': 40, 'entered': 12, 'inside': 10});
        if (body['scanned'] == 'CB-TK-0000000BAD') {
          return _ok({'ok': false, 'reason': 'payment_due', 'message': 'Paiement à régulariser avant d\'entrer.'});
        }
        return _ok({'ok': true, 'full_name': 'Kossi A.', 'seat': 'B12'});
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
        home: const EntryControlScreen(eventId: 'ev1', title: 'Fête du miel', camera: false),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('10'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ent-manual')), 'CB-TK-0A1B2C3D4E');
    await tester.tap(find.byKey(const Key('ent-go')));
    await tester.pumpAndSettle();
    expect(find.text('Kossi A.'), findsOneWidget);
    expect(find.textContaining('Place B12'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ent-manual')), 'CB-TK-0000000BAD');
    await tester.tap(find.byKey(const Key('ent-go')));
    await tester.pumpAndSettle();
    expect(find.text('Paiement à régulariser avant d\'entrer.'), findsOneWidget);

    await tester.tap(find.text('Sortie'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ent-manual')), 'CB-TK-1111111111');
    await tester.tap(find.byKey(const Key('ent-go')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'entryScan').last.$2,
        {'event_id': 'ev1', 'scanned': 'CB-TK-1111111111', 'direction': 'out'});
  });
}
