// Commandes vocales : liste fermée de pages, selon le profil ; partage vers CORABEILLE.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/voice.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/screens/staff_orders.dart';
import 'package:corabeille/ui/share_sheet.dart';
import 'package:flutter/widgets.dart' show Key, Navigator;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  test('pages comprises selon le profil', () {
    expect(understandVoice('Ouvre mes commandes', role: 'member')?.route, '/commandes');
    // Administration et boutique : « commandes » = commandes des clients.
    expect(understandVoice('ouvrir les commandes', role: 'admin')?.route, '/equipe/commandes');
    expect(understandVoice('commandes à préparer', role: 'shop_manager')?.route, '/equipe/commandes');
    expect(understandVoice('mon espace', role: 'courier')?.route, '/livreur');
    expect(understandVoice('mes missions', role: 'field_technician')?.route, '/terrain');
    expect(understandVoice('tableau de bord', role: 'accountant')?.route, '/equipe');
    expect(understandVoice('urgence abeilles')?.route, '/urgence');
    expect(understandVoice('va dans la boutique')?.route, '/boutique');
    // Visiteur : pas de page réservée.
    expect(understandVoice('mes commandes'), isNull);
    expect(understandVoice('tableau de bord', role: 'member'), isNull);
    // Recherche : texte gardé tel quel (accents compris).
    final r = understandVoice('Cherche miel de forêt.');
    expect(r?.isSearch, isTrue);
    expect(r?.query, 'miel de forêt');
    expect(understandVoice('bonjour comment ça va'), isNull);
  });

  testWidgets('partage d\'un texte : recherche d\'une commande pour la boutique', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient(
        (req) async => http.Response(
          jsonEncode(
            req.url.path.contains('ordersList')
                ? {'ok': true, 'data': {'items': [], 'total': 0, 'has_more': false}}
                : {'items': [], 'page': 0, 'next_page': null},
          ),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    await tester.pumpWidget(CorabeilleApp(api: api, auth: FakeAuth()));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(CorabeilleApp));
    final nav = find.byType(Navigator).evaluate().last;
    showShareSheet(nav, 'CB-2026-0042', role: 'shop_manager');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-shop')), findsOneWidget);
    expect(find.byKey(const Key('share-bees')), findsOneWidget);
    await tester.tap(find.byKey(const Key('share-orders')));
    await tester.pumpAndSettle();
    final screen = tester.widget<StaffOrdersScreen>(find.byType(StaffOrdersScreen));
    expect(screen.query, 'CB-2026-0042');
    expect(ctx.mounted, isTrue);
  });
}
