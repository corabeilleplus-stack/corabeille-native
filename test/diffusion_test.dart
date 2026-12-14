// Diffusion dans l'application : publier un contenu de la plateforme sur les comptes choisis,
// annuler une publication programmée, relier un réseau par formulaire (clé montrée une fois),
// valider une publication automatique, campagne envoyée pour accord.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_diffusion.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Tab, ActionChip;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _fb = '11111111-2222-4333-8444-555555555555';
const _post = '22222222-2222-4333-8444-555555555555';
const _hit = '33333333-2222-4333-8444-555555555555';
const _ad = '44444444-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'socialBoard' => _ok({
          'enabled': true,
          'is_admin': true,
          'configured': {'meta': true, 'linkedin': false},
          'channels': [
            {'id': _fb, 'network': 'facebook', 'account_name': 'CORABEILLE', 'status': 'connected'},
          ],
          'posts': [
            {'id': _post, 'status': 'scheduled', 'message': 'Semaine du miel', 'scheduled_at': '2026-12-20T09:00:00Z', 'targets': [
              {'network': 'facebook', 'status': 'pending'},
            ]},
          ],
        }),
        'socialSources' => _ok([
          {'id': 'p1', 'title': 'Miel de karité 500 g'},
        ]),
        'socialPrefill' => _ok({'message': 'Miel de karité 500 g\n\nRécolté à Savè.', 'image': 'https://img.test/m.jpg'}),
        'socialCreatePost' => _ok({'id': 'x', 'result': {'failed': 0}}),
        'socialConnectForm' => _ok({'connected': true, 'name': 'Relais', 'secret': 'cle-une-seule-fois'}),
        'socialRulesBoard' => _ok({
          'is_admin': true,
          'module_on': true,
          'rules': [],
          'hits': [
            {'id': _hit, 'status': 'awaiting_review', 'content_kind': 'product', 'message': 'Nouveau : miel de karité'},
          ],
        }),
        'adsBoard' => _ok({
          'ready': true,
          'is_admin': false,
          'module_on': true,
          'month_cap_xof': 50000,
          'month_spent_xof': 0,
          'targets': [
            {'id': 't1', 'network': 'facebook', 'message': 'Semaine du miel'},
          ],
          'campaigns': [
            {'id': _ad, 'name': 'Boost miel', 'status': 'draft', 'daily_budget_xof': 2000, 'total_budget_xof': 14000},
          ],
        }),
        _ => _ok(true),
      };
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
      home: const DiffusionScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('publier un produit : texte proposé, compte choisi, envoi', (tester) async {
    final calls = await _show(tester);
    expect(calls.where((c) => c.$1 == 'socialSources').single.$2, {'kind': 'product'});
    await tester.tap(find.byKey(const Key('df-content')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Miel de karité 500 g').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Récolté à Savè'), findsOneWidget);
    // Sans compte choisi : rien ne part.
    await tester.ensureVisible(find.byKey(const Key('df-send')));
    await tester.tap(find.byKey(const Key('df-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'socialCreatePost'), isEmpty);
    await tester.ensureVisible(find.byKey(const Key('df-ch-$_fb')));
    await tester.tap(find.byKey(const Key('df-ch-$_fb')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('df-send')));
    await tester.tap(find.byKey(const Key('df-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'socialCreatePost').single.$2, {
      'kind': 'product',
      'content_id': 'p1',
      'message': 'Miel de karité 500 g\n\nRécolté à Savè.',
      'image_url': 'https://img.test/m.jpg',
      'channels': [_fb],
      'at': null,
    });
  });

  testWidgets('historique : annuler ; comptes : webhook relié, clé montrée une seule fois', (tester) async {
    final calls = await _show(tester);
    await tester.tap(find.widgetWithText(Tab, 'Historique'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('df-cancel-$_post')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'socialCancelPost').single.$2, {'id': _post});

    await tester.tap(find.widgetWithText(Tab, 'Comptes'));
    await tester.pumpAndSettle();
    // Réseau pas encore réglé sur le serveur : grisé.
    expect(tester.widget<ActionChip>(find.byKey(const Key('df-connect-linkedin'))).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const Key('df-form-webhook')));
    await tester.tap(find.byKey(const Key('df-form-webhook')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('df-f-a')), 'Make');
    await tester.enterText(find.byKey(const Key('df-f-b')), 'https://hook.make.com/abc');
    await tester.tap(find.byKey(const Key('df-f-go')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'socialConnectForm').single.$2,
        {'network': 'webhook', 'name': 'Make', 'url': 'https://hook.make.com/abc'});
    expect(find.text('cle-une-seule-fois'), findsOneWidget);
  });

  testWidgets('automatique : valider avec le texte ; campagnes : envoyer pour accord', (tester) async {
    final calls = await _show(tester);
    await tester.tap(find.widgetWithText(Tab, 'Automatique'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('df-hit-yes-$_hit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('df-hit-msg-field')), 'Nouveau : miel de karité, récolte 2026');
    await tester.tap(find.byKey(const Key('df-hit-msg-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'socialRuleDecide').single.$2,
        {'hit_id': _hit, 'approve': true, 'message': 'Nouveau : miel de karité, récolte 2026'});

    await tester.tap(find.widgetWithText(Tab, 'Campagnes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('df-ad-submit-$_ad')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'adSubmit').single.$2, {'id': _ad});
    // Pas administrateur : pas d'accord possible sur sa propre campagne.
    expect(find.byKey(const Key('df-ad-ok-$_ad')), findsNothing);
  });
}
