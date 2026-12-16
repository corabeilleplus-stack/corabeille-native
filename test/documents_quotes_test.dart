// Mes documents (0186) et devis des services (0189), comme sur le site : documents de la personne
// avec PDF par lien court ; devis : liste filtrée, brouillon dont l'échéancier doit faire le total,
// envoi, règlement noté (administration ou comptable), rapport (technicien), clôture.
// Valeurs d'exemple seulement.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/my_documents.dart';
import 'package:corabeille/screens/staff_quotes.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, Text;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Map<String, dynamic> _board({bool edit = true, bool field = true, bool cash = true, bool admin = true}) => {
  'can_edit': edit,
  'can_field': field,
  'can_cash': cash,
  'is_admin': admin,
  'settings': {'enabled': true},
  'quotes': [
    {
      'id': 'q1',
      'number': 'DEV-2026-000001',
      'kind': 'diagnostic',
      'status': 'accepted',
      'client_kind': 'person',
      'client_name': 'Client exemple',
      'client_phone': '+22901970000000',
      'title': 'Diagnostic de rucher',
      'lines': [
        {'label': 'Visite', 'qty': 1, 'unit_xof': 25000},
      ],
      'total_xof': 25000,
      'installments': [
        {'id': 'i1', 'seq': 1, 'label': 'Paiement unique', 'amount_xof': 25000, 'paid_at': null},
      ],
    },
    {
      'id': 'q2',
      'number': null,
      'kind': 'training',
      'status': 'draft',
      'client_kind': 'organisation',
      'client_name': 'Référent',
      'client_company': 'Coopérative exemple',
      'client_email': 'contact@coop-exemple.bj',
      'title': 'Formation sur mesure',
      'lines': [
        {'label': 'Journée', 'qty': 2, 'unit_xof': 50000},
      ],
      'total_xof': 100000,
      'installments': [
        {'id': 'i2', 'seq': 1, 'label': 'Paiement unique', 'amount_xof': 100000},
      ],
    },
    {'id': 'q3', 'number': 'DEV-2026-000002', 'kind': 'fieldwork', 'status': 'done', 'title': 'Travaux clos', 'total_xof': 1, 'lines': [], 'installments': []},
  ],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {Map<String, dynamic>? board}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      switch (name) {
        case 'myDocuments':
          return _ok([
            {'id': 'd1', 'series': 'FDP', 'number': 'FDP-2026-000003', 'title': 'Novembre 2026', 'amount_xof': 85000, 'issued_at': '2026-12-01T10:00:00Z', 'status': 'issued', 'has_pdf': true},
            {'id': 'd2', 'series': 'REC', 'number': 'REC-2026-000010', 'title': 'Commande', 'issued_at': '2026-12-02T10:00:00Z', 'status': 'paid', 'has_pdf': false},
          ]);
        case 'documentPdfUrl':
          return _ok({'url': 'https://stockage.exemple/doc.pdf?token=x'});
        case 'quotesBoard':
          return _ok(board ?? _board());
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
  testWidgets('mes documents : liste, PDF ouvert par lien court, PDF en préparation', (tester) async {
    final opened = <String>[];
    final calls = await _show(tester, MyDocumentsScreen(opener: (u) async => opened.add(u)));
    expect(find.text('FDP-2026-000003'), findsOneWidget);
    expect(find.textContaining('Fiche de paie'), findsOneWidget);
    expect(find.text("Le PDF n'est pas encore prêt."), findsOneWidget);
    await tester.tap(find.byKey(const Key('doc-open-d1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'documentPdfUrl').single.$2, {'id': 'd1'});
    expect(opened, ['https://stockage.exemple/doc.pdf?token=x']);
  });

  testWidgets('devis : en cours par défaut, filtre « Tous »', (tester) async {
    await _show(tester, const QuotesScreen());
    expect(find.text('Diagnostic de rucher'), findsOneWidget);
    expect(find.text('Formation sur mesure'), findsOneWidget);
    expect(find.text('Travaux clos'), findsNothing);
    await tester.tap(find.byKey(const Key('qt-filter-all')));
    await tester.pumpAndSettle();
    expect(find.text('Travaux clos'), findsOneWidget);
  });

  testWidgets('nouveau devis : l\'échéancier doit faire le total avant l\'enregistrement', (tester) async {
    final calls = await _show(tester, const QuoteFormScreen());
    await tester.enterText(find.byKey(const Key('qt-name')), 'Client exemple');
    await tester.enterText(find.byKey(const Key('qt-phone')), '+22901970000000');
    await tester.enterText(find.byKey(const Key('qt-title')), 'Diagnostic de rucher');
    await tester.enterText(find.byKey(const Key('qt-line-label-0')), 'Visite');
    await tester.enterText(find.byKey(const Key('qt-line-unit-0')), '30000');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('qt-total'))).data, matches(RegExp(r'^Total : 30\D000 F CFA$')));
    await tester.tap(find.byKey(const Key('qt-add-inst')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('qt-inst-label-0')), 'Acompte');
    await tester.enterText(find.byKey(const Key('qt-inst-amount-0')), '10000');
    await tester.pumpAndSettle();
    expect(find.textContaining('Reste à répartir'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('qt-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('qt-inst-amount-0')), '30000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qt-save')));
    await tester.pumpAndSettle();
    final saved = calls.where((c) => c.$1 == 'quoteSave').single.$2;
    expect(saved['lines'], [
      {'label': 'Visite', 'qty': 1.0, 'unit_xof': 30000},
    ]);
    expect(saved['installments'], [
      {'label': 'Acompte', 'amount_xof': 30000},
    ]);
    expect(saved['kind'], 'diagnostic');
  });

  testWidgets('brouillon : envoi au client', (tester) async {
    final calls = await _show(tester, QuoteDetailScreen(quoteId: 'q2', board: _board()));
    await tester.tap(find.byKey(const Key('qt-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'quoteSend').single.$2, {'id': 'q2'});
  });

  testWidgets('comptable : règlement noté avec moyen et référence', (tester) async {
    final b = _board(edit: false, field: false, cash: true, admin: false);
    final calls = await _show(tester, QuoteDetailScreen(quoteId: 'q1', board: b), board: b);
    expect(find.byKey(const Key('qt-send')), findsNothing);
    expect(find.byKey(const Key('qt-report')), findsNothing);
    await tester.tap(find.byKey(const Key('qt-pay-i1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Espèces'));
    await tester.enterText(find.byKey(const Key('qt-paid-ref')), 'RECU-0042');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qt-paid-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'quoteMarkPaid').single.$2,
        {'installment_id': 'i1', 'via': 'cash', 'reference': 'RECU-0042'});
  });

  testWidgets('technicien : rapport d\'intervention, sans règlement ni clôture', (tester) async {
    final b = _board(edit: false, field: true, cash: false, admin: false);
    final calls = await _show(tester, QuoteDetailScreen(quoteId: 'q1', board: b), board: b);
    expect(find.byKey(const Key('qt-pay-i1')), findsNothing);
    expect(find.byKey(const Key('qt-cancel')), findsNothing);
    await tester.enterText(find.byKey(const Key('qt-report')), 'Colonie en bonne santé, hausse posée, traitement conseillé.');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('qt-report-save')));
    await tester.tap(find.byKey(const Key('qt-report-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'quoteReportSave').single.$2['id'], 'q1');
  });

  testWidgets('annulation : motif obligatoire', (tester) async {
    final calls = await _show(tester, QuoteDetailScreen(quoteId: 'q1', board: _board()));
    await tester.tap(find.byKey(const Key('qt-cancel')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('qt-dialog-ok'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('qt-close-note')), 'Le client renonce');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qt-dialog-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'quoteClose').single.$2,
        {'id': 'q1', 'outcome': 'cancelled', 'note': 'Le client renonce'});
  });
}
