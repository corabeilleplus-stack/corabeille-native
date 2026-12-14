// Dossier d'un producteur côté équipe : visite planifiée, compte rendu, Mobile Money, réputation ;
// côté technicien : visites à faire.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_producer_dossier.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SingleChildScrollView, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _p = '33333333-2222-4333-8444-555555555555';
String _status = 'visit_planned';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'producersBoard':
          return _ok({
            'is_admin': true,
            'scope': 'full',
            'technicians': [
              {'id': 't1', 'full_name': 'Koffi Technicien'},
            ],
            'profiles': [
              {
                'user_id': _p, 'display_name': 'Rachidi', 'status': _status, 'farm_name': 'Rucher de Nikki', 'locality': 'Nikki',
                'categories': ['ruche'], 'practices': 'Pas de traitement chimique.', 'documents': ['producers/a.pdf'],
                'momo_operator': 'mtn', 'momo_number': '+22997000000',
              },
            ],
            'links': [
              {'producer_id': _p, 'product_id': 'x'},
            ],
            'sales': [
              {'producer_id': _p, 'status': 'due', 'net_xof': 12000},
            ],
          });
        case 'producerReputationStaff':
          return _ok({
            'rating': 4.5, 'reviews': 2, 'sales': 9, 'left': 3, 'quota': 5, 'can_hide': true, 'can_rate': true,
            'items': [
              {'id': 'r1', 'rating': 5, 'author': 'Awa', 'created_at': '2026-12-01T10:00:00Z', 'comment': 'Très bon miel'},
            ],
            'history': [],
          });
        case 'producerVisitsForTechnician':
          return _ok([
            {'user_id': _p, 'display_name': 'Rachidi', 'locality': 'Nikki', 'categories': ['ruche'], 'practices': 'Bio', 'due_at': '2026-12-20T08:00:00Z'},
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('dossier : compte rendu de visite avec la grille de référence', (tester) async {
    _status = 'visit_planned';
    final calls = await _show(tester, const ProducerDossierScreen(producerId: _p));
    expect(find.text('Rucher de Nikki'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pdo-record')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pv-ok-0')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('pv-save')));
    await tester.tap(find.byKey(const Key('pv-save')));
    await tester.pumpAndSettle();
    final v = calls.where((c) => c.$1 == 'producerRecordVisit').single.$2;
    expect(v['producer_id'], _p);
    expect(v['result'], 'favorable');
    final grid = v['grid'] as List;
    expect(grid.length, 9);
    expect(grid.first, {'critere': kVisitGrid.first, 'ok': true});
  });

  testWidgets('dossier vérifié : Mobile Money, avis masqué avec motif, note de l\'administration', (tester) async {
    _status = 'verified';
    final calls = await _show(tester, const ProducerDossierScreen(producerId: _p));
    expect(find.text('4.5/5 sur 2 avis'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pdo-momo-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pdo-momo-number')), '+22996000000');
    await tester.tap(find.byKey(const Key('pdo-momo-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerAdminUpdate').single.$2, {
      'producer_id': _p,
      'values': {'momo_operator': 'mtn', 'momo_number': '+22996000000'},
    });
    await tester.ensureVisible(find.byKey(const Key('rep-hide-r1')));
    await tester.tap(find.byKey(const Key('rep-hide-r1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rep-hide-reason')), 'Propos injurieux');
    await tester.pump();
    await tester.tap(find.byKey(const Key('rep-hide-reason-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerReviewHide').single.$2, {'review_id': 'r1', 'hidden': true, 'reason': 'Propos injurieux'});
    await tester.ensureVisible(find.byKey(const Key('rep-star-4')));
    await tester.tap(find.byKey(const Key('rep-star-4')));
    await tester.enterText(find.byKey(const Key('rep-rate-note')), 'Dépôts toujours à l\'heure');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('rep-rate')));
    await tester.tap(find.byKey(const Key('rep-rate')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerAdminRate').single.$2, {'producer_id': _p, 'rating': 4, 'note': 'Dépôts toujours à l\'heure'});
  });

  testWidgets('technicien : visite à faire et compte rendu', (tester) async {
    await _show(tester, const Scaffold(body: SingleChildScrollView(child: ProducerVisitsSection())));
    expect(find.text('Visites de producteurs à faire'), findsOneWidget);
    expect(find.byKey(const Key('pv-report-$_p')), findsOneWidget);
  });
}
