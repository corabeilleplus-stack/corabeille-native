// La Bourse CORABEILLE (27/12/2026) : page publique, fiche d'offre (avertissement, souscription fermée), « Ma
// bourse » (proposition avec règlement obligatoire), espace de l'équipe (onglets selon les droits du serveur),
// rubrique « Marchés » du Fil et liens du site.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/screens/bourse.dart';
import 'package:corabeille/screens/staff_bourse.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _o = '11111111-2222-4333-8444-555555555555';

const _overview = {
  'settings': {'spaces_open': true, 'subscriptions_open': false, 'resale_open': false},
  'offers': [
    {'id': _o, 'kind': 'apiary_share', 'title': 'Rucher de Togba', 'part_price_xof': 25000, 'total_parts': 100, 'left': 60, 'status': 'published', 'photos': []},
  ],
  'guarantee': 0,
  'spaces_under_contract': 2,
  'market': [
    {'id': 'l1', 'offer_id': _o, 'parts': 3, 'price_xof': 81000, 'unit_xof': 27000},
  ],
  'price_history': [],
};

Map<String, dynamic> _board(Map<String, bool> can) => {
  'me': 'moi',
  'can': can,
  'settings': {'spaces_open': true},
  'guarantee': 0,
  'spaces': [
    {'id': 's1', 'owner_id': 'p1', 'title': 'Champ de Zinvié', 'city': 'Zinvié', 'address': 'Gbétagbo', 'status': 'visit_planned', 'owner_name': 'Awa', 'owner_verified': false},
  ],
  'contracts': [],
  'shares': [],
  'offers': [
    {'id': 'o3', 'kind': 'hive', 'title': 'Ruches de Kpanroun', 'status': 'review', 'missing': ['info_sheet']},
  ],
  'subscriptions': [],
  'distributions': [],
  'lines': [],
  'trades': [],
  'claims': [],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {Map<String, Object> data = const {}}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      if (data.containsKey(name)) return _ok(data[name]!);
      if (name == 'bourseOverview') return _ok(_overview);
      return _ok({});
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('page publique : offre ouverte, marché, fonds de garantie', (tester) async {
    await _show(tester, const BourseScreen());
    expect(find.text('Rucher de Togba'), findsWidgets);
    expect(find.byKey(const Key('bo-offer-$_o')), findsOneWidget);
    expect(find.byKey(const Key('bo-l-l1')), findsOneWidget);
    expect(find.textContaining('juriste'), findsOneWidget);
  });

  testWidgets("fiche : avertissement en tête, souscription fermée tant que l'interrupteur est éteint", (tester) async {
    await _show(tester, const BourseOfferScreen(id: _o), data: {
      'bourseOffer': (_overview['offers']! as List).first as Object,
    });
    expect(find.byKey(const Key('bo-warning')), findsOneWidget);
    expect(find.textContaining('ne promet aucun rendement'), findsOneWidget);
    expect(find.byKey(const Key('bo-subscribe')), findsNothing);
    expect(find.text("La souscription n'est pas encore ouverte."), findsOneWidget);
  });

  testWidgets('Ma bourse : proposer un espace exige le règlement et une pièce', (tester) async {
    await _show(tester, const MyBourseScreen(), data: {
      'bourseMine': {'verified': null, 'spaces': [], 'contracts': [], 'shares': [], 'subscriptions': [], 'holdings': [], 'lines': [], 'listings': [], 'offers': []},
    });
    expect(find.byKey(const Key('bo-verified')), findsOneWidget);
    await tester.tap(find.byKey(const Key('bo-propose')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bo-p-title')), 'Champ familial');
    await tester.enterText(find.byKey(const Key('bo-p-address')), 'Derrière le marché');
    await tester.enterText(find.byKey(const Key('bo-p-city')), 'Zinvié');
    await tester.pump();
    final send = tester.widget<FilledButton>(find.byKey(const Key('bo-p-send')));
    expect(send.onPressed, isNull);
  });

  testWidgets('équipe, administration : tous les onglets, publication bloquée si la fiche est incomplète', (tester) async {
    await _show(tester, const StaffBourseScreen(), data: {
      'bourseStaffBoard': _board({'admin': true, 'accountant': true, 'ops': true, 'field': true}),
      'bourseTechnicians': [
        {'id': 't1', 'name': 'Kofi'},
      ],
    });
    for (final t in ['spaces', 'contracts', 'offers', 'money', 'claims', 'settings']) {
      expect(find.byKey(Key('sb-tab-$t')), findsOneWidget);
    }
    expect(find.byKey(const Key('sb-verify-s1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sb-tab-offers')));
    await tester.pumpAndSettle();
    final publish = tester.widget<FilledButton>(find.byKey(const Key('sb-publish-o3')));
    expect(publish.onPressed, isNull);
    await tester.ensureVisible(find.byKey(const Key('sb-tab-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sb-tab-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sb-sw-subscriptions_open')), findsOneWidget);
  });

  testWidgets("équipe, technicien de terrain : rapport de visite, ni argent ni réglages", (tester) async {
    await _show(tester, const StaffBourseScreen(), data: {
      'bourseStaffBoard': _board({'admin': false, 'accountant': false, 'ops': false, 'field': true}),
    });
    expect(find.byKey(const Key('sb-report-s1')), findsOneWidget);
    expect(find.byKey(const Key('sb-verify-s1')), findsNothing);
    expect(find.byKey(const Key('sb-tab-money')), findsNothing);
    expect(find.byKey(const Key('sb-tab-settings')), findsNothing);
  });

  testWidgets('Fil : rubrique « Marchés » avec les offres ouvertes et la revente', (tester) async {
    await _show(tester, const Scaffold(body: BourseMarketsSection()));
    expect(find.byKey(const Key('feed-market-$_o')), findsOneWidget);
    expect(find.byKey(const Key('feed-market-resale')), findsOneWidget);
  });

  test('liens du site vers la Bourse', () {
    expect(understandScan('https://corabeille.com/bourse').value, '/bourse');
    expect(understandScan('https://corabeille.com/bourse/offre/$_o').value, '/bourse/offre/$_o');
    expect(understandScan('https://corabeille.com/membre/bourse').value, '/ma-bourse');
  });

  test('textes de la Bourse en français et en anglais', () {
    final fr = S('fr');
    final en = S('en');
    for (final k in ['bo_title', 'bo_warning', 'bx_title', 'lg_t_bourse', 'lg_acceptBourse', 'bx_sw_resale_open']) {
      expect(fr.has(k), isTrue, reason: k);
      expect(en.t(k) != k, isTrue, reason: k);
    }
  });
}
