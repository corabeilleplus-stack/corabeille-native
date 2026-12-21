// Chaîne de paiement (0200, propriétaire 21/12/2026) : pays et opérateurs ouverts seulement,
// numéro retenu pré-rempli, accords (retenir, position), plateforme « native », « Mes numéros ».
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/pay_methods_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:corabeille/ui/mobile_money.dart';
import 'package:flutter/widgets.dart' show Builder, Key, SizedBox, Text, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show CheckboxListTile, ChoiceChip, FilledButton, GlobalMaterialLocalizations, MaterialApp, Scaffold, TextField;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
http.Response _err(int status, String msg) =>
    http.Response(jsonEncode({'ok': false, 'status': status, 'error': msg}), status, headers: _json);

const _ben = {
  'code': 'BEN', 'currency': 'XOF', 'phone_prefix': '229', 'label_fr': 'Bénin', 'label_en': 'Benin',
  'providers': [
    {'code': 'MTN_MOMO_BEN', 'name': 'MTN'},
    {'code': 'MOOV_BEN', 'name': 'Moov'},
  ],
};
const _civ = {
  'code': 'CIV', 'currency': 'XOF', 'phone_prefix': '225', 'label_fr': "Côte d'Ivoire", 'label_en': 'Ivory Coast',
  'providers': [
    {'code': 'ORANGE_CIV', 'name': 'Orange'},
  ],
};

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

Widget _payButton() => Scaffold(
      body: Builder(
        builder: (context) => FilledButton(
          key: const Key('open'),
          onPressed: () => payWithMobileMoney(
            context,
            amount: 1500,
            partnerId: 'ctx-12345678',
            description: 'Billet',
            confirm: (_) async {},
          ),
          child: const Text('ouvrir'),
        ),
      ),
    );

void main() {
  testWidgets('compte : numéro retenu pré-rempli, opérateur repris, accord de position non coché', (tester) async {
    final calls = await _show(tester, _payButton(), {
      'payOptions': () => _ok({'countries': [_ben]}),
      'payMethodsMine': () => _ok({
            'methods': [
              {'id': 'm1', 'country': 'BEN', 'provider': 'MOOV_BEN', 'msisdn': '2290197123456', 'masked': '229 •• •• 3456'},
            ],
          }),
      'pawapayInfo': () => _ok({'enabled': true, 'mode': 'production'}),
      'pawapayStart': () => _ok({'depositId': 'dep-1', 'provider': 'MOOV_BEN'}),
      'pawapayStatus': () => _ok({'state': 'pending'}),
    });
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('mm-phone'))).controller!.text, '2290197123456');
    // Un seul pays : pas de liste ; deux opérateurs ouverts : choix proposé, Moov repris.
    expect(find.byKey(const Key('pm-country')), findsNothing);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('pm-op-MOOV_BEN'))).selected, isTrue);
    expect(find.text('Retenir ce numéro pour mes prochains paiements'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byKey(const Key('pm-remember'))).value, isTrue);
    expect(tester.widget<CheckboxListTile>(find.byKey(const Key('pm-geo'))).value, isFalse);
    await tester.tap(find.byKey(const Key('mm-pay')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final body = calls.where((c) => c.$1 == 'pawapayStart').single.$2;
    expect(body, {
      'partnerId': 'ctx-12345678',
      'phone': '2290197123456',
      'country': 'BEN',
      'provider': 'MOOV_BEN',
      'remember': true,
      'platform': 'native',
    });
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('visiteur : retenu sur l\'appareil ; plusieurs pays : opérateurs du pays choisi seulement', (tester) async {
    final calls = await _show(tester, _payButton(), {
      'payOptions': () => _ok({'countries': [_ben, _civ]}),
      'payMethodsMine': () => _err(401, 'Unauthorized'),
      'pawapayInfo': () => _ok({'enabled': true, 'mode': 'production'}),
      'pawapayStart': () => _err(422, 'country_unavailable'),
    });
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(find.text('Retenir ce numéro sur cet appareil'), findsOneWidget);
    expect(find.byKey(const Key('pm-op-MTN_MOMO_BEN')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pm-country')));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Côte d'Ivoire").last);
    await tester.pumpAndSettle();
    // Un seul opérateur ouvert dans ce pays : rien à choisir.
    expect(find.byKey(const Key('pm-op-MTN_MOMO_BEN')), findsNothing);
    expect(find.byKey(const Key('pm-op-ORANGE_CIV')), findsNothing);
    await tester.enterText(find.byKey(const Key('mm-phone')), '0707070707');
    await tester.pump();
    await tester.tap(find.byKey(const Key('mm-pay')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'pawapayStart').single.$2;
    expect(body['country'], 'CIV');
    expect(body['remember'], isFalse); // visiteur : jamais retenu sur un compte
    expect(body.containsKey('provider'), isFalse);
    expect(find.text("Ce pays n'est pas encore ouvert au paiement."), findsOneWidget);
  });

  testWidgets('Mes numéros : masqués, effaçables', (tester) async {
    var methods = [
      {'id': 'm1', 'country': 'BEN', 'provider': 'MTN_MOMO_BEN', 'masked': '229 •• •• 3456', 'last_used_at': '2026-12-21T10:00:00Z'},
    ];
    final calls = await _show(tester, const PayMethodsScreen(), {
      'payMethodsMine': () => _ok({'methods': methods}),
      'payMethodForget': () {
        methods = [];
        return _ok({'forgotten': true});
      },
    });
    expect(find.text('229 •• •• 3456'), findsOneWidget);
    expect(find.textContaining('MTN MoMo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pm-forget-m1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'payMethodForget').single.$2, {'id': 'm1'});
    expect(find.text('Numéro oublié.'), findsOneWidget);
    expect(find.textContaining('Aucun numéro retenu'), findsOneWidget);
  });
}
