// Boîtiers connectés natifs (parité du 28/12/2026) : membre, mesures et règles, équipe.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/hive_boxes.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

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
        return http.Response(jsonEncode({'ok': false, 'status': 409, 'error': fail[name]}), 409, headers: _json);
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


void main() {
  testWidgets('boîtiers fermés et aucun rucher équipé', (tester) async {
    await _show(tester, const HiveBoxesScreen(), {'hiveBoxMemberBoard': {'ready': true, 'enabled': false, 'monthly_price_xof': 0, 'apiaries': []}});
    expect(find.text('Les boîtiers connectés ne sont pas encore ouverts.'), findsOneWidget);
  });

  testWidgets('base pas à jour', (tester) async {
    await _show(tester, const HiveBoxesScreen(), {'hiveBoxMemberBoard': {'ready': false}});
    expect(find.textContaining('après la mise à jour de la base'), findsOneWidget);
  });

  for (final lang in ['fr', 'en']) {
    testWidgets('membre : devis à payer, abonnement, demande impossible tant qu\'une demande est ouverte ($lang)', (tester) async {
      await _show(tester, const HiveBoxesScreen(), {
        'hiveBoxMemberBoard': {
          'ready': true, 'enabled': true, 'monthly_price_xof': 2000,
          'apiaries': [
            {'apiary_id': 'a1', 'name': 'Rucher de Zinvié', 'state': 'active', 'boxes': 2, 'paid_until': '2027-01-20T00:00:00Z', 'payments': [],
             'request': {'id': 'r1', 'status': 'quoted', 'quote_xof': 30000}},
          ],
        },
      }, lang: lang);
      expect(find.byKey(const Key('hb-pay-r1')), findsOneWidget);
      expect(find.byKey(const Key('hb-cancel-r1')), findsOneWidget);
      expect(find.byKey(const Key('hb-sub-a1')), findsOneWidget);
      expect(find.byKey(const Key('hb-open-a1')), findsOneWidget);
      expect(find.byKey(const Key('hb-req-a1')), findsNothing);
      expect(find.textContaining(lang == 'fr' ? 'Essai offert jusqu' : 'Free trial until'), findsOneWidget);
    });
  }

  testWidgets('membre : demande de boîtiers, nombre obligatoire', (tester) async {
    final calls = await _show(tester, const HiveBoxesScreen(), {
      'hiveBoxMemberBoard': {'ready': true, 'enabled': true, 'monthly_price_xof': 2000, 'apiaries': [{'apiary_id': 'a1', 'name': 'R', 'state': 'none', 'boxes': 0, 'payments': []}]},
    });
    expect(tester.widget<FilledButton>(find.byKey(const Key('hb-req-a1'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('hb-n-a1')), '3');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hb-req-a1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'hiveBoxRequest').single.$2, {'apiary_id': 'a1', 'boxes': 3});
  });

  testWidgets('mesures refusées : message clair', (tester) async {
    await _show(tester, const HiveSpaceScreen(apiaryId: 'a1'), {}, fail: {'hiveOverview': 'forbidden'});
    expect(find.textContaining('Mesures réservées'), findsOneWidget);
  });

  testWidgets('mesures : boîtier, courbe, estimation, règles du propriétaire', (tester) async {
    final calls = await _show(tester, const HiveSpaceScreen(apiaryId: 'a1', name: 'Rucher'), {
      'hiveOverview': {
        'name': 'Rucher', 'is_owner': true, 'last_harvest': null,
        'boxes': [{'link_id': 'l1', 'name': 'Boîtier 1', 'silent': false, 'last_seen_at': '2026-12-28T08:00:00Z', 'last': {'weight_kg': 41.2},
                   'estimate': {'now_kg': 41.2, 'from_kg': 38.0, 'since': '2026-12-01T00:00:00Z'}}],
        'alerts': [], 'notes': [], 'proposals': [],
        'rules': [{'id': 'ru1', 'name': 'Chute de poids', 'active': true, 'trigger': 'message', 'conditions': [], 'actions': [{'kind': 'note', 'text': 'Vérifier'}], 'cooldown_minutes': 60, 'fires_7d': 2}],
      },
      'hiveReadings': [
        {'t': '2026-12-27T00:00:00Z', 'link_id': 'l1', 'weight_kg': 40.0},
        {'t': '2026-12-28T00:00:00Z', 'link_id': 'l1', 'weight_kg': 41.2},
      ],
    });
    expect(find.text('Boîtier 1'), findsWidgets);
    expect(find.byType(HiveChart), findsOneWidget);
    expect(find.textContaining('+3.2 kg'), findsOneWidget);
    expect(find.textContaining('Déclenchée 2 fois'), findsOneWidget);
    expect(calls.where((c) => c.$1 == 'hiveReadings').single.$2, {'apiary_id': 'a1', 'range': 'week'});
    await tester.tap(find.byKey(const Key('hs-rule-toggle-ru1')));
    await tester.pumpAndSettle();
    final saved = calls.where((c) => c.$1 == 'hiveOwnerRuleSave').single.$2;
    expect(saved['active'], false);
    expect(saved['cooldown_minutes'], 60);
    expect(saved['actions'], [{'kind': 'note', 'text': 'Vérifier'}]);
  });

  testWidgets('nouvelle règle : rien de pré-rempli, enregistrement bloqué puis corps complet', (tester) async {
    await _show(tester, const RuleFormScreen(apiaryId: 'a1'), {});
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('hs-r-save')));
    await tester.enterText(find.byKey(const Key('hs-r-name')), 'Batterie faible');
    await tester.enterText(find.byKey(const Key('hs-a-title-0')), 'Batterie');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull); // délai entre deux déclenchements non saisi
    await tester.enterText(find.byKey(const Key('hs-r-cooldown')), '120');
    await tester.tap(find.byKey(const Key('hs-add-c-threshold')));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull); // seuil non saisi
    await tester.enterText(find.byKey(const Key('hs-c-value-0')), '15');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
  });

  testWidgets('équipe (technicien) : ni réglages ni devis, pose possible', (tester) async {
    await _show(tester, const HiveBoxesTeamScreen(), {
      'hiveBoxTeamBoard': {
        'ready': true, 'is_admin': false, 'settings': {},
        'requests': [{'id': 'r1', 'status': 'paid', 'owner_name': 'Awa', 'apiary_name': 'Zinvié', 'apiary_id': 'a1', 'boxes': 2, 'quote_xof': 30000}],
        'apiaries': [], 'sub_issues': [],
      },
    });
    expect(find.byKey(const Key('hbt-save')), findsNothing);
    expect(find.byKey(const Key('hbt-quote-r1')), findsNothing);
    expect(find.byKey(const Key('hbt-install-r1')), findsOneWidget);
  });

  testWidgets('équipe (administration) : réglages vides bloqués, devis envoyé', (tester) async {
    final calls = await _show(tester, const HiveBoxesTeamScreen(), {
      'hiveBoxTeamBoard': {
        'ready': true, 'is_admin': true, 'settings': {'enabled': false, 'monthly_price_xof': 0, 'grace_days': 7, 'reminder_days': 3, 'trial_days': null},
        'requests': [{'id': 'r1', 'status': 'requested', 'owner_name': 'Awa', 'apiary_name': 'Zinvié', 'apiary_id': 'a1', 'boxes': 2}],
        'apiaries': [], 'sub_issues': [],
      },
    });
    expect(tester.widget<FilledButton>(find.byKey(const Key('hbt-save'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('hbt-quote-r1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('hbt-amount')), '30000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hbt-quote-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'hiveBoxQuote').single.$2, {'request_id': 'r1', 'amount_xof': 30000});
  });
}
