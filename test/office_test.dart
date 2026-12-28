// Outils de bureau natifs (parité du 28/12/2026) : documents et messages, atelier d'images IA.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_ai_images.dart';
import 'package:corabeille/screens/staff_center.dart';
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
        return http.Response(jsonEncode({'ok': false, 'status': 403, 'error': fail[name]}), 403, headers: _json);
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




const _center = {
  'is_admin': false,
  'counts': {'sent': 3, 'failed': 1},
  'natures': [
    {'code': 'facture', 'label': 'Facture', 'family': 'money_in', 'subject': 'Votre facture {numero}', 'body': 'Bonjour {nom}, voici votre facture.', 'button_label': '', 'channels_member': ['app', 'email'], 'channels_guest': ['email'], 'mailbox': 'factures', 'active': true},
  ],
  'outbox': [{'id': 'o1', 'nature': 'facture', 'channel': 'email', 'to_hash': '#ab12cd34', 'subject': 'Votre facture F-2026-001', 'status': 'failed', 'attempts': 2, 'error': 'email_failed', 'created_at': '2026-12-28T10:00:00Z'}],
  'documents': [{'id': 'd1', 'number': 'F-2026-001', 'title': 'Facture', 'recipient_name': 'Awa', 'issued_at': '2026-12-28T10:00:00Z', 'amount_xof': 12000, 'status': 'issued', 'has_pdf': false}],
  'mailboxes': [{'key': 'facture', 'address': 'factures@corabeille.com'}],
  'settings': {'sender_name': 'CORABEILLE', 'signature': '', 'legal_footer': '', 'whatsapp_needs_consent': true},
};

void main() {
  for (final lang in ['fr', 'en']) {
    testWidgets('centre : journal masqué, échec traduit ($lang)', (tester) async {
      final calls = await _show(tester, const StaffCenterScreen(), {'centerBoard': _center}, lang: lang);
      expect(calls.single.$2, {'status': 'all'});
      expect(find.textContaining('#ab12cd34'), findsOneWidget);
      expect(find.textContaining(lang == 'fr' ? 'e-mail refusé' : 'e-mail'), findsWidgets);
    });
  }

  testWidgets('centre (comptabilité) : modèles et réglages en lecture seule', (tester) async {
    await _show(tester, const StaffCenterScreen(), {'centerBoard': _center});
    await tester.tap(find.byKey(const Key('ce-tab-documents')));
    await tester.pumpAndSettle();
    expect(find.text('PDF en préparation.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ce-tab-templates')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ce-open-facture')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ce-f-save')), findsNothing);
    await tester.tap(find.byKey(const Key('ce-tab-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ce-s-save')), findsNothing);
  });

  testWidgets('centre (administration) : modèle enregistré, boîte de la nature reconnue', (tester) async {
    final calls = await _show(tester, const StaffCenterScreen(), {'centerBoard': {..._center, 'is_admin': true}});
    await tester.tap(find.byKey(const Key('ce-tab-templates')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ce-open-facture')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ce-f-subject')), 'Facture {numero} de CORABEILLE');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ce-f-save')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'centerNatureSave').single.$2;
    expect(body['subject'], 'Facture {numero} de CORABEILLE');
    expect(body['mailbox'], 'facture');
    expect(body['channels_member'], ['app', 'email']);
  });

  test('boîte d\'envoi : pluriel ramené au singulier', () {
    expect(mailboxValue([{'key': 'commande'}], 'commandes'), 'commande');
    expect(mailboxValue([{'key': 'x'}], 'autre'), 'autre');
  });

  testWidgets('atelier IA : boutique limitée aux étiquettes, création éteinte', (tester) async {
    await _show(tester, const StaffAiImagesScreen(), {
      'aiImageStudio': {'ready': true, 'provider': true, 'enabled': false, 'daily_cap': 20, 'recent_count': 0, 'is_admin': false, 'roles': ['shop_manager'], 'items': []},
    });
    expect(find.text('Fond d\'étiquette'), findsOneWidget);
    expect(find.byKey(const Key('ai-enabled')), findsNothing);
    await tester.enterText(find.byKey(const Key('ai-desc')), 'Rucher au lever du soleil');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('ai-generate'))).onPressed, isNull);
  });

  testWidgets('atelier IA (administration) : création demandée au serveur', (tester) async {
    final calls = await _show(tester, const StaffAiImagesScreen(), {
      'aiImageStudio': {'ready': true, 'provider': true, 'enabled': true, 'daily_cap': 20, 'recent_count': 2, 'is_admin': true, 'roles': ['admin'], 'items': []},
      'aiImageGenerate': {'id': '12345678-aaaa', 'url': null},
    });
    expect(find.textContaining('2 image(s) sur 20'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ai-desc')), 'Abeilles sur fleurs de karité');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-generate')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'aiImageGenerate').single.$2, {'purpose': 'affiche', 'format': 'portrait', 'description': 'Abeilles sur fleurs de karité'});
  });
}
