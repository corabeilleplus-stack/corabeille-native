// Prix de revient d'un lot et activité d'un événement (0185), comme sur le site : lotCostSet
// (entier de 1 à 100 000 000, ou vide), eventActivities / eventActivitySet (administration
// seulement ; invisible si le serveur refuse). Valeurs d'exemple seulement.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_events.dart';
import 'package:corabeille/screens/staff_stock.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
http.Response _forbidden() =>
    http.Response(jsonEncode({'ok': false, 'status': 403, 'error': 'forbidden'}), 403, headers: _json);

const _lotId = '11111111-1111-4111-8111-111111111111';

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home, {
  bool admin = true,
  int? unitCost,
}) async {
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
      switch (name) {
        case 'getLot':
          return _ok({
            'lot': {'code': 'L-2026-07', 'status': 'active', 'products': {'name': 'Miel'}, 'unit_cost_xof': unitCost},
            'units': [],
          });
        case 'eventActivities':
          return admin ? _ok({'ev1': 'evenements'}) : _forbidden();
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
  test('prix de revient : vide ou entier de 1 à 100 000 000', () {
    expect(LotCostCard.isValid(''), isTrue);
    expect(LotCostCard.isValid('1 200'), isTrue);
    expect(LotCostCard.isValid('0'), isFalse);
    expect(LotCostCard.isValid('12,5'), isFalse);
    expect(LotCostCard.isValid('100000001'), isFalse);
  });

  testWidgets('lot : prix de revient enregistré, montant actuel affiché', (tester) async {
    final calls = await _show(tester, const LotScreen(lotId: _lotId), unitCost: 900);
    expect(find.text('Actuel : 900 F CFA'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('lot-cost-input')), '1200');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lot-cost-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'lotCostSet').single.$2, {'id': _lotId, 'unit_cost_xof': 1200});
    expect(find.text('Prix de revient enregistré.'), findsOneWidget);
  });

  testWidgets('lot : valeur invalide refusée avant tout envoi ; vide = sans prix', (tester) async {
    final calls = await _show(tester, const LotScreen(lotId: _lotId));
    await tester.enterText(find.byKey(const Key('lot-cost-input')), '0');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('lot-cost-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('lot-cost-input')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lot-cost-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'lotCostSet').single.$2, {'id': _lotId, 'unit_cost_xof': null});
  });

  testWidgets('événement (administrateur) : « Compté dans » modifiable', (tester) async {
    final calls = await _show(tester, const StaffEventScreen(event: {'id': 'ev1', 'titre': 'Journée du miel'}));
    expect(find.byKey(const Key('ev-activity')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ev-activity')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Formations et camps').last);
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'eventActivitySet').single.$2, {'id': 'ev1', 'activity': 'formations'});
  });

  testWidgets('événement (autre rôle) : rien d\'affiché, rien d\'envoyé', (tester) async {
    final calls = await _show(
      tester,
      const StaffEventScreen(event: {'id': 'ev1', 'titre': 'Journée du miel'}),
      admin: false,
    );
    expect(find.byKey(const Key('ev-activity')), findsNothing);
    expect(calls.where((c) => c.$1 == 'eventActivitySet'), isEmpty);
  });
}
