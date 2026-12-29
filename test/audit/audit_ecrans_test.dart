// Contrôle de tous les écrans (propriétaire, 10/12/2026) : pour chaque appareil et chaque rôle,
// chaque route s'ouvre sans erreur ni débordement, montre un seul logo, des boutons d'au moins
// 48 points et aucun mot d'une autre plateforme (Android, iPhone, Windows…).
// Lancement : flutter test test/audit/audit_ecrans_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/main.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show BackButton, CloseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object body) => http.Response(jsonEncode(body), 200, headers: _json);

const _id = '11111111-2222-4333-8444-555555555555';

// Liste historique (10/12/2026) ; la liste complète est lue dans lib/main.dart (kRoutesFromApp).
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

final _platformWords = RegExp(r'\b(Android|iPhone|iPad|iOS|Windows|macOS|Linux|Play Store|App Store)\b');

class Device {
  const Device(this.name, this.size, this.caps);
  final String name;
  final Size size;
  final DeviceCaps caps;
}

final kDevices = [
  // Revue des écrans (29/12/2026) : le plus petit téléphone courant, en plus du téléphone moyen.
  Device('petit téléphone', const Size(320, 640), DeviceCaps.phone),
  Device('téléphone', const Size(390, 844), DeviceCaps.phone),
  Device('tablette', const Size(1024, 768), DeviceCaps.tablet),
  Device('ordinateur', const Size(1440, 900), DeviceCaps.desktop),
  Device('télévision', const Size(1920, 1080), DeviceCaps.tv),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  test('aucune icône propre à une plateforme (Android, iPhone, Windows, Apple)', () {
    final bad = RegExp(r'Icons\.(android|apple|phone_android|phone_iphone|desktop_windows|laptop_windows|laptop_mac|desktop_mac)\b');
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final m = bad.firstMatch(f.readAsStringSync());
      if (m != null) hits.add('${f.path} : ${m[0]}');
    }
    expect(hits, isEmpty);
  });

  final roles = const String.fromEnvironment('ROLES', defaultValue: 'admin,member,courier,producer,field_agent,shop_manager').split(',');
  final devices = const String.fromEnvironment('DEVICES', defaultValue: 'petit téléphone,téléphone,tablette,ordinateur,télévision').split(',');
  for (final d in kDevices.where((d) => devices.contains(d.name))) {
    for (final role in roles) {
      testWidgets('audit ${d.name} / $role', (tester) async {
        TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localesTestValue = const [Locale('fr')];
        DeviceCaps.debugOverride = d.caps;
        addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
        tester.view.physicalSize = d.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final auth = FakeAuth(signedIn: true);
        final api = _api(role)..useToken(auth.token);
        await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
        await _settle(tester);
        final report = <String>[];
        const only = String.fromEnvironment('ROUTES');
        for (final r in only.isEmpty ? kRoutesFromApp() : only.split(',')) {
          final ctx = tester.element(find.byType(Navigator).first);
          // Comme une vraie personne : un onglet s'ouvre, toute autre page s'empile par-dessus.
          GoRouter.of(ctx).go('/moi');
          await _settle(tester);
          if (kTabs.contains(r)) {
            GoRouter.of(ctx).go(r);
          } else {
            unawaited(GoRouter.of(ctx).push(r));
          }
          await _settle(tester);
          final ex = tester.takeException();
          if (ex != null) report.add('$r : ERREUR ${const bool.fromEnvironment('DETAIL') ? '$ex' : '$ex'.split('\n').first}');
          // L'écran d'appel se quitte en raccrochant (pas de retour qui laisserait l'appel ouvert).
          if (!kTabs.contains(r) && !r.startsWith('/appel/')) {
            final back = find.byType(BackButton).evaluate().isNotEmpty ||
                find.byType(CloseButton).evaluate().isNotEmpty ||
                find.byTooltip('Retour').evaluate().isNotEmpty ||
                find.byTooltip('Back').evaluate().isNotEmpty ||
                find.byTooltip('Fermer').evaluate().isNotEmpty;
            if (!back) report.add('$r : pas de bouton retour');
          }
          final logos = find.image(const AssetImage('assets/brand/logo.png')).evaluate().length;
          if (logos > 1) report.add('$r : $logos logos');
          if (r != '/tv-installer') {
            for (final t in tester.widgetList<Text>(find.byType(Text))) {
              final s = t.data ?? t.textSpan?.toPlainText() ?? '';
              final m = _platformWords.firstMatch(s);
              if (m != null) report.add('$r : mot « ${m[0]} » dans « ${s.length > 60 ? '${s.substring(0, 60)}…' : s} »');
            }
          }
          final tap = await androidTapTargetGuideline.evaluate(tester);
          if (!tap.passed) {
            // Texte en lecture seule (sélectionnable) : ce n'est pas un bouton.
            final n = (tap.reason ?? '')
                .split('SemanticsNode#')
                .where((x) => x.contains('expected tap target size') && !x.contains('isReadOnly'))
                .length;
            if (n > 0) report.add('$r : $n bouton(s) < 48 pt');
            if (const bool.fromEnvironment('DETAIL')) report.add(tap.reason ?? '');
          }
        }
        // ignore: avoid_print
        print('=== ${d.name} / $role ===\n${report.isEmpty ? 'RAS' : report.join('\n')}');
        expect(report, isEmpty, reason: 'Écrans hors norme sur ${d.name} / $role');
        await tester.pumpWidget(const SizedBox());
        await _settle(tester);
      });
    }
  }
}
