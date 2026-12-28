// Pilotage natif (parité du 28/12/2026) : statistiques, profils apiculteurs.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_beekeepers.dart';
import 'package:corabeille/screens/staff_stats.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Builder, Key, SizedBox, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, TextButton;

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

const _stats = {
  'period': {'from': '2026-11-29T00:00:00Z', 'to': '2026-12-28T23:00:00Z', 'days': 30},
  'suggestions': [{'level': 'alerte', 'text': 'Trois produits sont en rupture.'}],
  'sales': {
    'revenue_xof': 150000, 'prev_revenue_xof': 100000, 'paid_orders': 12, 'prev_paid_orders': 10, 'avg_basket_xof': 12500, 'prev_avg_basket_xof': 10000,
    'unpaid_orders': 2, 'paid_share': 86, 'refunds_validated': null, 'top_products': [{'name': 'Miel 500 g', 'quantity': 20, 'revenue_xof': 80000}],
    'series': [{'k': '2026-12-27', 'v': 5000}, {'k': '2026-12-28', 'v': 7000}], 'series_unit': 'day',
  },
  'contacts': {'new': 4, 'prev_new': 2, 'total': 40, 'sources': {'site': 3}, 'stages': {'client': 5}},
};

void main() {
  for (final lang in ['fr', 'en']) {
    testWidgets('statistiques : sections reçues, évolution, suggestions ($lang)', (tester) async {
      final calls = await _show(tester, const StaffStatsScreen(), {'statsAnalysis': _stats}, lang: lang);
      expect(calls.single.$2, {'preset': '30d'});
      expect(find.text('Trois produits sont en rupture.'), findsOneWidget);
      expect(find.text(lang == 'fr' ? 'Ventes' : 'Sales'), findsOneWidget);
      expect(find.text('▲ 50 %'), findsOneWidget);
      expect(find.text('Miel 500 g'), findsOneWidget);
      expect(find.text(lang == 'fr' ? 'Fidélisé' : 'Loyal'), findsNothing);
      expect(find.text(lang == 'fr' ? 'Client' : 'Customer'), findsOneWidget);
      expect(find.byKey(const Key('st-csv')), findsOneWidget);
    });
  }

  testWidgets('statistiques : autre période demandée au serveur', (tester) async {
    final calls = await _show(tester, const StaffStatsScreen(), {'statsAnalysis': _stats});
    await tester.tap(find.byKey(const Key('st-p-7d')));
    await tester.pumpAndSettle();
    expect(calls.last.$2, {'preset': '7d'});
  });

  testWidgets('statistiques : CSV des totaux affichés', (tester) async {
    late String csv;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(builder: (context) {
      csv = statsCsv(statSections(context, _stats));
      return const SizedBox();
    }),
    ));
    expect(csv, contains('Ventes;Revenu encaissé;150000;100000'));
    expect(csv, contains('Produits les plus vendus : Miel 500 g;20;'));
  });

  testWidgets('statistiques refusées : message du serveur', (tester) async {
    await _show(tester, const StaffStatsScreen(), {}, fail: {'statsAnalysis': "Statistiques réservées à l'équipe."});
    expect(find.textContaining('Statistiques réservées'), findsOneWidget);
  });

  testWidgets('apiculteur à rucher : valider bloqué sans visite, refus exige un motif', (tester) async {
    final calls = await _show(tester, const StaffBeekeepersScreen(), {
      'beekeeperBoard': {
        'can_visit': true,
        'items': [
          {'user_id': 'u1', 'status': 'pending', 'basis': 'rucher', 'hive_count': 4, 'lat': 6.5, 'lng': 2.4, 'submitted_at': '2026-12-20T10:00:00Z',
           'person': {'full_name': 'Awa', 'phone': '+22990000000'}, 'photos': [], 'documents': []},
        ],
      },
    });
    expect(tester.widget<FilledButton>(find.byKey(const Key('bkr-validate-u1'))).onPressed, isNull);
    expect(tester.widget<TextButton>(find.byKey(const Key('bkr-reject-u1'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('bkr-note-u1')), 'Ruches vues, en bon état');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bkr-visit-u1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beekeeperConfirmVisit').single.$2, {'user_id': 'u1', 'note': 'Ruches vues, en bon état'});
  });

  testWidgets('apiculteur par formation : validation directe ; responsable académique sans visite', (tester) async {
    final calls = await _show(tester, const StaffBeekeepersScreen(), {
      'beekeeperBoard': {
        'can_visit': false,
        'items': [{'user_id': 'u2', 'status': 'pending', 'basis': 'formation', 'submitted_at': '2026-12-20T10:00:00Z', 'person': {'full_name': 'Koffi'}, 'photos': [], 'documents': []}],
      },
    }, lang: 'en');
    expect(find.byKey(const Key('bkr-visit-u2')), findsNothing);
    await tester.tap(find.byKey(const Key('bkr-validate-u2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beekeeperReview').single.$2, {'user_id': 'u2', 'decision': 'validated'});
  });
}
