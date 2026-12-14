// Avis des clients sur les producteurs d'une commande livrée.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/order_producer_reviews.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SingleChildScrollView;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _p1 = '33333333-2222-4333-8444-555555555555';
const _p2 = '44444444-2222-4333-8444-555555555555';

void main() {
  testWidgets('noter un producteur ; avis déjà donné affiché', (tester) async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
        if (name == 'orderReviewTargets') {
          return _ok({
            'ready': true,
            'open': true,
            'items': [
              {'producer_id': _p1, 'name': 'Ferme Akpro', 'review': null},
              {'producer_id': _p2, 'name': 'Rucher de Nikki', 'review': {'rating': 5}},
            ],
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
        home: const Scaffold(body: SingleChildScrollView(child: OrderProducerReviews(orderId: 'CMD-42'))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Votre avis : 5/5'), findsOneWidget);
    await tester.tap(find.byKey(const Key('orv-star-$_p1-4')));
    await tester.enterText(find.byKey(const Key('orv-comment-$_p1')), 'Gombo très frais');
    await tester.pump();
    await tester.tap(find.byKey(const Key('orv-send-$_p1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerReviewAdd').single.$2, {'order_id': 'CMD-42', 'producer_id': _p1, 'rating': 4, 'comment': 'Gombo très frais'});
  });
}
