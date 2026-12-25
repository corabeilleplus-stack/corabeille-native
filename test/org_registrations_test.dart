// Lot N4 (25/12/2026) : inscriptions aux événements d'organisation et attestations dans l'application.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/org_events.dart';
import 'package:corabeille/screens/org_registrations.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, FilledButton, TextButton, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';
const _pid = '33333333-2222-4333-8444-555555555555';
const _off = '44444444-2222-4333-8444-555555555555';

Map<String, dynamic> _reg({String pay = 'paid', String? postpone, Map<String, dynamic>? att}) => {
  'id': _id, 'status': 'approved', 'pay_status': pay, 'amount_xof': 3000, 'offer': {'label': 'Tout le cycle'},
  'program': {'id': 'p1', 'title': 'Cycle apicole', 'organiser': 'Ruche Verte SARL', 'cancelled': false},
  'sessions': [
    {'id': 's1', 'title': 'Ouverture', 'mode': 'onsite', 'starts_at': '2027-03-01T09:00:00Z', 'place_label': 'Maison des jeunes', 'lat': 6.36, 'lng': 2.45},
    {'id': 's2', 'title': 'Atelier en ligne', 'mode': 'online', 'starts_at': '2027-03-02T09:00:00Z', 'meeting_url': 'https://meet.exemple.test/abc'},
    {'id': 's3', 'title': 'Visite', 'mode': 'onsite', 'starts_at': '2027-03-03T09:00:00Z', 'cancelled_at': '2027-02-01T09:00:00Z', 'cancel_reason': 'Pluie'},
  ],
  'live': [], 'updates': [{'id': 'u1', 'kind': 'postpone', 'text': 'Salle indisponible', 'created_at': '2027-02-01T09:00:00Z', 'after': {'starts_at': '2027-03-10T09:00:00Z'}}],
  'attestation': att, 'postpone_until': postpone,
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, dynamic> reg, {String lang = 'fr', bool signedIn = true}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgMyRegistrations' => _ok([
          {'id': _id, 'program_id': 'p1', 'status': 'approved', 'pay_status': 'paid', 'title': 'Cycle apicole', 'starts_at': '2027-03-01T09:00:00Z'},
        ]),
        'orgMyRegistration' => _ok(reg),
        'orgPostponeRefund' => _ok({'status': 'cancelled', 'refund': true}),
        'orgRegistrationCancel' => _ok({'status': 'cancelled', 'refund': false}),
        'orgParticipantPayStart' => _ok({'amount_xof': 3000, 'context': 'orgp_${'a' * 32}'}),
        'myAttestations' => _ok({'ready': true, 'items': [
          {'code': 'CB-ORG-0123456789AB', 'issued_at': '2027-03-04T10:00:00Z', 'formation': 'Cycle apicole', 'organiser': 'Ruche Verte SARL'},
        ]}),
        'orgEventsList' => _ok({'events': [
          {'slug': 'journee-miel', 'title': 'Journée du miel', 'organiser': 'Ruche Verte SARL', 'next_start': '2027-03-01T09:00:00Z', 'last_end': '2027-03-01T12:00:00Z', 'sessions': 1, 'place': 'Cotonou', 'online': false, 'price_from': 3000, 'free': false},
        ]}),
        'orgPublicPrograms' => _ok({'programs': [
          {'id': _pid, 'title': 'Bourses apiculture', 'nature': 'scholarship', 'collect_fields': ['full_name', 'city'], 'partner': {'name': 'Banque Verte'}, 'seats_left': 3, 'target': {'kind': 'formation', 'title': 'Apiculture de base'}},
        ]}),
        'orgProgramPublic' => _ok({
          'id': 'p9', 'slug': 'journee-miel', 'title': 'Journée du miel', 'organiser': 'Ruche Verte SARL', 'attendance': 'onsite', 'collect_fields': ['city'],
          'sessions': [{'id': 's1', 'title': 'Matinée', 'mode': 'onsite', 'starts_at': '2027-03-01T09:00:00Z', 'place_label': 'Cotonou'}],
          'offers': [{'id': _off, 'label': 'Entrée', 'nature': 'paid', 'price_xof': 3000, 'seats_left': 10, 'attendance': 'any'}],
          'link': {'open': true}, 'url': 'https://corabeille.com/e/journee-miel',
        }),
        'orgParticipantRegister' => _ok({'id': _id, 'status': 'approved', 'pay_status': 'due'}),
        'orgApply' => _ok({'status': 'approved'}),
        _ => _ok(true),
      };
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: signedIn),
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

