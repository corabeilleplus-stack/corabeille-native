// Pages publiques natives (parité du 28/12/2026) : services et offres publiés, offre fermée sans
// candidature, formulaire envoyé avec le compte (memberRequestSubmit), visiteur invité à se connecter.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/public_pages.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home, Map<String, Object> data,
    {String lang = 'fr', bool signedIn = true}) async {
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
      final d = data[name];
      if (d is Map<String, Object> Function(Map<String, dynamic>)) return _ok(d(body));
      return _ok(d ?? {});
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

const _opp = {
  'id': '11111111-1111-4111-8111-111111111111',
  'slug': 'stage-miellerie',
  'title': 'Stage à la miellerie',
  'summary': 'Trois mois au cœur de la production.',
  'location': 'Abomey-Calavi',
  'deadline': '2099-01-31',
  'is_closed': false,
  'mailbox': {'id': 'b1', 'address': 'rh@corabeille.com', 'label': 'Recrutement', 'phone': null, 'whatsapp': null},
};

void main() {
  for (final lang in ['fr', 'en']) {
    testWidgets('services publiés ($lang)', (tester) async {
      await _show(tester, const ServicesScreen(), {
        'publicServices': {
          'items': [
            {'id': 's1', 'slug': 'pollinisation', 'title': 'Pollinisation', 'summary': 'Ruches posées chez vous.'},
          ],
        },
      }, lang: lang);
      expect(find.byKey(const Key('pp-service-pollinisation')), findsOneWidget);
      expect(find.text(lang == 'fr' ? 'Nos services' : 'Our services'), findsOneWidget);
    });
  }

  testWidgets('aucune offre : message clair', (tester) async {
    await _show(tester, const OpportunitiesScreen(), {'publicOpportunities': {'items': []}});
    expect(find.text('Aucune offre pour le moment.'), findsOneWidget);
  });

  testWidgets('offre fermée : pas de candidature', (tester) async {
    await _show(tester, const PublicItemScreen(kind: 'opportunite', slug: 'stage-miellerie'), {
      'publicOpportunities': {'item': {..._opp, 'is_closed': true}},
    });
    expect(find.textContaining('Cette offre est fermée'), findsOneWidget);
    expect(find.byKey(const Key('pp-write')), findsNothing);
  });

  testWidgets('visiteur : invité à se connecter, coordonnées directes', (tester) async {
    await _show(tester, const PublicItemScreen(kind: 'opportunite', slug: 'stage-miellerie'), {
      'publicOpportunities': {'item': _opp},
    }, signedIn: false);
    expect(find.byKey(const Key('pp-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('pp-write')), findsNothing);
    expect(find.text('rh@corabeille.com'), findsOneWidget);
  });

  testWidgets('candidature : formulaire prérempli, accord exigé, envoyée avec le compte', (tester) async {
    final calls = await _show(tester, const PublicItemScreen(kind: 'opportunite', slug: 'stage-miellerie'), {
      'publicOpportunities': {'item': _opp},
      'accountGet': {'full_name': 'Afi Kodjo', 'email': 'afi@exemple.bj', 'phone': '+22901971234'},
      'memberRequestSubmit': {'submitted': true, 'reference': 'CB-DEM-2026-0007'},
    });
    await tester.tap(find.byKey(const Key('pp-write')));
    await tester.pumpAndSettle();
    expect(find.text('Afi Kodjo'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pp-body')), 'Je souhaite apprendre la transformation du miel.');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('pp-send'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('pp-consent')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pp-send')));
    await tester.pumpAndSettle();
    final sent = calls.firstWhere((c) => c.$1 == 'memberRequestSubmit').$2;
    expect(sent['source_type'], 'opportunite');
    expect(sent['source_id'], _opp['id']);
    expect(sent['sender_email'], 'afi@exemple.bj');
    expect(sent['consent'], true);
    expect(sent.containsKey('captcha_token'), isFalse);
  });

  testWidgets('contact : coordonnées officielles et message', (tester) async {
    final calls = await _show(tester, const ContactScreen(), {
      'accountGet': {'full_name': 'Afi Kodjo', 'email': 'afi@exemple.bj'},
      'memberRequestSubmit': {'submitted': true, 'reference': ''},
    });
    expect(find.text('+229 01 69 92 70 70'), findsOneWidget);
    expect(find.text('info@corabeille.com'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pp-write')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pp-body')), 'Bonjour, je voudrais commander en gros.');
    await tester.tap(find.byKey(const Key('pp-consent')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pp-send')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'memberRequestSubmit').$2['source_type'], 'contact');
  });
}
