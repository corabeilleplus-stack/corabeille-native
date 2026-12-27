// Espace membre natif (27/12/2026) : adresses (ajout validé, menu), favoris (retrait), fidélité (échange de
// points seulement quand le solde suffit), paiements (reste à payer, paiements, remboursements, factures).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/member_space.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, Object> data, {String lang = 'fr'}) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return _ok(data[name] ?? {});
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('adresses : liste, ajout bloqué sans quartier ni repère, enregistrement', (tester) async {
    final calls = await _show(tester, const MyAddressesScreen(), {
      'memberAddresses': {
        'ready': true,
        'limit': 10,
        'addresses': [
          {'id': 'a1', 'label': 'Maison', 'district': 'Fifonsi', 'city': 'Abomey-Calavi', 'is_default': true},
        ],
      },
    });
    expect(find.byKey(const Key('ms-addr-a1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ms-addr-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ms-addr-label')), 'Bureau');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ms-addr-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ms-addr-district')), 'Cadjèhoun');
    await tester.pump();
    await tester.tap(find.byKey(const Key('ms-addr-save')));
    await tester.pumpAndSettle();
    final save = calls.firstWhere((c) => c.$1 == 'memberAddressSave').$2;
    expect(save['values']['label'], 'Bureau');
    expect(save['values']['district'], 'Cadjèhoun');
  });

  testWidgets('favoris : retirer un produit', (tester) async {
    final calls = await _show(tester, const MyFavoritesScreen(), {
      'memberFavorites': {
        'ready': true,
        'favorites': [
          {'id': 'f1', 'kind': 'product', 'target_id': 'p1', 'title': 'Miel de karité', 'available': true, 'in_stock': true},
        ],
      },
    });
    expect(find.text('Miel de karité'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ms-fav-off-f1')));
    await tester.pumpAndSettle();
    final set = calls.firstWhere((c) => c.$1 == 'memberFavoriteSet').$2;
    expect(set, {'kind': 'product', 'target_id': 'p1', 'on': false});
  });

  testWidgets("fidélité : échange proposé seulement quand le solde suffit", (tester) async {
    Map<String, dynamic> d(int balance) => {
      'ready': true,
      'enabled': true,
      'balance': balance,
      'earned': balance,
      'level': {'key': 'bronze', 'name': '', 'min': 0},
      'next': {'key': 'silver', 'min': 500},
      'redeem': {'points': 100, 'voucher_xof': 1000, 'min_points': 100},
      'history': [],
      'vouchers': [],
    };
    await _show(tester, const MyLoyaltyScreen(), {'memberLoyalty': d(40)});
    expect(find.byKey(const Key('ms-redeem')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    final calls = await _show(tester, const MyLoyaltyScreen(), {'memberLoyalty': d(250)});
    await tester.tap(find.byKey(const Key('ms-redeem')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'memberLoyaltyRedeem').$2, {'points': 100});
  });

  testWidgets('paiements : reste à payer, paiements, remboursements et factures, en anglais', (tester) async {
    await _show(
      tester,
      const MyPaymentsScreen(),
      {
        'memberPayments': {
          'pending': [
            {'kind': 'balance', 'label': 'CB-1042', 'amount_xof': 5000, 'due_at': '2027-01-10', 'url': '/membre/commandes/o1'},
          ],
          'payments': [
            {'kind': 'order', 'label': 'Commande', 'number': 'CB-1042', 'amount_xof': 15000, 'at': '2026-12-20T10:00:00Z', 'url': '/membre/commandes/o1'},
          ],
          'refunds': [
            {'number': 'CB-0999', 'state': 'requested', 'amount_xof': null, 'at': '2026-12-21T10:00:00Z'},
          ],
          'invoices': [
            {'label': 'CB-1042', 'amount_xof': 15000, 'status': 'confirmed', 'code': 'MECEF-1', 'at': '2026-12-20T10:00:00Z'},
          ],
        },
      },
      lang: 'en',
    );
    expect(find.text('Still to pay'), findsOneWidget);
    expect(find.text('What I paid'), findsOneWidget);
    expect(find.textContaining('requested'), findsOneWidget);
    expect(find.textContaining('confirmed by the tax office'), findsOneWidget);
  });
  testWidgets('abonnements : rythme et produits, échéance mise au panier puis caisse', (tester) async {
    final calls = await _show(tester, const MySubscriptionsScreen(), {
      'memberSubscriptions': {
        'ready': true,
        'enabled': true,
        'rhythms': ['week', 'month'],
        'discount_pct': 5,
        'products': [
          {'id': 'p1', 'name': 'Miel 500 g', 'price_xof': 4000},
        ],
        'subscriptions': [
          {'id': 's1', 'status': 'active', 'rhythm': 'month', 'next_due': '2027-01-05', 'items': [{'product_id': 'p1', 'quantity': 2, 'name': 'Miel 500 g'}]},
        ],
      },
    });
    expect(find.byKey(const Key('ms-sub-s1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ms-sub-new')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ms-sub-save'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('ms-subp-add-p1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ms-rh-week')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ms-sub-save')));
    await tester.pumpAndSettle();
    final save = calls.firstWhere((c) => c.$1 == 'memberSubscriptionSave').$2;
    expect(save['rhythm'], 'week');
    expect(save['items'], [{'product_id': 'p1', 'quantity': 1}]);
  });

  testWidgets('aide : demande envoyée seulement avec 10 caractères, motif choisi', (tester) async {
    await _show(tester, const MyRequestsScreen(), {'memberRequests': {'requests': []}});
    await tester.tap(find.byKey(const Key('ms-claim-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ms-claim-body')), 'Court');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ms-claim-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ms-claim-body')), 'Mon colis est arrivé ouvert.');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ms-claim-send'))).onPressed, isNotNull);
  });

  testWidgets('parrainage : code partagé et filleuls comptés, sans identité', (tester) async {
    await _show(tester, const MyReferralScreen(), {
      'referralSummary': {'ready': true, 'enabled': true, 'code': 'ABCD2345', 'points': 30, 'referees': 3, 'can_claim': false},
    });
    expect(find.text('ABCD2345'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byKey(const Key('ms-ref-input')), findsNothing);
  });
}
