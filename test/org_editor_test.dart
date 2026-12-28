// Lot N1 (25/12/2026) : espace organisation complet sur tablette ou ordinateur, lecture seule sur téléphone.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/org_editor.dart';
import 'package:corabeille/screens/org_space.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, TextButton;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
const _org = 'org-1';
const _prog = '11111111-2222-4333-8444-555555555555';
const _sess = '22222222-2222-4333-8444-555555555555';

Map<String, dynamic> _program({String status = 'draft', String linkMode = 'path'}) => {
      'id': _prog, 'title': 'Journée du miel', 'status': status, 'source': 'own', 'price_mode': 'free', 'seats': 50,
      'registration_mode': 'open', 'link_mode': linkMode, 'themes': [], 'tools': [], 'slug': 'journee-miel',
      'sessions': [
        {'id': _sess, 'title': 'Matinée', 'mode': 'onsite', 'position': 0, 'place_label': 'Bohicon', 'starts_at': '2027-02-10T08:00:00Z', 'ends_at': '2027-02-10T11:00:00Z'},
      ],
      'offers': [], 'services': [], 'transfers': [],
    };

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home,
    {Map<String, dynamic>? program, bool ready = false, bool desktop = true, List<Map<String, dynamic>> participants = const []}) async {
  tester.view.physicalSize = desktop ? const Size(1280, 2400) : const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  DeviceCaps.debugOverride = desktop ? DeviceCaps.desktop : DeviceCaps.phone;
  addTearDown(() => DeviceCaps.debugOverride = DeviceCaps.phone);
  final calls = <(String, Map<String, dynamic>)>[];
  final partner = {
    'id': _org, 'name': 'Ruche Verte SARL', 'org_status': 'approved', 'org_tier': 'ambassador', 'my_role': 'owner',
    'type': 'entreprise', 'contact_phone': '+229 0100000000', 'legal_ids': {'ifu': '3202600000000'}, 'documents': ['partner-docs/u1/a.pdf'],
    'pack_balance_xof': 0, 'programs': [program ?? _program()],
  };
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'orgSpace' => _ok({'partners': [partner], 'plans': []}),
        'orgThemes' => _ok({'themes': [{'code': 'apiculture', 'label_fr': 'Apiculture', 'label_en': 'Beekeeping'}]}),
        'orgProgramSave' => _ok({'id': _prog}),
        'orgProgramReadiness' => _ok({
            'ready': {'ready': ready, 'missing': ready ? [] : ['offers', 'poster']},
            'tool_quote': {'applies': false},
            'link': {'open': false, 'reason': 'not_published'},
            'account_required': false,
          }),
        'orgProgramSubmit' => _ok({'auto': {'action': 'published'}}),
        'orgParticipants' => _ok({'participants': participants, 'account_required': false}),
        _ => _ok(true),
      };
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

