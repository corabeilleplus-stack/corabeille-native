// Marketing (0194 → 0197) dans l'application, comme sur le site : inscription par la session
// (numéro béninois normalisé, double confirmation annoncée), demande des professionnels ;
// équipe : décision sur une suggestion (administrateur), comptable en lecture, campagne
// préparée sans bouton d'envoi pour la boutique, lien limité au site. Valeurs d'exemple.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/marketing.dart';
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

final _week = {
  'id': 'w1',
  'week': '2026-12-14',
  'status': 'proposed',
  'summary': 'Peu de ventes encore : poser les bases avant tout.',
  'items': [
    {'title': 'Relancer les abonnés miel', 'why': '2 abonnés intéressés par le miel.', 'action': 'Préparer une campagne miel pour les abonnés.', 'kind': 'campaign', 'priority': 1},
  ],
  'decisions': {},
};

void main() {
  test('numéro béninois à 10 chiffres → format international', () {
    expect(normalizePhone('01 97 00 00 00'), '+2290197000000');
    expect(normalizePhone('002290197000000'), '+2290197000000');
  });

  testWidgets('nouvelles : WhatsApp, numéro normalisé, intérêts, message « confirmez »', (tester) async {
    final calls = await _show(tester, const NewsletterScreen(), {'mktSignupApp': {'pending': true}});
    await tester.tap(find.text('WhatsApp').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('mk-name')), 'Koffi');
    await tester.enterText(find.byKey(const Key('mk-address')), '0197000000');
    await tester.tap(find.byKey(const Key('mk-int-miel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mk-subscribe')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'mktSignupApp').single.$2, {
      'channel': 'whatsapp',
      'address': '+2290197000000',
      'name': 'Koffi',
      'interests': ['miel'],
      'source': 'application',
    });
    expect(find.byKey(const Key('mk-sent')), findsOneWidget);
  });

  testWidgets('professionnels : e-mail ou téléphone obligatoire ; demande envoyée', (tester) async {
    final calls = await _show(tester, const ProRequestScreen(), {'mktProRequestApp': {'received': true}});
    await tester.enterText(find.byKey(const Key('pro-company')), 'Hôtel exemple');
    await tester.enterText(find.byKey(const Key('pro-name')), 'Responsable');
    await tester.enterText(find.byKey(const Key('pro-need')), 'Miel en pots de 250 g pour le petit-déjeuner');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('pro-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('pro-email')), 'achats@hotel-exemple.bj');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pro-send')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'mktProRequestApp').single.$2;
    expect(body['segment'], 'hotel');
    expect(body['email'], 'achats@hotel-exemple.bj');
    expect(body['consent'], false);
    expect(find.byKey(const Key('pro-sent')), findsOneWidget);
  });

  testWidgets('administrateur : accepter une suggestion', (tester) async {
    final calls = await _show(tester, const StaffMarketingScreen(), {
      'mktSuggestions': {'weeks': [_week], 'ai_ready': true, 'can_decide': true, 'can_prepare': true},
    });
    expect(find.textContaining('Relancer les abonnés miel'), findsOneWidget);
    await tester.tap(find.byKey(const Key('mk-accept-0')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'mktSuggestionDecide').single.$2, {'id': 'w1', 'index': 0, 'decision': 'accepted'});
  });

  testWidgets('comptable : suggestions en lecture seule', (tester) async {
    await _show(tester, const StaffMarketingScreen(), {
      'mktSuggestions': {'weeks': [_week], 'ai_ready': true, 'can_decide': false, 'can_prepare': false},
    });
    expect(find.byKey(const Key('mk-accept-0')), findsNothing);
    expect(find.byKey(const Key('mk-draft-0')), findsNothing);
    expect(find.byKey(const Key('mk-generate')), findsNothing);
  });

  testWidgets('campagne : lien limité au site ; brouillon enregistré', (tester) async {
    final calls = await _show(tester, const CampaignFormScreen(), {'mktCampaignSave': {'id': 'c1'}});
    await tester.enterText(find.byKey(const Key('camp-title')), 'Récolte d\'exemple');
    await tester.enterText(find.byKey(const Key('camp-subject')), 'Nouvelle récolte');
    await tester.enterText(find.byKey(const Key('camp-body')), 'Le miel d\'exemple est arrivé en boutique.');
    await tester.enterText(find.byKey(const Key('camp-link')), 'https://autre-site.com');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('camp-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('camp-link')), '/boutique');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('camp-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'mktCampaignSave').single.$2['link'], '/boutique');
  });
}
