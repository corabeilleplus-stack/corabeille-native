// Relation client : recherche et nouvelle fiche ; fiche : étape, accord de relance ; marketing en lecture.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_crm.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
http.Response _no() =>
    http.Response(jsonEncode({'ok': false, 'status': 403, 'error': 'Accès non autorisé.'}), 403, headers: _json);
const _id = '11111111-2222-4333-8444-555555555555';
final _contact = {
  'id': _id,
  'full_name': 'Awa Dossou',
  'email': 'awa@exemple.bj',
  'phone': '+22990000000',
  'stage': 'interest',
  'prospect_status': 'contacte',
  'consent_status': 'unknown',
  'consent_channels': <String>[],
};

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, {bool writer = true}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'contactsSearch':
          return _ok({
            'items': [_contact],
            'total': 1,
            'has_more': false,
            'stages': {'discovery': 3, 'interest': 1},
            'can_write': writer,
          });
        case 'contactGet':
          return _ok(_contact);
        case 'contactHistory':
          if (!writer) return _no();
          return _ok({
            'orders': [
              {'id': 'o1', 'order_number': 'CMD-12', 'total_xof': 15000, 'created_at': '2026-12-01T10:00:00Z'},
            ],
            'registrations': [],
            'messages': [],
            'events': [
              {'id': 'e1', 'kind': 'created', 'created_at': '2026-11-30T10:00:00Z'},
            ],
          });
        case 'contactSave':
          return _ok({..._contact, 'id': _id});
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
  test('relance seulement avec l\'accord pour ce canal', () {
    expect(canContact({'consent_status': 'given', 'consent_channels': ['email']}, 'email'), isTrue);
    expect(canContact({'consent_status': 'given', 'consent_channels': ['email']}, 'whatsapp'), isFalse);
    expect(canContact({'consent_status': 'refused', 'consent_channels': ['email']}, 'email'), isFalse);
  });

  testWidgets('liste, vue « À relancer », nouvelle fiche', (tester) async {
    final calls = await _show(tester, const CrmScreen());
    expect(find.text('Awa Dossou'), findsOneWidget);
    expect(find.text('Découverte (3)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('crm-view-relances')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'contactsSearch').last.$2['view'], 'relances');
    await tester.tap(find.byKey(const Key('crm-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('crm-f-name')), 'Koffi Agbo');
    await tester.enterText(find.byKey(const Key('crm-f-email')), 'Koffi@Exemple.bj');
    await tester.tap(find.byKey(const Key('crm-f-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'contactSave').single.$2, {
      'values': {'full_name': 'Koffi Agbo', 'email': 'koffi@exemple.bj', 'stage': 'discovery'},
    });
  });

  testWidgets('fiche : historique, changer l\'accord de relance', (tester) async {
    final calls = await _show(tester, const CrmContactScreen(id: _id));
    expect(find.textContaining('CMD-12'), findsOneWidget);
    expect(find.text('Accord inconnu'), findsOneWidget);
    expect(find.byKey(const Key('crm-wa')), findsNothing);
    await tester.tap(find.byKey(const Key('crm-consent')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crm-cs-given')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crm-ch-whatsapp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crm-consent-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'contactSave').single.$2, {
      'id': _id,
      'values': {'consent_status': 'given', 'consent_channels': ['whatsapp']},
    });
  });

  testWidgets('marketing : lecture seule', (tester) async {
    await _show(tester, const CrmContactScreen(id: _id), writer: false);
    expect(find.text('Awa Dossou'), findsWidgets);
    expect(find.byKey(const Key('crm-stage')), findsNothing);
    expect(find.text('Historique'), findsNothing);
  });
}