void main() {
  testWidgets('liste de mes inscriptions', (tester) async {
    await _show(tester, const MyOrgRegistrationsScreen(), _reg());
    expect(find.byKey(const Key('or-$_id')), findsOneWidget);
    expect(find.textContaining('Cycle apicole'), findsOneWidget);
  });

  testWidgets('inscription : séance annulée, lien en ligne, report avec remboursement entier', (tester) async {
    final calls = await _show(tester, const OrgRegistrationScreen(id: _id), _reg(postpone: '2027-02-05T09:00:00Z'));
    expect(find.textContaining('Séance annulée'), findsWidgets);
    expect(find.byKey(const Key('or-join-s2')), findsOneWidget);
    expect(find.byKey(const Key('or-postpone')), findsOneWidget);
    await tester.tap(find.text('Être remboursé'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Oui, être remboursé'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgPostponeRefund').single.$2, {'id': _id});
  });

  testWidgets('inscription : sans report, désinscription confirmée', (tester) async {
    final calls = await _show(tester, const OrgRegistrationScreen(id: _id), _reg());
    expect(find.byKey(const Key('or-postpone')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('or-cancel')));
    await tester.tap(find.byKey(const Key('or-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Retour'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgRegistrationCancel'), isEmpty);
    await tester.tap(find.byKey(const Key('or-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Oui, me désinscrire'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgRegistrationCancel').single.$2, {'id': _id});
  });

  testWidgets('inscription à payer : le paiement part de la fonction du serveur', (tester) async {
    final calls = await _show(tester, const OrgRegistrationScreen(id: _id), _reg(pay: 'due'));
    await tester.tap(find.byKey(const Key('or-pay')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgParticipantPayStart').single.$2, {'beneficiary_id': _id});
  });

  testWidgets('mes attestations : code et QR de vérification', (tester) async {
    await _show(tester, const MyAttestationsScreen(), _reg());
    expect(find.byKey(const Key('oa-CB-ORG-0123456789AB')), findsOneWidget);
    await tester.tap(find.byKey(const Key('oa-CB-ORG-0123456789AB')));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir la page de vérification'), findsOneWidget);
  });

  testWidgets('textes en anglais', (tester) async {
    await _show(tester, const OrgRegistrationScreen(id: _id), _reg(postpone: '2027-02-05T09:00:00Z'), lang: 'en');
    expect(find.text('The event is postponed'), findsOneWidget);
    expect(find.text('Programme'), findsOneWidget);
    expect(find.text('Unregister'), findsOneWidget);
  });

  testWidgets('onglet Organisations : événements et places offertes', (tester) async {
    await _show(tester, const Scaffold(body: OrgEventsTab()), _reg());
    expect(find.byKey(const Key('oe-journee-miel')), findsOneWidget);
    expect(find.byKey(const Key('op-$_pid')), findsOneWidget);
  });

  testWidgets('page d\'un événement : inscription avec le compte, formule, réponses et accord', (tester) async {
    final calls = await _show(tester, const OrgEventScreen(slug: 'journee-miel'), _reg());
    final submit = find.byKey(const Key('oe-submit'));
    await tester.ensureVisible(submit);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('oe-a-city')), 'Bohicon');
    await tester.tap(find.byKey(const Key('oe-consent')));
    await tester.pump();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgParticipantRegister').single.$2,
        {'program_id': 'p9', 'offer_id': _off, 'consent': true, 'answers': {'city': 'Bohicon'}});
  });

  testWidgets('page d\'un événement sans compte : connexion demandée, pas de formulaire', (tester) async {
    await _show(tester, const OrgEventScreen(slug: 'journee-miel'), _reg(), signedIn: false);
    expect(find.text('Me connecter'), findsOneWidget);
    expect(find.byKey(const Key('oe-submit')), findsNothing);
  });

  testWidgets('places offertes : candidature avec accord', (tester) async {
    final calls = await _show(tester, const SponsoredPlaceScreen(id: _pid), _reg());
    await tester.enterText(find.byKey(const Key('op-a-full_name')), 'Afi Mensah');
    await tester.tap(find.byKey(const Key('op-consent')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('op-submit')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'orgApply').single.$2, {'program_id': _pid, 'consent': true, 'answers': {'full_name': 'Afi Mensah'}});
    expect(find.byKey(const Key('op-result')), findsOneWidget);
  });
}
