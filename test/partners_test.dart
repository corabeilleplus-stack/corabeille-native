// Réseaux et partenaires natifs (parité du 28/12/2026).
import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_partners.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, MaterialPageRoute, Navigator, NavigatorState, SwitchListTile;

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


const _p = {
  'id': 'p1', 'name': 'Coopérative du Zou', 'type': 'network', 'partnership_type': 'technical', 'status': 'active', 'is_featured': false,
  'show_on_website': false, 'city': 'Bohicon', 'country': 'Bénin', 'contact_name': 'Awa', 'contact_email': 'awa@zou.bj', 'website': 'https://zou.bj', 'logo_url': '',
};

void main() {
  test('adresse web complétée', () {
    expect(withScheme('www.zou.bj'), 'https://www.zou.bj');
    expect(withScheme('javascript:alert(1)'), 'javascript:alert(1)');
  });

  for (final lang in ['fr', 'en']) {
    testWidgets('liste, compteurs et rubrique publique réservée à l\'administration ($lang)', (tester) async {
      await _show(tester, const StaffPartnersScreen(), {
        'partnersStaffList': {'items': [_p, {..._p, 'id': 'p2', 'name': 'ONG Miel', 'type': 'ngo', 'status': 'pending'}]},
        'partnersPageSettings': {'ready': true, 'enabled': false, 'can_switch': false},
      }, lang: lang);
      expect(find.text('Coopérative du Zou'), findsOneWidget);
      expect(find.textContaining(lang == 'fr' ? 'Actifs : 1' : 'Active: 1'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('pt-page'))).onChanged, isNull);
    });
  }

  testWidgets('recherche et publication en un geste (seul le champ changé)', (tester) async {
    final calls = await _show(tester, const StaffPartnersScreen(), {
      'partnersStaffList': {'items': [_p, {..._p, 'id': 'p2', 'name': 'ONG Miel'}]},
      'partnersPageSettings': {'ready': true, 'enabled': true, 'can_switch': true},
    });
    await tester.enterText(find.byKey(const Key('pt-search')), 'miel');
    await tester.pumpAndSettle();
    expect(find.text('Coopérative du Zou'), findsNothing);
    await tester.tap(find.byKey(const Key('pt-publish-p2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'businessCommand').single.$2,
        {'entity': 'Partner', 'action': 'update', 'id': 'p2', 'values': {'show_on_website': true}});
  });

  testWidgets('fiche : nom obligatoire, adresse complétée, modification limitée aux changements', (tester) async {
    Map<String, dynamic>? result;
    await _show(tester, const PartnerFormScreen(partner: _p), {});
    await tester.enterText(find.byKey(const Key('pt-f-city')), 'Abomey');
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(nav.push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => const PartnerFormScreen())).then((v) => result = v));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pt-f-save')).last);
    await tester.pumpAndSettle();
    expect(find.text('Le nom est obligatoire.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pt-f-name')).last, 'Réseau Apis');
    await tester.enterText(find.byKey(const Key('pt-f-website')).last, 'www.apis.bj');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pt-f-save')).last);
    await tester.pumpAndSettle();
    expect(result?['name'], 'Réseau Apis');
    expect(result?['website'], 'https://www.apis.bj');
    expect(result?['country'], '');
  });
}
