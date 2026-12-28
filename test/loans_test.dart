// Prêts de matériel natifs (parité du 28/12/2026) : catalogue, demande, mes prêts, équipe.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/loans.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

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
        return http.Response(jsonEncode({'ok': false, 'status': 409, 'error': fail[name]}), 409, headers: _json);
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



const _item = {'id': 'i1', 'name': 'Enfumoir', 'deposit_xof': 5000, 'daily_rate_xof': 200, 'max_days': 14, 'available': 3, 'quantity_total': 3, 'active': true};
const _terms = {'version': 'v1', 'text': 'Clauses du prêt de matériel CORABEILLE', 'penalty_per_day_xof': 500};

void main() {
  testWidgets('catalogue fermé', (tester) async {
    await _show(tester, const LoansCatalogScreen(), {'loansCatalog': {'open': false, 'items': [], 'terms': null}});
    expect(find.text('Aucun matériel n\'est proposé au prêt pour le moment.'), findsOneWidget);
  });

  for (final lang in ['fr', 'en']) {
    testWidgets('catalogue ouvert : matériel et demande ($lang)', (tester) async {
      await _show(tester, const LoansCatalogScreen(), {'loansCatalog': {'open': true, 'items': [_item], 'terms': _terms}}, lang: lang);
      expect(find.text('Enfumoir'), findsOneWidget);
      expect(find.byKey(const Key('ln-ask-i1')), findsOneWidget);
      expect(find.text(lang == 'fr' ? 'Demander un prêt' : 'Request a loan'), findsOneWidget);
    });
  }

  testWidgets('demande : quantité et durée à saisir, clauses à accepter, montant calculé', (tester) async {
    final calls = await _show(tester, const LoanRequestScreen(item: _item, terms: _terms), {'loanRequest': {'id': 'l1'}});
    FilledButton send() => tester.widget<FilledButton>(find.byKey(const Key('ln-r-send')));
    expect(send().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ln-r-qty')), '2');
    await tester.enterText(find.byKey(const Key('ln-r-days')), '15');
    await tester.tap(find.byKey(const Key('ln-r-accept')));
    await tester.pumpAndSettle();
    expect(send().onPressed, isNull); // au-delà de la durée maximale
    await tester.enterText(find.byKey(const Key('ln-r-days')), '3');
    await tester.pumpAndSettle();
    expect(find.textContaining('11'), findsWidgets); // 2 × 5 000 + 2 × 3 × 200 = 11 200
    await tester.tap(find.byKey(const Key('ln-r-send')));
    await tester.pumpAndSettle();
    expect(calls.single.$2, {'item_id': 'i1', 'quantity': 2, 'days': 3, 'terms_version': 'v1', 'accept_terms': true});
  });

  testWidgets('demande sans téléphone vérifié : lien vers le compte', (tester) async {
    await _show(tester, const LoanRequestScreen(item: _item, terms: _terms), {}, fail: {'loanRequest': 'phone_required'});
    await tester.enterText(find.byKey(const Key('ln-r-qty')), '1');
    await tester.enterText(find.byKey(const Key('ln-r-days')), '2');
    await tester.tap(find.byKey(const Key('ln-r-accept')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ln-r-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ln-r-phone')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('ln-r-send'))).onPressed, isNull);
  });

  testWidgets('mes prêts : code de remise, somme due, blocage', (tester) async {
    await _show(tester, const MyLoansScreen(), {
      'loansMine': {
        'blocked': 'unpaid_debt',
        'loans': [
          {'id': 'l1', 'item_name': 'Enfumoir', 'quantity': 1, 'days': 3, 'status': 'paid', 'deposit_xof': 5000, 'rental_xof': 600, 'handover_code': '123456', 'created_at': '2026-12-20T10:00:00Z'},
          {'id': 'l2', 'item_name': 'Combinaison', 'quantity': 1, 'days': 3, 'status': 'returned', 'deposit_xof': 5000, 'rental_xof': 600, 'penalty_xof': 6000, 'days_late': 12,
           'refund_xof': 0, 'debt_xof': 1000, 'debt_paid_at': null, 'created_at': '2026-11-01T10:00:00Z', 'payout': null},
        ],
      },
    });
    expect(find.text('123456'), findsOneWidget);
    expect(find.byKey(const Key('ln-debt-l2')), findsOneWidget);
    expect(find.byKey(const Key('ln-cancel-l1')), findsNothing);
    expect(find.textContaining('réglez-la pour pouvoir emprunter'), findsOneWidget);
  });

  testWidgets('équipe boutique : pas d\'onglet réglages ; refus exige un motif', (tester) async {
    final calls = await _show(tester, const LoansTeamScreen(), {
      'loansAdmin': {
        'me': 'u1', 'admin': false, 'module_on': true, 'items': [], 'payouts': [], 'settings': null,
        'loans': [{'id': 'l1', 'item_name': 'Enfumoir', 'quantity': 1, 'days': 3, 'status': 'requested', 'deposit_xof': 5000, 'rental_xof': 600, 'borrower_name': 'Awa', 'created_at': '2026-12-20T10:00:00Z'}],
      },
    });
    expect(find.byKey(const Key('ln-tab-settings')), findsNothing);
    await tester.tap(find.byKey(const Key('ln-refuse-l1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ln-text-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ln-text')), 'Stock réservé');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ln-text-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'loanDecide').single.$2, {'loan_id': 'l1', 'accept': false, 'note': 'Stock réservé'});
  });

  testWidgets('caution : la personne du retour ne peut pas vérifier', (tester) async {
    await _show(tester, const LoansTeamScreen(), {
      'loansAdmin': {
        'me': 'u1', 'admin': true, 'module_on': true, 'items': [], 'settings': {},
        'loans': [{'id': 'l1', 'item_name': 'Enfumoir', 'quantity': 1, 'days': 3, 'status': 'returned', 'returned_by': 'u1', 'borrower_id': 'b1', 'deposit_xof': 5000, 'rental_xof': 600, 'refund_xof': 5000, 'created_at': '2026-12-20T10:00:00Z'}],
        'payouts': [{'id': 'p1', 'loan_id': 'l1', 'amount_xof': 5000, 'status': 'to_review'}],
      },
    });
    await tester.tap(find.byKey(const Key('ln-tab-payouts')));
    await tester.pumpAndSettle();
    expect(find.textContaining('une autre personne de l\'équipe doit vérifier'), findsOneWidget);
    expect(find.byKey(const Key('ln-approve-p1')), findsNothing);
  });

  testWidgets('nouveau matériel : rien de pré-rempli, enregistrement bloqué', (tester) async {
    await _show(tester, const LoanItemFormScreen(), {});
    expect(tester.widget<FilledButton>(find.byKey(const Key('ln-i-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ln-i-name')), 'Enfumoir');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ln-i-save'))).onPressed, isNull);
  });

  testWidgets('retour : code, photo et motif de retenue obligatoires', (tester) async {
    await _show(tester, const LoanHandoverScreen(loan: {'id': 'l1', 'item_name': 'Enfumoir', 'quantity': 1, 'penalty_per_day_xof': 500}, returning: true), {});
    await tester.enterText(find.byKey(const Key('ln-h-code')), '123456');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ln-h-send'))).onPressed, isNull); // pas de photo
  });
}
