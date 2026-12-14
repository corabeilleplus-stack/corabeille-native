// Espace producteur : dossier (pièce privée, contrat accepté, envoi), zone avec liste d'attente,
// profil du producteur vérifié, parrainage.
import 'dart:convert';
import 'dart:typed_data' show Uint8List;
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/media_upload.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/producer_onboarding.dart';
import 'package:corabeille/screens/producer_product_form.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, SingleChildScrollView, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _me = '66666666-2222-4333-8444-555555555555';
const _t = '55555555-2222-4333-8444-555555555555';

Map<String, dynamic> _home(String status) => {
  'settings': {'enabled': true, 'contract_version': 'v2', 'contract_text': 'Article 1 : dépôt-vente.'},
  'profile': {'user_id': _me, 'status': status, 'display_name': 'Ferme Akpro', 'categories': ['agricole'], 'momo_operator': 'mtn', 'momo_number': '+22997000011', 'contract_version': 'v2'},
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.method == 'PUT') return http.Response('{}', 200, headers: _json);
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'producerReservedGet':
          return _ok({'categories': ['ruche'], 'words': []});
        case 'producerZoneGet':
          return _ok({
            'commune': 'Nikki',
            'selected': [_t],
            'communes': [
              {'name': 'Nikki', 'departement': 'Borgou'},
            ],
            'types': [
              {'id': _t, 'label': 'Gombo', 'category': 'agricole'},
            ],
            'conflicts': [
              {'kind': 'zone', 'type': 'Gombo', 'type_id': _t, 'reach_km': 5},
            ],
            'waiting': [],
          });
        case 'producerSurveyUpload':
          return _ok({'path': '$_me/survey/a.pdf', 'token': 'jeton', 'bucket': 'private-files', 'uri': 'private-files/$_me/survey/a.pdf'});
        case 'myReputation':
          return _ok({'rating': 4.0, 'reviews': 3, 'sales': 12, 'left': 2, 'quota': 3, 'recent': []});
        case 'producerReferrals':
          return _ok([]);
        case 'producerReferralCreate':
          return _ok({'email_sent': true, 'whatsapp_sent': false, 'invite_url': null});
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
      home: Scaffold(body: child),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('dossier : catégorie réservée cachée, pièce privée, contrat accepté puis envoi', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(2000, 1)), 'attestation.pdf', 'application/pdf');
    addTearDown(() => debugPickMedia = null);
    final calls = await _show(tester, ProducerOnboarding(data: _home('draft'), onChanged: () async {}));
    expect(find.byKey(const Key('pon-cat-ruche')), findsNothing);
    expect(find.byKey(const Key('pon-cat-agricole')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('pon-doc')));
    await tester.tap(find.byKey(const Key('pon-doc')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerSurveyUpload').single.$2, {'type': 'application/pdf', 'size': 2000});
    await tester.ensureVisible(find.byKey(const Key('pon-accept')));
    await tester.tap(find.byKey(const Key('pon-accept')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('pon-submit')));
    await tester.tap(find.byKey(const Key('pon-submit')));
    await tester.pumpAndSettle();
    final saved = calls.where((c) => c.$1 == 'producerSaveProfile').single.$2;
    expect(saved['documents'], ['private-files/$_me/survey/a.pdf']);
    expect(saved['display_name'], 'Ferme Akpro');
    expect(calls.where((c) => c.$1 == 'producerSubmit').single.$2, {'contract_version': 'v2'});
  });

  testWidgets('zone : conflit expliqué et liste d\'attente', (tester) async {
    final calls = await _show(tester, const SingleChildScrollView(child: ProducerZoneSection(categories: ['agricole'])));
    expect(find.textContaining('moins de 5 km'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pz-wait-$_t')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerWaitlistJoin').single.$2, {'type_id': _t});
  });

  testWidgets('dossier en examen : pas de formulaire', (tester) async {
    await _show(tester, ProducerOnboarding(data: _home('submitted'), onChanged: () async {}));
    expect(find.text('Dossier envoyé'), findsOneWidget);
    expect(find.byKey(const Key('pon-submit')), findsNothing);
  });

  testWidgets('profil vérifié : présentation enregistrée ; parrainage', (tester) async {
    final calls = await _show(tester, ProducerProfileTab(data: _home('verified'), onChanged: () async {}));
    expect(find.textContaining('+229 •••• 11'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pp-bio')), 'Gombo et piment de Nikki.');
    await tester.tap(find.byKey(const Key('pp-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerSaveProfile').single.$2, {'public_bio': 'Gombo et piment de Nikki.', 'photos': []});

    final c2 = await _show(tester, const SingleChildScrollView(child: ProducerReferralSection()));
    expect(find.text('4.0/5 sur 3 avis'), findsOneWidget);
    await tester.tap(find.byKey(const Key('prf-invite')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('prf-email')), 'awa@exemple.test');
    await tester.pump();
    await tester.tap(find.byKey(const Key('prf-send')));
    await tester.pumpAndSettle();
    expect(c2.where((c) => c.$1 == 'producerReferralCreate').single.$2, {'email': 'awa@exemple.test'});
  });

  test('part du producteur', () {
    final r = producerShare(5000, 'agricole', {'agricole': 15});
    expect((r.pct, r.fee, r.net), (15, 750, 4250));
  });

  testWidgets('proposer un produit stocké chez soi', (tester) async {
    final data = {..._home('verified'), 'settings': {'enabled': true, 'commission': {'agricole': 15}}};
    final calls = await _show(tester, ProducerProductForm(data: data));
    await tester.enterText(find.byKey(const Key('ppf-name')), 'Gombo frais, 1 kg');
    await tester.tap(find.byKey(const Key('ppf-home')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('ppf-qty')), '20');
    await tester.enterText(find.byKey(const Key('ppf-price')), '1500');
    await tester.pump();
    expect(find.textContaining('commission 15 %'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('ppf-send')));
    await tester.tap(find.byKey(const Key('ppf-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerProposeProduct').single.$2, {
      'name': 'Gombo frais, 1 kg',
      'category': 'agricole',
      'stock_location': 'producteur',
      'proposed_price_xof': 1500,
      'declared_qty': 20,
      'images': [],
    });
  });
}
