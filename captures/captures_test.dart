// Captures d'écran réelles (polices de l'application) pour examiner la mise en page par appareil.
// Lancement (hors des essais courants) : flutter test captures/captures_test.dart --update-goldens
// Images dans captures/png/ (non versionnées).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../test/fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object body) => http.Response(jsonEncode(body), 200, headers: _json);

const _id = '11111111-2222-4333-8444-555555555555';

// (liste historique) (10/12/2026) ; la liste complète est lue dans lib/main.dart (kRoutesFromApp).
const kAllRoutes = [
  '/fil', '/boutique', '/directs', '/panier', '/moi', '/affichage', '/reglages-notifications',
  '/livreur', '/equipe', '/equipe/commandes', '/producteur', '/terrain', '/urgence', '/guide',
  '/assistant', '/equipe/taches', '/equipe/diagnostics', '/equipe/articles', '/equipe/comptes',
  '/equipe/reglages', '/equipe/clients', '/equipe/terrain', '/equipe/studio', '/equipe/entrees',
  '/equipe/formations', '/equipe/finances', '/equipe/remboursements', '/equipe/factures', '/equipe/contre-signatures', '/equipe/urgences', '/equipe/boites', '/equipe/producteurs', '/equipe/livraisons', '/equipe/evenements', '/equipe/diffusion', '/equipe/contenus', '/mes-billets', '/plateau/$_id', '/equipe/boites/$_id', '/equipe/boites/message/$_id', '/equipe/urgences/$_id', '/equipe/stock', '/equipe/preparation',
  '/notifications', '/compte', '/scanner', '/tv-connecter', '/tv-installer', '/caisse',
  '/commandes', '/remboursements', '/mes-diagnostics', '/mon-rucher', '/a-propos', '/equipe/studio/$_id', '/direct/$_id',
];

const kSpaces = {
  'admin': ['membre', 'equipe'],
  'member': ['membre'],
  'courier': ['membre', 'livreur'],
  'producer': ['membre', 'producteur'],
  'field_agent': ['membre', 'terrain'],
  'shop_manager': ['membre', 'equipe'],
};

Api _api(String role) => Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final p = req.url.path;
        if (p == '/api/app/v1/moi') {
          return _ok({
            'id': 'u1',
            'full_name': 'Awa Dossou',
            'phone': '+22901000000',
            'account': {'complete': true, 'missing': []},
            'role': role,
            'spaces': kSpaces[role],
          });
        }
        if (p.startsWith('/api/app/v1/fn/')) return _ok({'ok': true, 'status': 200, 'data': {}});
        if (p == '/api/app/v1/vitrine') {
          return _ok({'company': {}, 'products': [], 'formations': [], 'events': [], 'posts': []});
        }
        return _ok({'items': [], 'page': 0, 'next_page': null});
      }),
    );

/// Toutes les pages déclarées dans lib/main.dart (paramètres remplacés par un identifiant) :
/// une page ajoutée est contrôlée sans oublier de l'inscrire ici.
List<String> kRoutesFromApp() {
  final src = File('lib/main.dart').readAsStringSync();
  final out = <String>{};
  for (final m in RegExp(r"path: '(/[^']*)'").allMatches(src)) {
    final r = m[1]!.replaceAll(RegExp(r':[A-Za-z_]+'), _id);
    if (r.contains('*')) continue;
    out.add(r);
  }
  return out.toList()..sort();
}

const kTabs = {'/fil', '/boutique', '/directs', '/panier', '/moi'};


Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUpAll(() async {
    const m = '/opt/flutter/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$m/Roboto-Regular.ttf', '$m/Roboto-Medium.ttf', '$m/Roboto-Bold.ttf']);
    await _font('MaterialIcons', ['$m/MaterialIcons-Regular.otf']);
    await _font('Open Sans', ['assets/fonts/OpenSans.ttf']);
    await _font('Atkinson Hyperlegible', ['assets/fonts/AtkinsonHyperlegible-Regular.ttf', 'assets/fonts/AtkinsonHyperlegible-Bold.ttf']);
    await _font('Playfair Display', ['assets/fonts/PlayfairDisplay.ttf']);
  });
  final devices = {
    'telephone': (const Size(390, 844), DeviceCaps.phone),
    'tablette': (const Size(1024, 768), DeviceCaps.tablet),
    'ordinateur': (const Size(1440, 900), DeviceCaps.desktop),
  };
  final role = const String.fromEnvironment('ROLE', defaultValue: 'admin');
  final routes = const String.fromEnvironment('ROUTES', defaultValue: '/moi,/fil,/equipe,/compte/portefeuille').split(',');
  final only = const String.fromEnvironment('DEVICES');
  for (final e in devices.entries.where((e) => only.isEmpty || only.split(',').contains(e.key))) {
    testWidgets('captures ${e.key} / $role', (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localesTestValue = const [Locale('fr')];
      DeviceCaps.debugOverride = e.value.$2;
      addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
      tester.view.physicalSize = e.value.$1;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = FakeAuth(signedIn: true);
      final api = _api(role)..useToken(auth.token);
      await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
      await _settle(tester);
      for (final r in routes) {
        final ctx = tester.element(find.byType(Navigator).first);
        GoRouter.of(ctx).go('/moi');
        await _settle(tester);
        const tabs = {'/fil', '/boutique', '/directs', '/panier', '/moi'};
        if (tabs.contains(r)) {
          GoRouter.of(ctx).go(r);
        } else {
          unawaited(GoRouter.of(ctx).push(r));
        }
        await _settle(tester);
        tester.takeException();
        final name = r.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
        await expectLater(find.byType(CorabeilleApp), matchesGoldenFile('png/${e.key}_${role}_$name.png'));
      }
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
    });
  }
}
