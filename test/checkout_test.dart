// Caisse et compte obligatoire : même circuit que le site, serveur simulé (aucun vrai paiement).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/main.dart';
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _json);
http.Response _fn(Object? data) =>
    _ok({'ok': true, 'status': 200, 'data': data});

const _product = {
  'id': 'p1',
  'name': 'Miel de Djougou',
  'price_xof': 5000,
  'in_stock': true,
};

/// Serveur simulé : `calls` garde chaque fonction du pont appelée et ses données.
Api fakeServer(
  List<(String, Map<String, dynamic>)> calls, {
  List<String> missing = const [],
}) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    final path = req.url.path;
    if (path.startsWith('/api/app/v1/fn/')) {
      final name = path.split('/').last;
      final data = req.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      calls.add((name, data));
      switch (name) {
        case 'publicSalesSettings':
          return _fn({
            'delivery_own_team': true,
            'delivery_pickup': true,
            'pickup_address': 'Tankpè',
            'delivery_fee_mode': 'none',
            'dispatch_enabled': false,
            'zones': [],
          });
        case 'securePayment':
          if (data['action'] == 'prepare') {
            return _fn({
              'id': 'o1',
              'amount': 5000,
              'partnerId': 'ctx-123456789',
              'order_number': 'CB-1',
            });
          }
          return _fn({'order_number': 'CB-1', 'total': 5000});
        case 'pawapayInfo':
          return _fn({'enabled': true, 'mode': 'production'});
        case 'pawapayStart':
          return _fn({
            'depositId': '11111111-1111-4111-8111-111111111111',
            'provider': 'MTN_MOMO_BEN',
          });
        case 'pawapayStatus':
          return _fn({'state': 'completed'});
      }
      return _fn(true);
    }
    switch (path) {
      case '/api/app/v1/vitrine':
        return _ok({
          'company': {},
          'products': [_product],
          'formations': [],
          'events': [],
          'posts': [],
        });
      case '/api/app/v1/fiche/produits/p1':
        return _ok({..._product, 'images': [], 'variants': []});
      case '/api/app/v1/moi':
        return _ok({
          'id': 'u1',
          'full_name': 'Awa Dossou',
          'email': 'awa@exemple.test',
          'phone': '+2290197000000',
          'account': {'complete': missing.isEmpty, 'missing': missing},
          'role': 'member',
          'spaces': ['membre'],
        });
    }
    return _ok({'items': [], 'page': 0, 'next_page': null});
  }),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets(
    'caisse : commande préparée par le serveur, paiement validé puis confirmé par le serveur',
    (tester) async {
      final calls = <(String, Map<String, dynamic>)>[];
      final auth = FakeAuth(signedIn: true);
      final api = fakeServer(calls)..useToken(auth.token);
      await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Miel de Djougou'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter au panier'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Panier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commander'));
      await tester.pumpAndSettle();
      // Coordonnées pré-remplies depuis le compte ; retrait sur place choisi.
      await tester.tap(find.text('Retrait sur place'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continuer vers le paiement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuer vers le paiement'));
      await tester.pumpAndSettle();
      final prepare = calls.firstWhere((c) => c.$1 == 'securePayment').$2;
      expect(prepare['action'], 'prepare');
      expect((prepare['delivery'] as Map)['mode'], 'pickup');
      expect(prepare['items'], [
        {'product_id': 'p1', 'quantity': 1},
      ]);
      expect(
        (prepare['customer'] as Map)['customer_email'],
        'awa@exemple.test',
      );
      expect(find.textContaining('5'), findsWidgets);
      await tester.tap(find.textContaining('Payer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Validez le paiement'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      final confirm = calls.lastWhere((c) => c.$1 == 'securePayment').$2;
      expect(confirm['action'], 'confirm');
      expect(confirm['transaction_id'], '11111111-1111-4111-8111-111111111111');
      expect(find.text('Paiement confirmé !'), findsOneWidget);
      expect(
        calls.where((c) => c.$1 == 'pawapayStart').single.$2['partnerId'],
        'ctx-123456789',
      );
    },
  );

  testWidgets(
    'compte incomplet : étape du quartier enregistrée par accountPlace',
    (tester) async {
      final calls = <(String, Map<String, dynamic>)>[];
      final auth = FakeAuth(signedIn: true);
      final api = fakeServer(calls, missing: ['district'])
        ..useToken(auth.token);
      await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Moi'));
      await tester.pumpAndSettle();
      expect(find.text('Complétez votre compte'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).at(0), 'Abomey-Calavi');
      await tester.enterText(find.byType(EditableText).at(1), 'Tankpè');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'accountPlace').single.$2, {
        'city': 'Abomey-Calavi',
        'district': 'Tankpè',
      });
    },
  );
}
