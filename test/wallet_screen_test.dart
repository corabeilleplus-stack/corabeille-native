// « Mon portefeuille » (0202, 0203) : dû par activité, rythme dans les bornes, frais annoncés, relevé.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/wallet_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show DropdownMenuItem, FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home,
  Map<String, http.Response Function()> replies,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return (replies[name] ?? () => _ok(true))();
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



const _wallet = {
  'pace': {
    'courier': {'history_days': 30, 'earned_28d_xof': 28000},
  },
  'profiles': [
    {
      'profile': 'courier',
      'due_xof': 4500,
      'items': [
        {'source': 'courier', 'amount_xof': 4500},
      ],
      'pref': null,
      'bounds': {'min_payout_xof': 1000, 'plafond_min_xof': 5000, 'plafond_max_xof': 100000, 'free_rhythm': 'daily', 'free_from_plafond_xof': 20000},
      'paid_90d_xof': 12000,
    },
  ],
  'recent': [
    {'at': '2026-12-21T10:00:00Z', 'profile': 'courier', 'action': 'sent', 'amount_xof': 4500, 'fee_xof': 68, 'transfer_status': 'completed'},
  ],
};

Future<void> _pick(WidgetTester tester, String key, String label) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(DropdownMenuItem<String>, label).last);
  await tester.pumpAndSettle();
}

void main() {
  test('délai estimé : 14 jours au moins, arrondi au jour supérieur, plafond atteint', () {
    expect(paceEstimate({'history_days': 10, 'earned_28d_xof': 28000}, 0, 25000)?.tooEarly, isTrue);
    expect(paceEstimate({'history_days': 30, 'earned_28d_xof': 28000}, 4500, 25000)?.days, 21);
    expect(paceEstimate({'history_days': 30, 'earned_28d_xof': 28000}, 30000, 25000)?.reached, isTrue);
    expect(paceEstimate(null, 0, 25000), isNull);
  });

  testWidgets('dû, rythme offert, frais annoncés, plafond dans les bornes, relevé', (tester) async {
    final calls = await _show(tester, const WalletScreen(), {
      'walletMine': () => _ok(_wallet),
      'walletPrefSave': () => _ok({}),
    });
    expect(find.textContaining('Sans choix de votre part, vos versements partent : Chaque jour'), findsOneWidget);
    expect(find.textContaining('frais 68'), findsOneWidget);
    expect(find.textContaining("on ne peut pas y déposer"), findsOneWidget);
    await _pick(tester, 'wl-rhythm-courier', 'Après chaque tâche');
    expect(find.byKey(const Key('wl-fee-note')), findsOneWidget);
    await _pick(tester, 'wl-rhythm-courier', 'Quand mon solde atteint un montant');
    await tester.enterText(find.byKey(const Key('wl-threshold-courier')), '2000');
    await tester.pump();
    expect(find.text('Ce plafond est hors des limites de votre profil.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('wl-save-courier'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('wl-threshold-courier')), '25000');
    await tester.pump();
    expect(find.textContaining('environ 21 jour'), findsOneWidget);
    await tester.tap(find.byKey(const Key('wl-save-courier')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'walletPrefSave').single.$2, {'profile': 'courier', 'rhythm': 'threshold', 'threshold_xof': 25000});
    expect(find.text('Votre choix est enregistré.'), findsOneWidget);
  });

  testWidgets('aucune activité rémunérée : message vide', (tester) async {
    await _show(tester, const WalletScreen(), {
      'walletMine': () => _ok({'profiles': [], 'recent': []}),
    });
    expect(find.text('Aucune activité rémunérée pour le moment.'), findsOneWidget);
  });
}
