// Caisse fiscale (0178) et preuves (0179) dans l'application : profil fiscal du producteur avec
// code de confirmation, profil verrouillé une fois envoyé, barème et preuves côté administration,
// dossier de preuve en PDF.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/proof_pdf.dart';
import 'package:corabeille/screens/bee_invoice.dart' show debugSharePdf;
import 'package:corabeille/screens/fees.dart';
import 'package:corabeille/screens/producer_fiscal.dart';
import 'package:corabeille/screens/staff_producer_fiscal.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _me = '00000000-0000-0000-0000-0000000000f1';

Map<String, dynamic> _home([Map<String, dynamic>? profile]) => {
  'profile': profile,
  'adjusted': false,
  'display_name': 'Ferme Exemple',
  'logo_url': null,
  'scales': [
    {
      'regime': 'reel',
      'taxes': [
        {'code': 'taxe_a', 'label': 'Taxe A', 'pct': 10, 'base': 'ht'},
      ],
    },
  ],
  'taxes': null,
  'mandate': {'version': 'mandat-2026-12-v1', 'text': "Texte du mandat d'exemple"},
  'journal': [
    {'seq': 2, 'created_at': '2026-12-14T20:00:00Z', 'action': 'update', 'source_table': 'producer_fiscal_profiles', 'before': {'status': 'draft'}, 'after': {'status': 'submitted'}, 'by': 'corabeille', 'context': {'role': 'admin'}, 'hash': 'b' * 64},
    {'seq': 1, 'created_at': '2026-12-14T19:00:00Z', 'action': 'insert', 'source_table': 'producer_fiscal_profiles', 'by': 'me', 'context': {'role': 'producer', 'code': true}, 'hash': 'a' * 64},
  ],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget child, Map<String, Object?> answers) async {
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
        case 'accountSendCode':
          return _ok({'sent': true, 'channel': 'phone', 'to': '+229 97 •• •• 00'});
        case 'accountVerifyCode':
          return _ok({'ticket': '11111111-1111-4111-8111-111111111111'});
      }
      return _ok(answers[name] ?? {'ok': true});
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
      home: Scaffold(body: child),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('charge utile, champs changés, barème', () {
    expect(fiscalPayload(regime: 'informel', legalName: ' Ferme ', ifu: '123'), {'regime': 'informel', 'legal_name': 'Ferme', 'documents': <String>[]});
    expect(fiscalPayload(regime: 'cooperative', legalName: 'Coop', ifu: '1234567890123', members: '12'),
        {'regime': 'cooperative', 'legal_name': 'Coop', 'ifu': '1234567890123', 'members_count': 12, 'documents': <String>[]});
    expect(changedKeys({'a': 1, 'b': 2}, {'a': 1, 'b': 3, 'c': 4}), ['b', 'c']);
    expect(taxPayload([
      {'code': ' TVA ', 'label': ' T ', 'pct': '18,5', 'base': 'ttc'},
      {'code': '', 'label': ''},
    ]), [
      {'code': 'tva', 'label': 'T', 'pct': 18.5, 'base': 'ttc'},
    ]);
  });

  test('dossier de preuve : chaîne, pièces, chronologie', () {
    final x = proofSections(S('fr'), {
      'generated_at': '2026-12-14T21:00:00Z',
      'producer': {'display_name': 'Ferme Exemple'},
      'fiscal': {'legal_name': 'Ferme Exemple SARL', 'regime': 'reel', 'ifu': '1234567890123'},
      'chain': {'ok': true, 'checked': 3},
      'documents': [
        {'uri': 'private-files/x/fiscal/ifu.pdf', 'sha256': 'd' * 64, 'registered_at': '2026-12-14T19:00:00Z'},
      ],
      'seals': [],
      'rows': [
        {'seq': 1, 'created_at': '2026-12-14T19:00:00Z', 'action': 'insert', 'source_table': 'producer_fiscal_profiles', 'context': {'role': 'producer', 'ip': '1.2.3.4', 'code': 't'}, 'actor_id': _me, 'prev_hash': '0' * 64, 'hash': 'e' * 64},
      ],
    });
    expect(x.name, 'Ferme Exemple');
    expect(x.chain, 'Chaîne intacte : 3 lignes contrôlées.');
    expect(x.docs.single, contains('ifu.pdf — SHA-256 ${'d' * 64}'));
    expect(x.entries.single.join(' '), contains('1.2.3.4'));
    expect(x.head.last.$2, 'Mandat non signé');
  });

  testWidgets('producteur : code demandé avant l\'enregistrement du profil', (tester) async {
    final calls = await _show(tester, const SingleChildScrollView(child: ProducerFiscalSection()), {'fiscalHome': _home()});
    await tester.tap(find.byKey(const Key('fx-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sans IFU (activité informelle)').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fx-ifu')), findsNothing);
    await tester.enterText(find.byKey(const Key('fx-legal')), 'Ferme Exemple');
    await tester.pump();
    await tester.tap(find.byKey(const Key('fx-save')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'fiscalSaveProfile'), isFalse);
    await tester.enterText(find.byKey(const Key('acc-code')), '123456');
    await tester.tap(find.byKey(const Key('acc-code-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'accountSendCode').single.$2, {'purpose': 'producer'});
    expect(calls.where((c) => c.$1 == 'fiscalSaveProfile').single.$2, {
      'ticket': '11111111-1111-4111-8111-111111111111',
      'profile': {'regime': 'informel', 'legal_name': 'Ferme Exemple', 'documents': <String>[]},
    });
    // Journal : l'équipe reste anonyme, ses propres actions confirmées par code.
    expect(find.textContaining('CORABEILLE'), findsWidgets);
    expect(find.textContaining('confirmé par code'), findsOneWidget);
  });

  testWidgets('producteur : profil envoyé verrouillé, mandat signé, taux', (tester) async {
    await _show(tester, const SingleChildScrollView(child: ProducerFiscalSection()), {
      'fiscalHome': _home({
        'producer_id': _me,
        'regime': 'reel',
        'legal_name': 'Ferme Exemple SARL',
        'ifu': '1234567890123',
        'documents': [],
        'status': 'submitted',
        'mandate_version': 'mandat-2026-12-v1',
        'mandate_signed_name': 'Nom Exemple',
        'mandate_accepted_at': '2026-12-14T20:00:00Z',
      }),
    });
    expect(find.text('Envoyé, en vérification'), findsOneWidget);
    expect(find.byKey(const Key('fx-save')), findsNothing);
    expect(find.byKey(const Key('fx-submit')), findsNothing);
    expect(find.byKey(const Key('fx-signed')), findsOneWidget);
    expect(find.text('Taxe A : 10 % sur le prix HT'), findsOneWidget);
  });

  testWidgets('administration : barème vide puis une taxe enregistrée', (tester) async {
    final calls = await _show(tester, const FiscalAdminTab(), {
      'fiscalBoard': {
        'scales': [
          for (final r in kRegimes) {'regime': r, 'taxes': []},
        ],
        'profiles': [],
        'mandate': {'version': 'v', 'text': 'x'},
      },
    });
    expect(find.text("Aucun profil fiscal pour l'instant."), findsOneWidget);
    await tester.tap(find.byKey(const Key('fxa-reel-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fxa-reel-code-0')), 'taxe_a');
    await tester.enterText(find.byKey(const Key('fxa-reel-label-0')), 'Taxe A');
    await tester.enterText(find.byKey(const Key('fxa-reel-pct-0')), '2,5');
    await tester.tap(find.byKey(const Key('fxa-save-reel')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fiscalScaleSave').single.$2, {
      'regime': 'reel',
      'taxes': [
        {'code': 'taxe_a', 'label': 'Taxe A', 'pct': 2.5, 'base': 'ht'},
      ],
    });
  });

  testWidgets('administration : preuves, chaîne intacte, export du dossier', (tester) async {
    String? shared;
    debugBuildProofPdf = (s, d) async => Uint8List.fromList([1, 2, 3]);
    debugSharePdf = (bytes, name) async => shared = name;
    addTearDown(() {
      debugBuildProofPdf = null;
      debugSharePdf = null;
    });
    final calls = await _show(tester, const ProofAdminTab(profiles: [{'user_id': _me, 'display_name': 'Ferme Exemple'}]), {
      'proofCheck': {
        'chain': {'ok': true, 'checked': 12},
        'seals': [
          {'day': '2026-12-13', 'last_seq': 10, 'seal_hash': 'c' * 64, 'chain_ok': true, 'sent_at': '2026-12-14T23:20:00Z'},
        ],
        'context_reaches_database': true,
        'certified': {'certified_enabled': false},
      },
      'proofJournal': {'rows': []},
      'proofExport': {'producer': {'display_name': 'Ferme Exemple'}, 'chain': {'ok': true, 'checked': 12}, 'rows': [], 'documents': [], 'seals': []},
    });
    expect(find.text('Chaîne intacte : 12 lignes contrôlées.'), findsOneWidget);
    expect(find.text('Le contexte du serveur arrive bien dans la base.'), findsOneWidget);
    expect(find.text('envoyé'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pfa-export')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'proofExport').single.$2, {'producer_id': _me});
    expect(shared, 'dossier-preuve-ferme-exemple.pdf');
  });

  testWidgets('administration : chaîne rompue signalée', (tester) async {
    await _show(tester, const ProofAdminTab(profiles: []), {
      'proofCheck': {'chain': {'ok': false, 'broken_at': 7, 'reason': 'content'}, 'seals': [], 'context_reaches_database': false, 'certified': null},
    });
    expect(find.text('ALERTE : chaîne rompue à la ligne 7 (content).'), findsOneWidget);
    expect(find.textContaining("n'arrive pas dans la base"), findsOneWidget);
  });

  test('PDF réel fabriqué avec les polices de la charte', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bytes = await buildProofPdf(S('fr'), {'producer': {'display_name': 'Ferme'}, 'chain': {'ok': true, 'checked': 0}});
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('frais : charge utile', () {
    expect(
      feePayload({'code': ' Abo ', 'label': 'Abo', 'kind': 'subscription', 'trigger': 'period', 'calc': 'fixed', 'amount_xof': '2000', 'vat_pct': '', 'categories': <String>[], 'active': true}),
      {'code': 'abo', 'label': 'Abo', 'kind': 'subscription', 'trigger': 'period', 'calc': 'fixed', 'active': true, 'amount_xof': 2000, 'period': 'month', 'categories': <String>[]},
    );
  });

  testWidgets('frais : campagne choisie seulement après le code', (tester) async {
    final calls = await _show(tester, const SingleChildScrollView(child: ProducerFeesSection()), {
      'feeMine': {
        'fees': [
          {'id': 'a', 'label': 'Logistique', 'total_xof': 450, 'vat_xof': 0, 'status': 'due', 'created_at': '2026-12-14T10:00:00Z', 'reference': 'BL-12'},
        ],
        'campaigns': [
          {'id': '11111111-1111-4111-8111-111111111111', 'label': 'Campagne A', 'trigger': 'subscribe', 'calc': 'fixed', 'amount_xof': 5000},
        ],
        'rates': [],
      },
    });
    expect(find.textContaining('À retenir'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fe-choose-11111111-1111-4111-8111-111111111111')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'feeSubscribe'), isFalse);
    await tester.enterText(find.byKey(const Key('acc-code')), '123456');
    await tester.tap(find.byKey(const Key('acc-code-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'feeSubscribe').single.$2, {
      'ticket': '11111111-1111-4111-8111-111111111111',
      'fee_type_id': '11111111-1111-4111-8111-111111111111',
    });
  });

  testWidgets('frais : catalogue, création d\'un abonnement', (tester) async {
    final calls = await _show(tester, const SingleChildScrollView(child: FeesAdminSection()), {
      'feeBoard': {'types': [], 'fees': [], 'producers': []},
    });
    await tester.tap(find.byKey(const Key('fe-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fe-f-code')), 'abo_mois');
    await tester.enterText(find.byKey(const Key('fe-f-label')), 'Abonnement plateforme');
    await tester.tap(find.byKey(const Key('fe-f-trigger')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abonnement').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fe-f-amount_xof')), '2000');
    await tester.tap(find.byKey(const Key('fe-f-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'feeTypeSave').single.$2, {
      'code': 'abo_mois',
      'label': 'Abonnement plateforme',
      'kind': 'platform',
      'trigger': 'period',
      'calc': 'fixed',
      'active': false,
      'amount_xof': 2000,
      'period': 'month',
      'categories': <String>[],
    });
  });
}
