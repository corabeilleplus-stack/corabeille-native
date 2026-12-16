// e-MCF des producteurs (0193), comme sur le site : mandat par défaut ; dépôt du jeton après un
// code de confirmation, jeton jamais réaffiché ; profil non vérifié : pas de dépôt ;
// administration : état de chaque producteur et retour au mandat. Jetons fictifs seulement.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/producer_emcf.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, ListView, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _ticket = '11111111-1111-4111-8111-111111111111';
final _fakeToken = 'a' * 40;

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget child, Map<String, Object?> answers) async {
  tester.view.physicalSize = const Size(900, 2000);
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
      home: Scaffold(body: ListView(children: [child])),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('jeton plausible seulement', () {
    expect(plausibleToken(_fakeToken), isTrue);
    expect(plausibleToken('court'), isFalse);
    expect(plausibleToken('${'a' * 30} espace'), isFalse);
  });

  testWidgets('mandat → dépôt du jeton avec code ; le jeton n\'est pas réaffiché', (tester) async {
    final calls = await _show(
      tester,
      ProducerEmcfCard(code: (_) async => _ticket),
      {
        'pemcfMine': {'option': 'mandate', 'verified': true, 'has_ifu': true, 'legal_name': 'Rucher exemple', 'credential': null, 'platform_mode': 'test'},
        'pemcfConnect': {'option': 'own', 'mode': 'test'},
      },
    );
    expect(find.textContaining('pour Rucher exemple'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pemcf-connect')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('test DGI'));
    await tester.enterText(find.byKey(const Key('pemcf-token')), _fakeToken);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pemcf-continue')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'pemcfConnect').single.$2, {'ticket': _ticket, 'mode': 'test', 'token': _fakeToken});
    expect(find.text(_fakeToken), findsNothing);
  });

  testWidgets('propre e-MCF : NIM affiché, mode différent signalé, retour au mandat avec code', (tester) async {
    final calls = await _show(
      tester,
      ProducerEmcfCard(code: (_) async => _ticket),
      {
        'pemcfMine': {
          'option': 'own',
          'verified': true,
          'has_ifu': true,
          'legal_name': 'Rucher exemple',
          'credential': {'mode': 'production', 'nim': 'TS02', 'checked_at': '2026-12-16T10:00:00Z'},
          'platform_mode': 'test',
        },
      },
    );
    expect(find.textContaining('NIM TS02'), findsOneWidget);
    expect(find.textContaining('facturées par mandat en attendant'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pemcf-mandate-btn')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'pemcfUseMandate').single.$2, {'ticket': _ticket});
  });

  testWidgets('profil non vérifié : pas de dépôt possible', (tester) async {
    await _show(tester, const ProducerEmcfCard(), {
      'pemcfMine': {'option': 'mandate', 'verified': false, 'has_ifu': false, 'credential': null, 'platform_mode': 'off'},
    });
    expect(find.byKey(const Key('pemcf-connect')), findsNothing);
    expect(find.textContaining('doit être vérifié'), findsOneWidget);
  });

  testWidgets('administration : état de chaque producteur, retour au mandat', (tester) async {
    final calls = await _show(tester, const EmcfProducersAdmin(), {
      'pemcfBoard': [
        {'producer_id': 'p2', 'legal_name': 'Rucher exemple', 'status': 'verified', 'emcf_option': 'own', 'credential': {'mode': 'test', 'nim': 'TS02'}, 'failed_invoices': 1},
        {'producer_id': 'p1', 'legal_name': 'Coopérative exemple', 'status': 'verified', 'emcf_option': 'mandate', 'credential': null, 'failed_invoices': 0},
      ],
    });
    expect(find.textContaining('Propre e-MCF (test DGI), NIM TS02'), findsOneWidget);
    expect(find.textContaining('1 facture(s) en échec'), findsOneWidget);
    expect(find.byKey(const Key('pemcf-mandate-p1')), findsNothing);
    await tester.tap(find.byKey(const Key('pemcf-mandate-p2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'pemcfUseMandate').single.$2, {'producer_id': 'p2'});
  });
}
