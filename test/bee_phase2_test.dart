// Urgence Abeille phase 2 (0198–0199) dans l'application, comme sur le site : rapport
// d'inspection de l'intervenant, approbation (refus motivé), « Mes ruches de quarantaine »
// (demande acceptée, ruche prête, scan avec position), lien des QR de ruches. Valeurs d'exemple.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/screens/bee_phase2.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, Object?> answers) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      return _ok(answers[name]);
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


Widget _section({required String status, required bool responder, required bool staff}) => Scaffold(
      body: SingleChildScrollView(
        child: BeePhase2Section(alertId: 'a1', status: status, isResponder: responder, staff: staff),
      ),
    );

void main() {
  test('code de ruche lu dans un QR, lien ouvert dans l\'application', () {
    expect(hiveCodeFrom('https://corabeille.com/urgences/ruches?qr=QR-AB12CD'), 'QR-AB12CD');
    expect(hiveCodeFrom('qr-xy9'), isNull);
    expect(understandScan('https://corabeille.com/urgences/ruches?qr=qr-ab12cd').value, '/urgences/ruches?qr=QR-AB12CD');
  });

  testWidgets('intervenant sur place : rapport d\'inspection complet avant envoi', (tester) async {
    final calls = await _show(tester, _section(status: 'sur_place', responder: true, staff: false), {
      'beeP2Board': {'phase': null, 'enabled': true, 'checklist': [], 'can_approve': false, 'plans': []},
      'beeP2InspectionSubmit': {'phase': 'questions'},
    });
    expect(find.byKey(const Key('p2-section')), findsOneWidget);
    for (final k in ['position', 'taille', 'hauteur', 'situation', 'age']) {
      await tester.enterText(find.byKey(Key('p2-c-$k')), 'valeur $k');
    }
    await tester.enterText(find.byKey(const Key('p2-report')), 'Essaim installé sous la toiture');
    await tester.pump();
    await tester.tap(find.byKey(const Key('p2-insp-send')));
    await tester.pumpAndSettle();
    final sent = calls.firstWhere((c) => c.$1 == 'beeP2InspectionSubmit').$2;
    expect((sent['colony'] as Map)['age'], 'valeur age');
    expect(sent.containsKey('standard'), isFalse);
  });

  testWidgets('phase 2 éteinte : rien pour l\'intervenant', (tester) async {
    await _show(tester, _section(status: 'sur_place', responder: true, staff: false), {
      'beeP2Board': {'phase': null, 'enabled': false, 'checklist': [], 'can_approve': false, 'plans': []},
    });
    expect(find.byKey(const Key('p2-section')), findsNothing);
  });

  testWidgets('approbateur : refus sans motif bloqué, approbation envoyée', (tester) async {
    final calls = await _show(tester, _section(status: 'sur_place', responder: false, staff: true), {
      'beeP2Board': {
        'phase': 'approbation',
        'enabled': true,
        'can_approve': true,
        'plans': [
          {
            'id': 'p1', 'version': 1, 'status': 'proposed', 'source': 'ai', 'summary': 'Capture simple',
            'tasks': [], 'items': [], 'total_xof': 20000, 'dispatch': 'same', 'needs_quarantine': false,
            'required_approvals': 1, 'pay_required': false, 'approvals': [],
          },
        ],
      },
      'beeP2PlanDecide': {'status': 'approved'},
    });
    expect(find.byKey(const Key('p2-plan')), findsOneWidget);
    await tester.tap(find.byKey(const Key('p2-reject')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeP2PlanDecide'), isEmpty);
    await tester.tap(find.byKey(const Key('p2-approve')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'beeP2PlanDecide').$2, {'plan_id': 'p1', 'decision': 'approve'});
  });

  testWidgets('détenteur : accepte la demande, ruche prête, scan avec position', (tester) async {
    final calls = await _show(
      tester,
      QuarantineHivesScreen(position: () async => (lat: 6.37, lng: 2.39)),
      {
        'beeP2MyHives': {
          'hives': [
            {'id': 'h1', 'code': 'QR-AB12CD', 'status': 'available', 'acquisition': 'vente', 'holder_confirmed_at': '2026-12-16T09:00:00Z', 'ready': false},
          ],
          'requests': [
            {'id': 'r1', 'status': 'pending', 'site_km': 1.2, 'deadline_at': null, 'alert': {'code': 'URG-AAAAAA'}},
          ],
          'active': [],
        },
        'beeP2QuarantineAnswer': {'status': 'accepted'},
        'beeP2HiveReady': {'ready': true},
        'beeP2HiveScan': {'hive': 'QR-AB12CD', 'action': 'vue'},
      },
    );
    await tester.tap(find.byKey(const Key('p2-accept')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'beeP2QuarantineAnswer').$2, {'request_id': 'r1', 'accept': true});
    await tester.tap(find.byKey(const Key('p2-ready-QR-AB12CD')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'beeP2HiveReady').$2, {'hive_id': 'h1', 'ready': true});
    await tester.enterText(find.byKey(const Key('p2-code')), 'qr-ab12cd');
    await tester.tap(find.byKey(const Key('p2-scan')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'beeP2HiveScan').$2, {'code': 'QR-AB12CD', 'lat': 6.37, 'lng': 2.39});
  });
}
