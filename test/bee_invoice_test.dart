// Factures des urgences abeilles : PDF fabriqué sur l'appareil, envoi d'un lieu public, partage d'un lieu privé, lien du payeur.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_bee_alerts.dart';
import 'package:corabeille/screens/bee_invoice.dart';
import 'package:corabeille/core/bee_report_pdf.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';
Map<String, dynamic>? _detail;
Object? _view;
int _puts = 0;

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.method == 'PUT') {
        _puts++;
        return http.Response('{}', 200, headers: _json);
      }
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'beeAlertBoard':
          return _ok({
            'items': [
              {'id': _id, 'code': 'UA-0042', 'city': 'Parakou', 'district': 'Zongo', 'status': 'a_assigner', 'danger': true, 'place_kind': 'unknown'},
            ],
          });
        case 'beeAlertProofUpload':
          return _ok({'path': 'proofs/$_id/0123456789abcdef0123456789abcdef.mp4', 'token': 'jeton', 'bucket': 'bee-alerts'});
        case 'beeAlertInvoicePrepare':
          return _ok({'invoice_number': 'FURG-2026-00012', 'amount': 15000, 'email': 'mairie@exemple.test', 'code': 'UA-0042', 'alert': _detail!['alert'], 'events': []});
        case 'beeAlertReportUpload':
          return _ok({'path': 'reports/$_id/0123456789abcdef0123456789abcdef.pdf', 'token': 'jeton', 'bucket': 'bee-reports'});
        case 'beeAlertInvoiceSend':
          return _ok({'invoice_number': 'FURG-2026-00012', 'email': 'mairie@exemple.test'});
        case 'beeAlertInvoiceView':
          return _ok(_view);
        case 'beeAlertSettings':
          return _ok({
            'settings': {'enabled': true, 'team_phone': '+22901000000', 'forces_auto': false, 'payout_grid': null, 'proof_days': 7},
            'services': [
              {'id': 's1', 'name': 'Caserne de Parakou', 'kind': 'pompiers', 'city': 'Parakou', 'active': true},
            ],
          });
        case 'beeAlertBodies':
          return _ok({
            'ready': true,
            'bodies': [
              {'id': 'b1', 'name': 'Mairie de Parakou', 'kind': 'commune', 'city': 'Parakou', 'active': true},
            ],
            'statements': [
              {'id': 'st1', 'body_id': 'b1', 'month': '2026-11', 'sent_at': '2026-12-01T08:00:00Z', 'paid_at': null},
            ],
          });
        case 'beeAlertDetail':
          if (_detail != null) return _ok(_detail!);
          return _ok({
            'staff': true,
            'alert': {'id': _id, 'code': 'UA-0042', 'status': 'assigne', 'city': 'Parakou', 'responder_id': 'r1', 'place_kind': 'public', 'media': []},
            'responders': [
              {'user_id': 'r1', 'name': 'Koffi', 'km': 2.5, 'phone': '+22901000001'},
              {'user_id': 'r2', 'name': 'Awa', 'km': 4.1, 'phone': null},
            ],
            'events': [
              {'kind': 'created', 'at': '2026-12-10T10:00:00Z', 'note': null},
            ],
            'payout': null,
            'services': [
              {'id': 's1', 'name': 'Caserne de Parakou', 'kind': 'pompiers', 'km': 1.2, 'phone': '+22901000009', 'whatsapp': null, 'email': null},
            ],
            'body': {
              'body': {'id': 'b1', 'name': 'Mairie de Parakou', 'price_xof': 15000},
              'chosen': false,
              'options': [
                {'id': 'b1', 'name': 'Mairie de Parakou', 'city': 'Parakou'},
              ],
            },
          });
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
  Map<String, dynamic> alert(String place, {Map<String, dynamic> extra = const {}}) => {
    'staff': true,
    'alert': {
      'id': _id, 'code': 'UA-0042', 'status': 'termine', 'kind': 'essaim', 'city': 'Parakou', 'place_kind': place,
      'price_xof': 15000, 'media': [], 'created_at': '2026-12-10T10:00:00Z', 'responder_report': 'Essaim retiré du manguier.', ...extra,
    },
    'events': [
      {'kind': 'created', 'at': '2026-12-10T10:00:00Z'},
      {'kind': 'statut', 'at': '2026-12-10T11:00:00Z', 'data': {'value': 'termine'}},
    ],
    'responders': [],
  };

  test('PDF : rapport puis facture, polices de la charte', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final s = S('fr');
    final d = {'invoice_number': 'FURG-2026-00012', 'code': 'UA-0042', 'amount': 15000, ...alert('public')};
    final lines = beeReportLines(s, d);
    expect(lines.first, ('Facture', 'FURG-2026-00012'));
    expect(lines.last, ('Montant', '15 000 F CFA'));
    expect(beeStepLines(s, d['events'] as List).last, endsWith('Étape : termine'));
    final bytes = await buildBeeReportPdf(s, d);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
  });

  testWidgets('lieu public : PDF fabriqué, déposé puis envoyé', (tester) async {
    _detail = alert('public');
    _puts = 0;
    debugBuildPdf = (_, _) async => Uint8List.fromList(List.filled(1234, 1));
    addTearDown(() => (_detail = null, debugBuildPdf = null));
    final calls = await _show(tester, const BeeAlertStaffDetail(id: _id));
    await tester.ensureVisible(find.byKey(const Key('bi-send')));
    await tester.tap(find.byKey(const Key('bi-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beeAlertReportUpload').single.$2, {'id': _id, 'size': 1234});
    expect(_puts, 1);
    expect(calls.where((c) => c.$1 == 'beeAlertInvoiceSend').single.$2, {'id': _id, 'path': 'reports/$_id/0123456789abcdef0123456789abcdef.pdf'});
    expect(find.text('Facture FURG-2026-00012 envoyée à mairie@exemple.test.'), findsOneWidget);
  });

  testWidgets('lieu privé : facture partagée en PDF', (tester) async {
    _detail = alert('private', extra: {'invoice_number': 'FURG-2026-00013', 'payer_name': 'Awa', 'paid_at': '2026-12-11T09:00:00Z'});
    Map<String, dynamic>? built;
    String? shared;
    debugBuildPdf = (_, d) async => (built = d, Uint8List.fromList([1, 2, 3])).$2;
    debugSharePdf = (_, name) async => shared = name;
    addTearDown(() => (_detail = null, debugBuildPdf = null, debugSharePdf = null));
    await _show(tester, const BeeAlertStaffDetail(id: _id));
    expect(find.text('Reçu et rapport en PDF'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('bi-share')));
    await tester.tap(find.byKey(const Key('bi-share')));
    await tester.pumpAndSettle();
    expect(shared, 'FURG-2026-00013.pdf');
    expect(built!['amount'], 15000);
    expect(built!['payer_name'], 'Awa');
    expect(built!['report'], 'Essaim retiré du manguier.');
  });

  testWidgets('lien du payeur : facture payée, reçu ; lien périmé', (tester) async {
    _view = {'code': 'UA-0042', 'kind': 'essaim', 'city': 'Parakou', 'invoice_number': 'FURG-2026-00013', 'amount': 15000, 'payer_name': 'Awa', 'paid_at': '2026-12-11T09:00:00Z', 'created_at': '2026-12-10T10:00:00Z', 'events': []};
    String? shared;
    debugBuildPdf = (_, _) async => Uint8List.fromList([1]);
    debugSharePdf = (_, name) async => shared = name;
    addTearDown(() => (_view = null, debugBuildPdf = null, debugSharePdf = null));
    const token = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ';
    await _show(tester, const BeeInvoiceScreen(token: token));
    expect(find.byKey(const Key('bi-pay')), findsNothing);
    await tester.tap(find.byKey(const Key('bi-pdf')));
    await tester.pumpAndSettle();
    expect(shared, 'FURG-2026-00013.pdf');
    expect(understandScan('https://corabeille.com/urgences/facture/$token').value, '/urgences/facture/$token');
  });

  testWidgets('lien du payeur périmé', (tester) async {
    _view = null;
    await _show(tester, const BeeInvoiceScreen(token: 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ'));
    expect(find.text("Ce lien n'est plus valable : utilisez le dernier lien reçu."), findsOneWidget);
  });
}
