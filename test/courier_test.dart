// Espace livreur : règle d'appareil du propriétaire (travail seulement sur téléphone natif ;
// ailleurs consultation + terminer une course commencée), mêmes fonctions que le site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/api.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/screens/courier_space.dart';
import 'package:flutter/widgets.dart' show EditableText, Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show AlertDialog, Icons, SwitchListTile;

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _json);
http.Response _fn(Object? data) =>
    _ok({'ok': true, 'status': 200, 'data': data});

Api courierServer(List<(String, Map<String, dynamic>)> calls) => Api(
  base: 'https://exemple.test',
  client: MockClient((req) async {
    final path = req.url.path;
    if (path.startsWith('/api/app/v1/fn/')) {
      final name = path.split('/').last;
      final data = req.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      calls.add((name, data));
      if (name == 'courierJobs') {
        return _fn({
          'profile': {
            'status': 'active',
            'is_online': false,
            'vehicle': 'moto',
            'max_kg': 20,
          },
          'can_take': false,
          'position_fresh': false,
          'masked_call': true,
          'active': [
            {
              'id': '22222222-2222-4222-8222-222222222222',
              'status': 'picked_up',
              'order_number': 'CB-7',
              'pickup_label': 'Miellerie',
              'dropoff_address': 'Cotonou, Akpakpa',
              'customer_name': 'Koffi',
              // Ancienne réponse ou copie hors ligne : le numéro ne doit jamais servir (0232).
              'customer_phone': '+22901000000',
            },
          ],
          'offers': [],
        });
      }
      return _fn({'messages': [], 'entries': []});
    }
    if (path == '/api/app/v1/moi') {
      return _ok({
        'id': 'u1',
        'full_name': 'Koffi Livreur',
        'account': {'complete': true, 'missing': []},
        'role': 'courier',
        'spaces': ['membre', 'livreur'],
      });
    }
    return _ok({
      'company': {},
      'products': [],
      'formations': [],
      'events': [],
      'posts': [],
      'items': [],
    });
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
    'hors téléphone : pas de mise en ligne, mais la course commencée peut être livrée',
    (tester) async {
      DeviceCaps.debugOverride = DeviceCaps.desktop;
      addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
      final calls = <(String, Map<String, dynamic>)>[];
      final auth = FakeAuth(signedIn: true);
      final api = courierServer(calls)..useToken(auth.token);
      await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
      await tester.pumpAndSettle();
      // Livreur déjà connecté : l'application s'ouvre directement sur son espace.
      expect(find.byType(CourierSpace), findsOneWidget);
      expect(
        find.textContaining('utilisez l\'application sur votre téléphone'),
        findsOneWidget,
      );
      final sw = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(sw.onChanged, isNull);
      expect(find.byIcon(Icons.chat_outlined), findsWidgets);
      // Appel masqué : demandé au serveur, aucun numéro composé par l'appareil.
      final masked = find.byKey(const Key('c-masked-call-22222222-2222-4222-8222-222222222222'));
      await tester.ensureVisible(masked);
      await tester.pumpAndSettle();
      await tester.tap(masked);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'courierCallCustomer').single.$2,
          {'delivery_id': '22222222-2222-4222-8222-222222222222'});
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Livré'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Livré'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(EditableText),
        ),
        '123456',
      );
      await tester.tap(find.text('Confirmer'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      final act = calls.where((c) => c.$1 == 'courierAction').single.$2;
      expect(act['action'], 'deliver');
      expect(act['code'], '123456');
      expect(act['delivery_id'], '22222222-2222-4222-8222-222222222222');
    },
  );
}