Future<void> _pickNow(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'OK'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'OK'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ordinateur : créer un événement depuis Mon organisation', (tester) async {
    final calls = await _show(tester, const OrgSpaceScreen());
    await _tap(tester, 'os-create-$_org');
    await tester.enterText(find.byKey(const Key('ox-c-title')), 'Journée du miel');
    await tester.enterText(find.byKey(const Key('ox-c-seats')), '50');
    await tester.enterText(find.byKey(const Key('ox-c-location')), 'Bohicon');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ox-c-save'))).onPressed, isNull);
    await _pickNow(tester, 'ox-c-starts');
    await _pickNow(tester, 'ox-c-ends');
    await _tap(tester, 'ox-c-save');
    final r = calls.where((c) => c.$1 == 'orgProgramSave').single.$2;
    expect(r['partner_id'], _org);
    expect(r['source'], 'own');
    expect(r['seats'], 50);
    expect(r['price_mode'], 'free');
    final d = r['own_details'] as Map<String, dynamic>;
    expect(d['location'], 'Bohicon');
    expect('${d['starts_at']}', endsWith('+01:00'));
    expect(DateTime.parse('${d['ends_at']}').difference(DateTime.parse('${d['starts_at']}')), const Duration(hours: 2));
    // L'éditeur s'ouvre ensuite sur l'événement créé.
    expect(find.byKey(const Key('ox-tab-details')), findsOneWidget);
  });

  testWidgets('ordinateur : ajouter une séance et une formule payante', (tester) async {
    final calls = await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog));
    await _tap(tester, 'ox-tab-sessions');
    expect(find.byKey(const Key('ox-s-$_sess')), findsOneWidget);
    await _tap(tester, 'ox-s-add');
    await tester.enterText(find.byKey(const Key('ox-sf-title')), 'Après-midi');
    await tester.enterText(find.byKey(const Key('ox-sf-place_label')), 'Abomey');
    await _pickNow(tester, 'ox-sf-starts');
    await _pickNow(tester, 'ox-sf-ends');
    await _tap(tester, 'ox-sf-save');
    final sv = calls.where((c) => c.$1 == 'orgSessionSave').single.$2;
    expect(sv['program_id'], _prog);
    expect(sv['id'], isNull);
    expect(sv['position'], 1);
    expect(sv['mode'], 'onsite');
    expect(sv['place_label'], 'Abomey');
    expect(sv['meeting_url'], isNull);

    await _tap(tester, 'ox-tab-offers');
    await _tap(tester, 'ox-o-add');
    await tester.enterText(find.byKey(const Key('ox-of-label')), 'Place standard');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ox-of-save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('ox-of-price')), '5000');
    await tester.pump();
    await _tap(tester, 'ox-of-save');
    final of = calls.where((c) => c.$1 == 'orgOfferSave').single.$2;
    expect(of, containsPair('nature', 'paid'));
    expect(of, containsPair('price_xof', 5000));
    expect(of, containsPair('scope', 'all'));
    expect(of['session_ids'], isEmpty);
  });

  testWidgets('ordinateur : publication bloquée tant que tout n\'est pas prêt', (tester) async {
    await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog));
    await _tap(tester, 'ox-tab-publish');
    expect(find.byKey(const Key('ox-p-miss-offers')), findsOneWidget);
    expect(find.byKey(const Key('ox-p-miss-poster')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('ox-p-submit'))).onPressed, isNull);
  });

  testWidgets('ordinateur : tout est prêt, envoi pour publication', (tester) async {
    final calls = await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog), ready: true);
    await _tap(tester, 'ox-tab-publish');
    expect(find.byKey(const Key('ox-p-green')), findsOneWidget);
    await _tap(tester, 'ox-p-submit');
    expect(calls.where((c) => c.$1 == 'orgProgramSubmit').single.$2, {'id': _prog});
  });

  testWidgets('téléphone : éditeur en lecture, aucun ajout ni création', (tester) async {
    await _show(tester, const OrgSpaceScreen(), desktop: false);
    expect(find.byKey(const Key('os-create-$_org')), findsNothing);
    expect(find.byKey(const Key('os-fix-$_org')), findsNothing);
    await _tap(tester, 'os-edit-$_prog');
    await _tap(tester, 'ox-tab-sessions');
    expect(find.byKey(const Key('ox-s-$_sess')), findsOneWidget);
    expect(find.byKey(const Key('ox-s-add')), findsNothing);
    expect(find.byKey(const Key('ox-s-del-$_sess')), findsNothing);
  });

  testWidgets('ordinateur : désinscrire un participant payé (remboursé en entier)', (tester) async {
    final calls = await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog),
        program: _program(status: 'published'),
        participants: [
          {'id': 'b1', 'full_name': 'Awa', 'pay_status': 'paid', 'offer': {'label': 'Place standard'}},
          {'id': 'b2', 'full_name': 'Koffi', 'pay_status': 'refunded', 'cancelled_at': '2027-01-01T00:00:00Z'},
        ]);
    await _tap(tester, 'ox-tab-participants');
    expect(find.text('1 inscrits'), findsOneWidget);
    expect(find.byKey(const Key('ox-pa-remove-b2')), findsNothing);
    await _tap(tester, 'ox-pa-remove-b1');
    expect(find.textContaining('remboursé en entier'), findsOneWidget);
    await _tap(tester, 'ox-confirm');
    expect(calls.where((c) => c.$1 == 'orgParticipantCancel').single.$2, {'beneficiary_id': 'b1'});
  });

  testWidgets('ordinateur : accepter une candidature en attente avec une note (28/12/2026)', (tester) async {
    final calls = await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog),
        program: _program(status: 'published'),
        participants: [
          {'id': 'b3', 'full_name': 'Afi', 'status': 'pending', 'offer': {'label': 'Place standard'}},
          {'id': 'b4', 'full_name': 'Codjo', 'status': 'approved'},
        ]);
    await _tap(tester, 'ox-tab-participants');
    expect(find.textContaining('En attente'), findsOneWidget);
    expect(find.byKey(const Key('ox-pa-approve-b4')), findsNothing);
    await _tap(tester, 'ox-pa-approve-b3');
    await tester.enterText(find.byKey(const Key('ox-pa-note')), 'Bienvenue');
    await _tap(tester, 'ox-pa-decide');
    expect(calls.where((c) => c.$1 == 'orgBeneficiaryDecide').single.$2, {'id': 'b3', 'approve': true, 'note': 'Bienvenue'});
  });

  testWidgets('ordinateur : publié avec sous-domaine, le lien court est affiché (27/12/2026)', (tester) async {
    await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog), program: _program(status: 'published', linkMode: 'subdomain'));
    await _tap(tester, 'ox-tab-publish');
    expect((tester.widget(find.byKey(const Key('ox-p-url'))) as dynamic).data, 'https://journee-miel.corabeille.com');
  });

  testWidgets('ordinateur : publié sans sous-domaine, le lien /e/ reste affiché', (tester) async {
    await _show(tester, const OrgProgramEditorScreen(partnerId: _org, programId: _prog), program: _program(status: 'published'));
    await _tap(tester, 'ox-tab-publish');
    expect((tester.widget(find.byKey(const Key('ox-p-url'))) as dynamic).data, 'https://corabeille.com/e/journee-miel');
  });

  testWidgets('ordinateur : le responsable corrige la fiche', (tester) async {
    final calls = await _show(tester, const OrgSpaceScreen());
    await _tap(tester, 'os-fix-$_org');
    expect(find.text('Ruche Verte SARL'), findsWidgets);
    await tester.enterText(find.byKey(const Key('os-f-city')), 'Bohicon');
    await tester.pump();
    await _tap(tester, 'os-send');
    final u = calls.where((c) => c.$1 == 'orgPartnerUpdate').single.$2;
    expect(u['partner_id'], _org);
    final f = u['fields'] as Map<String, dynamic>;
    expect(f['city'], 'Bohicon');
    expect(f['legal_ids'], {'ifu': '3202600000000'});
    expect(f['documents'], ['partner-docs/u1/a.pdf']);
    expect(f['type'], 'entreprise');
  });
}
