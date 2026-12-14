// Réglages producteurs, suite : produits réservés, zones (palier, plafond, type), pièces,
// parrainage ; conflit de zone dans un dossier avec exception motivée.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/settings_producers_more.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show BuildContext, Column, Key, SingleChildScrollView, StatelessWidget, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _p = '33333333-2222-4333-8444-555555555555';
const _t = '55555555-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'producerReservedGet':
          return _ok({'categories': ['ruche'], 'words': ['miel']});
        case 'producerZoneBoard':
          return _ok({
            'settings': {'default_km': 10, 'tiers': []},
            'communes': [
              {'name': 'Nikki', 'departement': 'Borgou'},
            ],
            'departements': ['Borgou'],
            'types': [
              {'id': _t, 'label': 'Miel de karité', 'category': 'ruche', 'active': true, 'waiting': 2, 'zones': [], 'quotas': []},
            ],
          });
        case 'producerComplianceGet':
          return _ok({'ready': true, 'required': ['ifu'], 'alert_days': 30});
        case 'producerReferralSettingsGet':
          return _ok({'ready': true, 'base': 2, 'tiers': []});
        case 'producerZoneConflicts':
          return _ok([
            {'kind': 'zone', 'type': 'Miel de karité', 'type_id': _t, 'reach_km': 10},
          ]);
      }
      return _ok({'ok': true});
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
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('produits réservés et pièces obligatoires', (tester) async {
    final calls = await _show(tester, const Column2());
    await tester.tap(find.byKey(const Key('spm-res-agricole')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('spm-res-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerReservedSave').single.$2, {
      'categories': ['ruche', 'agricole'],
      'words': ['miel'],
    });
    await tester.tap(find.byKey(const Key('spm-req-identite')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('spm-comp-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerComplianceSave').single.$2, {
      'producer_required_docs': ['ifu', 'identite'],
      'producer_doc_alert_days': 30,
    });
  });

  testWidgets('zones : plafond par département', (tester) async {
    final calls = await _show(tester, const ZoneAdminSettings());
    expect(find.text("2 en liste d'attente"), findsOneWidget);
    await tester.tap(find.text('Commune').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bénin').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'TextField').last, '3');
    await tester.pump();
    await tester.tap(find.byKey(const Key('spm-quota-$_t')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerQuotaSave').single.$2, {'type_id': _t, 'level': 'pays', 'zone': null, 'max': 3});
  });

  testWidgets('dossier : exception de zone motivée', (tester) async {
    final calls = await _show(tester, const DossierZoneConflicts(producerId: _p));
    expect(find.textContaining('dans un rayon de 10 km'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('zone-reason')), 'Production complémentaire, autre floraison');
    await tester.pump();
    await tester.tap(find.byKey(const Key('zone-grant-$_t')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerZoneException').single.$2, {
      'producer_id': _p,
      'type_id': _t,
      'reason': 'Production complémentaire, autre floraison',
    });
  });
}

class Column2 extends StatelessWidget {
  const Column2({super.key});
  @override
  Widget build(BuildContext context) => const Column(children: [ReservedProductsSettings(), ComplianceSettingsSection()]);
}
