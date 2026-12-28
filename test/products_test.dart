// Fiches produits natives (parité du 28/12/2026) : liste, file à valider, fiche, variantes.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_products.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, Scaffold, SingleChildScrollView, GlobalMaterialLocalizations, MaterialApp, SwitchListTile;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, Object> data,
    {String lang = 'fr', Map<String, String> fail = const {}}) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (fail.containsKey(name)) {
        return http.Response(jsonEncode({'ok': false, 'status': 403, 'error': fail[name]}), 403, headers: _json);
      }
      return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data[name] ?? <String, Object>{}}), 200, headers: _json);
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



const _prod = {
  'id': 'p1', 'name': 'Miel 500 g', 'price': 4000, 'category': 'hive_products', 'stock': 2, 'low_stock_threshold': 5, 'kind': 'physical',
  'is_published': true, 'requires_delivery': true, 'weight_grams': null, 'sku': 'MIEL5', 'images': [], 'image_alts': [], 'track_units': false,
};

void main() {
  for (final lang in ['fr', 'en']) {
    testWidgets('liste : stock bas, poids manquant, file à valider ($lang)', (tester) async {
      final calls = await _show(tester, const StaffProductsScreen(), {
        'productsStaffList': {'items': [_prod, {..._prod, 'id': 'p2', 'name': 'Enfumoir', 'is_published': false, 'stock': 20, 'weight_grams': 900}], 'variants': [], 'has_more': false, 'next_cursor': null},
        'productsPendingReview': {'items': [{'id': 'p9', 'name': 'Cire', 'price': 0, 'stock': 4, 'created_at': '2026-12-28T10:00:00Z'}], 'can_approve': true},
        'stockAlerts': {'ready': true, 'enabled': true, 'can_switch': false},
      }, lang: lang);
      expect(calls.first.$1, 'productsStaffList');
      expect(find.text('Miel 500 g'), findsOneWidget);
      expect(find.text(lang == 'fr' ? 'Stock bas' : 'Low stock'), findsWidgets);
      expect(find.byKey(const Key('pr-rev-p9')), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('pr-alerts'))).onChanged, isNull);
      await tester.tap(find.byKey(const Key('pr-f-draft')));
      await tester.pumpAndSettle();
      expect(find.text('Miel 500 g'), findsNothing);
      expect(find.text('Enfumoir'), findsOneWidget);
    });
  }

  testWidgets('nouvelle fiche : prix, stock et seuil à saisir ; brouillon ; rien d\'inventé', (tester) async {
    final calls = await _show(tester, const ProductFormScreen(), {'productCommand': {'id': 'p3'}});
    await tester.enterText(find.byKey(const Key('pr-f-name')), 'Cire d\'abeille');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-save')));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.textContaining('nombre entier de FCFA'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pr-tab-prix')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pr-f-price')), '2500');
    await tester.tap(find.byKey(const Key('pr-tab-stock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pr-f-stock')), '0');
    await tester.enterText(find.byKey(const Key('pr-f-low_stock_threshold')), '3');
    await tester.enterText(find.byKey(const Key('pr-f-weight_grams')), '250');
    await tester.pumpAndSettle();
    // Le message de l'essai précédent recouvre le bouton : attendre qu'il disparaisse.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-save')));
    await tester.pumpAndSettle();
    final body = calls.single.$2;
    expect(body['action'], 'create');
    final v = body['values'] as Map;
    expect(v['name'], 'Cire d\'abeille');
    expect(v['price'], 2500);
    expect(v['is_published'], false);
    expect(v.containsKey('non_refundable_fee_xof'), isFalse);
    expect(v.containsKey('sku'), isFalse);
  });

  testWidgets('modification : seul le champ changé est envoyé', (tester) async {
    final calls = await _show(tester, const ProductFormScreen(product: _prod), {'productCommand': {'id': 'p1'}});
    await tester.tap(find.byKey(const Key('pr-tab-stock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pr-f-weight_grams')), '650');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-save')));
    await tester.pumpAndSettle();
    expect(calls.single.$2, {'action': 'update', 'id': 'p1', 'values': {'weight_grams': 650}});
  });

  testWidgets('publication seule : interrupteur du catalogue', (tester) async {
    final calls = await _show(tester, const ProductFormScreen(product: _prod), {});
    await tester.tap(find.byKey(const Key('pr-tab-vitrine')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-f-published')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pr-save')));
    await tester.pumpAndSettle();
    expect(calls.single.$1, 'toggleCatalogue');
    expect(calls.single.$2, {'entity': 'Product', 'id': 'p1', 'values': {'is_published': false}});
  });

  testWidgets('nouvelle variante : options, prix, stock et seuil obligatoires', (tester) async {
    await _show(tester, const VariantFormScreen(axes: ['contenance']), {});
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('pr-v-save')));
    expect(save().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('pr-v-axis-contenance')), '250 g');
    await tester.enterText(find.byKey(const Key('pr-v-price')), '2000');
    await tester.enterText(find.byKey(const Key('pr-v-stock')), '10');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('pr-v-low_stock_threshold')), '2');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
  });

  testWidgets('variantes d\'un produit : options et ordre', (tester) async {
    await _show(tester, const Scaffold(body: SingleChildScrollView(child: ProductVariantsPanel(product: _prod))), {
      'productVariants': {'ready': true, 'axes': ['contenance'], 'variants': [
        {'id': 'v1', 'name': 'Miel 500 g · 250 g', 'variant_values': {'contenance': '250 g'}, 'price': 2000, 'stock': 3},
        {'id': 'v2', 'name': 'Miel 500 g · 1 kg', 'variant_values': {'contenance': '1 kg'}, 'price': 7000, 'stock': 1, 'is_published': false},
      ]},
    });
    expect(find.text('250 g'), findsOneWidget);
    expect(find.textContaining('Masquée'), findsOneWidget);
    expect(find.byKey(const Key('pr-var-add')), findsOneWidget);
  });
}
