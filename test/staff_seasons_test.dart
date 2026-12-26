// Lot N7d (26/12/2026) : saisons et fêtes côté équipe.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_seasons.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp, SwitchListTile;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, {bool admin = true}) async {
  tester.view.physicalSize = const Size(1100, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (name) {
        'seasonBoard' => _ok({
            'events': [
              {'id': 'e1', 'code': 'noel', 'kind': 'fete', 'label_fr': 'Noël', 'label_en': 'Christmas', 'countries': ['BEN'], 'regions': [], 'audiences': [], 'start_md': '12-24', 'end_md': '12-26', 'start_date': null, 'end_date': null, 'priority': 80, 'theme': {'accent': '#C62828', 'motif': 'stars'}, 'greet': true, 'greeting_fr': 'Joyeux Noël', 'greeting_en': null, 'premium': false, 'active': true, 'note': null, 'sent_count': 12},
            ],
            'settings': {'design_auto': true, 'greetings_auto': false},
            'active_today': ['noel'],
            'can_settings': admin,
          }),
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
      home: const StaffSeasonsScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('liste, moment en cours et interrupteurs de l\'administration', (tester) async {
    final calls = await _show(tester);
    expect(find.textContaining('En cours'), findsOneWidget);
    expect(find.textContaining('12 vœu(x)'), findsOneWidget);
    await _tap(tester, 'sn-setting-greetings_auto');
    expect(calls.where((c) => c.$1 == 'seasonSettingsSave').single.$2, {'greetings_auto': true});
  });

  testWidgets('responsable marketing : interrupteurs en lecture seule', (tester) async {
    await _show(tester, admin: false);
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('sn-setting-design_auto'))).onChanged, isNull);
    expect(find.text("Seule l'administration peut changer ces deux interrupteurs."), findsOneWidget);
  });

  testWidgets('nouveau moment chaque année, vœu obligatoire en français s\'il est activé', (tester) async {
    final calls = await _show(tester);
    await _tap(tester, 'sn-add');
    await _type(tester, 'sn-f-code', 'Fete-Miel');
    await _type(tester, 'sn-f-fr', 'Fête du miel');
    await _type(tester, 'sn-f-en', 'Honey day');
    await _type(tester, 'sn-f-startMd', '05-20');
    await _type(tester, 'sn-f-endMd', '05-21');
    await _tap(tester, 'sn-f-aud-member');
    await _tap(tester, 'sn-f-greet');
    expect(tester.widget<FilledButton>(find.byKey(const Key('sn-f-save'))).onPressed, isNull);
    await _type(tester, 'sn-f-greetFr', 'Bonne fête du miel !');
    await _tap(tester, 'sn-f-save');
    final e = calls.where((c) => c.$1 == 'seasonEventSave').single.$2;
    expect(e['code'], 'fete-miel');
    expect(e['countries'], ['BEN']);
    expect(e['audiences'], ['member']);
    expect(e['start_md'], '05-20');
    expect(e['start_date'], isNull);
    expect(e['priority'], 50);
    expect(e['greet'], isTrue);
    expect(e['greeting_fr'], 'Bonne fête du miel !');
    expect(e['theme'], {'accent': '#D4AF37', 'motif': 'none', 'animation': 'none'});
    expect(find.byKey(const Key('sn-f-save')), findsNothing);
  });
}
