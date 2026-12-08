// Commandes de la boutique dans l'application : liste filtrée, fiche, étape permise par le serveur.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_orders.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _fn(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: _json,
);

Map<String, dynamic> order(String status, {List<String> next = const []}) => {
  'id': 'o1',
  'order_number': 'CB-2026-0042',
  'customer_name': 'Awa Houngbo',
  'customer_phone': '+22901000000',
  'status': status,
  'payment_verified': true,
  'delivery_mode': 'pickup',
  'subtotal_xof': 9000,
  'shipping_xof': 0,
  'total_xof': 9000,
  'created_at': '2026-12-08T10:00:00Z',
  'lines': [
    {'product_name': 'Miel de karité 500 g', 'quantity': 2, 'line_total_xof': 9000},
  ],
  'next_states': next,
};

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets('liste, filtre, fiche puis passage à « En préparation »', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String, List<Map<String, dynamic>>>{};
    var status = 'confirmed';
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        (calls[name] ??= []).add(jsonDecode(req.body.isEmpty ? '{}' : req.body));
        switch (name) {
          case 'ordersList':
            return _fn({
              'items': [order(status, next: status == 'confirmed' ? ['preparing'] : [])],
              'total': 1,
              'has_more': false,
              'to_refund': 2,
            });
          case 'orderEvents':
            return _fn([
              {
                'previous_status': 'received',
                'next_status': 'confirmed',
                'created_at': '2026-12-08T10:05:00Z',
              },
            ]);
          case 'changeOrderStatus':
            status = 'preparing';
            return _fn({'ok': true});
        }
        return _fn({});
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
          home: const StaffOrdersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('CB-2026-0042'), findsOneWidget);
    expect(find.text('À rembourser (2)'), findsOneWidget);
    expect(calls['ordersList']!.first, {'status': 'all', 'page': 0});

    await tester.tap(find.byKey(const Key('orders-filter-confirmed')));
    await tester.pumpAndSettle();
    expect(calls['ordersList']!.last['status'], 'confirmed');

    await tester.tap(find.byKey(const Key('order-o1')));
    await tester.pumpAndSettle();
    expect(find.text('Awa Houngbo'), findsOneWidget);
    expect(find.text('Miel de karité 500 g'), findsOneWidget);
    expect(find.text('Reçue → Confirmée'), findsOneWidget);
    await tester.tap(find.byKey(const Key('order-move-preparing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-move-confirm')));
    await tester.pumpAndSettle();
    expect(calls['changeOrderStatus']!.single, {'id': 'o1', 'status': 'preparing'});
    expect(find.byKey(const Key('order-move-preparing')), findsNothing);
    expect(find.text('Commande passée à « En préparation ».'), findsOneWidget);
  });
}
