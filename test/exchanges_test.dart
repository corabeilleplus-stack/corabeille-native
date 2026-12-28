// Centre d'échanges natif (parité du 28/12/2026).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_exchanges.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, OutlinedButton;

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





const _board = {
  'ready': true, 'key_ready': true,
  'links': [{'id': 'l1', 'name': 'Balance Zinvié', 'kind': 'hive_sensor', 'apiary_name': 'Zinvié', 'status': 'pending', 'today_in': 0, 'daily_limit': 500}],
  'apiaries': [{'id': 'a1', 'name': 'Zinvié'}],
  'event_types': [{'key': 'order.paid', 'label': 'Commande payée', 'builtin': true}, {'key': 'custom.ruche_lourde', 'label': 'Ruche lourde', 'builtin': false}],
};

void main() {
  for (final lang in ['fr', 'en']) {
    testWidgets('raccordements : liste et secret montré une seule fois ($lang)', (tester) async {
      final calls = await _show(tester, const StaffExchangesScreen(), {
        'exchangesBoard': _board,
        'exchangeRulesBoard': {'ready': true, 'rules': [], 'staff': [], 'fires': []},
        'exchangeNewSecret': {'secret': 'cbs_essai_affiche_une_fois', 'hint': 'cbs_', 'version': 1},
      }, lang: lang);
      expect(find.textContaining('Balance Zinvié'), findsOneWidget);
      await tester.tap(find.byKey(const Key('xc-secret-l1')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'exchangeNewSecret').single.$2, {'id': 'l1'});
      expect(find.byKey(const Key('xc-secret')), findsOneWidget);
      await tester.tap(find.byKey(const Key('xc-secret-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('xc-secret')), findsNothing);
    });
  }

  testWidgets('clé serveur absente : pas de secret possible', (tester) async {
    await _show(tester, const StaffExchangesScreen(), {'exchangesBoard': {..._board, 'key_ready': false}});
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('xc-secret-l1'))).onPressed, isNull);
  });

  testWidgets('nouveau raccordement : rucher et limite à saisir', (tester) async {
    await _show(tester, const ExchangeLinkFormScreen(apiaries: [{'id': 'a1', 'name': 'Zinvié'}]), {});
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('xc-f-save')));
    await tester.enterText(find.byKey(const Key('xc-f-name')), 'Balance 2');
    await tester.enterText(find.byKey(const Key('xc-f-limit')), '500');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull); // rucher non choisi
  });

  testWidgets('nouvelle règle : éteinte, rien de pré-rempli, destinataire exigé', (tester) async {
    await _show(tester, const ExchangeRuleFormScreen(links: [], staff: []), {});
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('xc-r-save')));
    await tester.enterText(find.byKey(const Key('xc-r-name')), 'Ruche lourde');
    await tester.enterText(find.byKey(const Key('xc-r-cooldown')), '60');
    await tester.tap(find.byKey(const Key('xc-add-a-alert')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('xc-a-title-0')), 'Récolte possible');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull);
    await tester.tap(find.byKey(const Key('xc-a-role-0-field_technician')));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
  });

  test('règle : portée par type, silence sans conditions', () {
    final p = exchangeRulePayload({'name': 'Muet', 'trigger': 'silence', 'silence_hours': 6, 'link_kind': 'hive_sensor', 'conditions': [{'kind': 'x'}], 'actions': [], 'cooldown_minutes': 60});
    expect(p['conditions'], isEmpty);
    expect(p['link_kind'], 'hive_sensor');
    expect(p['msg_type'], isNull);
    expect(p['active'], false);
  });
}
