// Inspection du 27/12/2026 : écrans de l'application que les tests n'ouvraient pas directement. Chacun s'affiche
// sans erreur, connecté et en visiteur, en français et en anglais, avec des réponses vides du serveur.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/about_screen.dart';
import 'package:corabeille/screens/bee_alert_screen.dart';
import 'package:corabeille/screens/cart_screen.dart';
import 'package:corabeille/screens/catalogue_screen.dart';
import 'package:corabeille/screens/display_screen.dart';
import 'package:corabeille/screens/feed_screen.dart';
import 'package:corabeille/screens/login_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

Api _api() => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    if (req.method == 'GET') return http.Response(jsonEncode({}), 200, headers: _json);
    return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': {}}), 200, headers: _json);
  }),
);

Future<void> _show(WidgetTester tester, Widget Function(Api api) build, {required bool signedIn, required String lang}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _api();
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: signedIn),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: build(api),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final screens = <String, Widget Function(Api)>{
    'Fil': (_) => const FeedScreen(),
    'Boutique': (_) => const ShopScreen(),
    'Panier': (_) => const CartScreen(),
    'Affichage': (_) => const DisplayScreen(),
    // LoginView est toujours affichée dans une page (Scaffold) par son écran parent.
    'Connexion': (_) => const Scaffold(body: LoginView()),
    'À propos': (api) => AboutScreen(api: api),
    'Urgence abeilles': (_) => const BeeAlertScreen(),
  };
  for (final e in screens.entries) {
    for (final signedIn in [false, true]) {
      for (final lang in ['fr', 'en']) {
        testWidgets('${e.key} s\'affiche (${signedIn ? 'connecté' : 'visiteur'}, $lang)', (tester) async {
          await _show(tester, e.value, signedIn: signedIn, lang: lang);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
