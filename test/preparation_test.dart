// Préparation des commandes : chaque pot scanné est rattaché par le serveur ; refus expliqué.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_preparation.dart';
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
  testWidgets('scan accepté, scan refusé, préparation terminée', (tester) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var allocated = <String>[];
    final calls = <(String, Map<String, dynamic>)>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        calls.add((name, body));
        switch (name) {
          case 'orderAllocation':
            return _ok({
              'order': {'order_number': 'CMD-2026-0042', 'customer_name': 'Awa', 'status': 'preparing'},
              'items': [
                {
                  'product_id': 'p1',
                  'product_name': 'Miel de karité 500 g',
                  'quantity': 1,
                  'tracked': true,
                  'allocated': allocated.length,
                  'serials': allocated,
                },
              ],
              'advice': {
                'p1': [
                  {'code': 'L-2026-07'},
                ],
              },
              'lot_of_serial': {},
              'complete': allocated.isNotEmpty,
              'finish': 'ship',
            });
          case 'allocateUnit':
            if (body['scanned'] == 'MAUVAIS') {
              return http.Response(
                jsonEncode({'ok': false, 'status': 409, 'error': 'Ce pot n\'est pas en stock.'}),
                409,
                headers: _json,
              );
            }
            allocated = ['CB7K3MQ9ZX2PM'];
            return _ok({'serial': 'CB7K3MQ9ZX2PM', 'complete': true});
          case 'preparationShip':
            return _ok({'status': 'shipped'});
        }
        return _ok({});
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
        home: const PreparationScreen(orderId: 'o1', camera: false),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Lot conseillé : L-2026-07'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('prep-manual')), 'MAUVAIS');
    await tester.tap(find.byKey(const Key('prep-go')));
    await tester.pumpAndSettle();
    expect(find.text('Ce pot n\'est pas en stock.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('prep-manual')), 'https://corabeille.com/v/CB-7K3MQ-9ZX2P-M');
    await tester.tap(find.byKey(const Key('prep-go')));
    await tester.pumpAndSettle();
    expect(find.text('Ajouté : CB-7K3MQ-9ZX2P-M'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'allocateUnit').last.$2,
        {'order_id': 'o1', 'scanned': 'https://corabeille.com/v/CB-7K3MQ-9ZX2P-M'});
    expect(find.byKey(const Key('prep-ship')), findsOneWidget);
  });
}
