// Travaux de terrain natifs (parité du 28/12/2026) : propriétaire, apiculteur de terrain, équipe.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/fieldwork.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, TextButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

const _mission = {
  'id': 'm1', 'rate_label': 'Visite de contrôle', 'skill': 'visite', 'apiary_name': 'Rucher de Zinvié', 'apiary_commune': 'Abomey-Calavi',
  'created_at': '2026-12-20T10:00:00Z', 'internal': false, 'status': 'awaiting_payment', 'price_xof': 5000, 'worker_share_xof': 4500,
  'proofs_before': 0, 'proofs_after': 0, 'ordered_by': 'u-owner', 'owner_kind': 'member',
};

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

void main() {
  testWidgets('propriétaire : travaux fermés tant que les clauses ne sont pas publiées', (tester) async {
    await _show(tester, const OwnerWorksScreen(), {
      'fieldworkCatalog': {'open': false, 'rates': [], 'terms': null, 'review_days': 3},
      'fieldworkOwner': {'missions': [], 'crew': []},
      'apiariesList': {'apiaries': []},
    });
    expect(find.text('Les travaux de terrain ne sont pas encore ouverts.'), findsOneWidget);
    expect(find.byKey(const Key('fw-order')), findsNothing);
    expect(find.text('Aucun travail commandé.'), findsOneWidget);
  });

  for (final lang in ['fr', 'en']) {
    testWidgets('propriétaire : mission à payer, annulable ($lang)', (tester) async {
      await _show(tester, const OwnerWorksScreen(), {
        'fieldworkCatalog': {'open': true, 'rates': [{'id': 'r1', 'label': 'Visite', 'price_xof': 5000}], 'terms': {'version': 'v1', 'text': 'Clauses'}},
        'fieldworkOwner': {'missions': [_mission], 'crew': []},
        'apiariesList': {'apiaries': [{'id': 'a1', 'name': 'Rucher de Zinvié', 'commune': 'Abomey-Calavi', 'mine': true, 'lat': 6.6, 'lng': 2.3}]},
      }, lang: lang);
      expect(find.byKey(const Key('fw-order')), findsOneWidget);
      expect(find.byKey(const Key('fw-pay-m1')), findsOneWidget);
      expect(find.byKey(const Key('fw-cancel-m1')), findsOneWidget);
      expect(find.text(lang == 'fr' ? 'À payer' : 'To pay'), findsOneWidget);
    });
  }

  testWidgets('propriétaire : contester exige un motif, puis envoie la décision', (tester) async {
    final calls = await _show(tester, const OwnerWorksScreen(), {
      'fieldworkCatalog': {'open': true, 'rates': [], 'terms': null},
      'fieldworkOwner': {'missions': [{..._mission, 'status': 'submitted', 'review_due_at': '2026-12-30T10:00:00Z', 'worker_name': 'Koffi'}], 'crew': []},
      'apiariesList': {'apiaries': []},
    });
    expect(find.byKey(const Key('fw-pay-m1')), findsNothing);
    expect(find.byKey(const Key('fw-cancel-m1')), findsNothing);
    await tester.tap(find.byKey(const Key('fw-dispute-m1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('fw-reason-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('fw-reason')), 'Aucune photo du rucher');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fw-reason-send')));
    await tester.pumpAndSettle();
    final c = calls.lastWhere((c) => c.$1 == 'fieldworkValidate').$2;
    expect(c, {'mission_id': 'm1', 'accept': false, 'reason': 'Aucune photo du rucher'});
  });

  testWidgets('commande : clauses à accepter, corps envoyé sans valeur inventée', (tester) async {
    final calls = await _show(tester, const OrderFormScreen(
      apiaries: [{'id': 'a1', 'name': 'Rucher', 'commune': 'Dassa', 'lat': 7.7, 'lng': 2.1}],
      catalog: {'open': true, 'rates': [{'id': 'r1', 'label': 'Visite', 'price_xof': 5000}], 'terms': {'version': 'v1', 'text': 'Clauses du service'}, 'review_days': 3},
    ), {'fieldworkOrder': {'id': 'm9', 'status': 'awaiting_payment'}});
    expect(tester.widget<FilledButton>(find.byKey(const Key('fw-o-submit'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('fw-o-accept')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fw-o-submit')));
    await tester.pumpAndSettle();
    expect(calls.single.$2, {'apiary_id': 'a1', 'rate_id': 'r1', 'terms_version': 'v1', 'accept_terms': true});
  });

  testWidgets('commande CORABEILLE : ni clauses ni case à cocher', (tester) async {
    final calls = await _show(tester, const OrderFormScreen(
      corabeille: true,
      apiaries: [{'id': 'a1', 'name': 'Rucher CORABEILLE', 'commune': 'Dassa', 'lat': 7.7, 'lng': 2.1}],
      catalog: {'open': true, 'rates': [{'id': 'r1', 'label': 'Visite', 'price_xof': 5000}], 'terms': {'version': 'v1', 'text': 'Clauses'}},
    ), {'fieldworkOrder': {'id': 'm9', 'status': 'open'}});
    expect(find.byKey(const Key('fw-o-accept')), findsNothing);
    await tester.tap(find.byKey(const Key('fw-o-submit')));
    await tester.pumpAndSettle();
    expect(calls.single.$2, {'apiary_id': 'a1', 'rate_id': 'r1'});
  });

  testWidgets('apiculteur non validé : pas de dossier possible', (tester) async {
    await _show(tester, const WorkerSpaceScreen(), {
      'fieldworkWorker': {'can_apply': false, 'phone_verified': true, 'worker': null, 'offers': [], 'missions': [], 'payouts': [], 'crew': []},
    });
    expect(find.text('Les missions de terrain sont réservées aux apiculteurs au profil validé.'), findsOneWidget);
    expect(find.byKey(const Key('fw-a-submit')), findsNothing);
  });

  testWidgets('apiculteur : dossier incomplet ne s\'envoie pas', (tester) async {
    await _show(tester, const WorkerSpaceScreen(), {
      'fieldworkWorker': {'can_apply': true, 'phone_verified': true, 'worker': null, 'offers': [], 'missions': [], 'payouts': [], 'crew': []},
    });
    await tester.enterText(find.byKey(const Key('fw-a-commune')), 'Dassa-Zoumé');
    await tester.tap(find.byKey(const Key('fw-a-skill-visite')));
    await tester.enterText(find.byKey(const Key('fw-a-lat')), '7.75');
    await tester.enterText(find.byKey(const Key('fw-a-lng')), '2.18');
    await tester.pumpAndSettle();
    // Sans pièce d'identité : bouton inactif.
    expect(tester.widget<FilledButton>(find.byKey(const Key('fw-a-submit'))).onPressed, isNull);
  });

  testWidgets('apiculteur actif : offres, prise de mission, gains', (tester) async {
    final calls = await _show(tester, const WorkerSpaceScreen(), {
      'fieldworkWorker': {
        'can_apply': true, 'phone_verified': true,
        'worker': {'code': 'AT1234ABCD', 'status': 'active', 'is_online': true},
        'offers': [{'id': 'o1', 'rate_label': 'Récolte', 'commune': 'Savalou', 'distance_km': 4.2, 'worker_share_xof': 9000}],
        'missions': [{..._mission, 'id': 'm2', 'status': 'assigned', 'price_xof': null, 'apiary_lat': 7.9, 'apiary_lng': 2.0}],
        'payouts': [{'id': 'p1', 'amount_xof': 4500, 'status': 'sent'}, {'id': 'p2', 'amount_xof': 3000, 'status': 'pending'}],
        'crew': [],
      },
    });
    expect(find.textContaining('AT1234ABCD'), findsOneWidget);
    expect(find.textContaining('à 4.2 km'), findsOneWidget);
    expect(find.byKey(const Key('fw-start-m2')), findsOneWidget);
    await tester.tap(find.byKey(const Key('fw-accept-o1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldworkAccept').single.$2, {'mission_id': 'o1'});
  });

  testWidgets('équipe (technicien) : missions et dossiers, sans versements ni réglages', (tester) async {
    await _show(tester, const FieldworkBoardScreen(), {
      'fieldworkBoard': {
        'admin': false, 'me': 'u-tech', 'module_on': true, 'settings': {'terms_version': 'v1'},
        'missions': [{..._mission, 'status': 'open', 'needs_team': true, 'radius_km': 20}],
        'workers': [{'user_id': 'w1', 'name': 'Koffi', 'status': 'active', 'skills': ['visite'], 'commune': 'Dassa', 'code': 'AT00000001'}],
        'payouts': [], 'rates': [],
      },
    });
    expect(find.text('Versements'), findsNothing);
    expect(find.byKey(const Key('fw-assign-m1')), findsOneWidget);
    expect(find.byKey(const Key('fw-tcancel-m1')), findsNothing);
    expect(find.byKey(const Key('fw-order-corab')), findsNothing);
  });

  testWidgets('équipe (administration) : versement manuel exige une référence', (tester) async {
    final calls = await _show(tester, const FieldworkBoardScreen(), {
      'fieldworkBoard': {
        'admin': true, 'me': 'u-admin', 'module_on': true, 'settings': {'terms_version': 'v1'},
        'missions': [], 'workers': [], 'rates': [],
        'payouts': [{'id': 'p1', 'kind': 'worker', 'amount_xof': 4500, 'status': 'pending', 'beneficiary_id': 'w1', 'beneficiary_name': 'Koffi'}],
      },
    });
    await tester.tap(find.text('Versements'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fw-mark-p1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('fw-note-send'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('fw-note')), 'MTN-778');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fw-note-send')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldworkPayoutMark').single.$2, {'payout_id': 'p1', 'status': 'sent', 'reference': 'MTN-778'});
  });

  testWidgets('nouveau tarif : rien de pré-rempli, enregistrement bloqué', (tester) async {
    await _show(tester, const RateFormScreen(), {});
    expect(tester.widget<FilledButton>(find.byKey(const Key('fw-r-save'))).onPressed, isNull);
  });

  testWidgets('erreur du serveur traduite', (tester) async {
    await _show(tester, const WorkerSpaceScreen(), {}, fail: {'fieldworkWorker': 'module_off'});
    expect(find.text('Les travaux de terrain ne sont pas encore ouverts.'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });
}
