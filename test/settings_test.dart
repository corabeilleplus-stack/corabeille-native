// Réglages de l'équipe : catégories selon le rôle, identité confirmée avant chaque
// enregistrement, rubriques sensibles sur le site pour l'administration seule.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_settings.dart';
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

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home, {
  String role = 'admin',
  FakeAuth? auth,
}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path == '/api/app/v1/moi') {
        return http.Response(
          jsonEncode({'id': 'u1', 'full_name': 'Corneille', 'role': role, 'spaces': ['equipe']}),
          200,
          headers: _json,
        );
      }
      final name = req.url.pathSegments.last;
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'fieldBoard':
          return _ok({
            'can_edit_settings': role == 'admin' || role == 'operations_manager',
            'settings': {
              'work_hours_enabled': true,
              'work_days': [1, 2, 3, 4, 5],
              'work_start': '08:00:00',
              'work_end': '17:00:00',
              'sos_phone': '+22990000000',
              'alert_roles': ['admin', 'operations_manager'],
            },
          });
        case 'moduleStates':
          return _ok([
            {'key': 'directs', 'enabled': true},
            {'key': 'prets', 'enabled': false},
          ]);
        case 'moduleSwitchBoard':
          return _ok({'ready': true, 'log': []});
      }
      return _ok({'ok': true});
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: auth ?? FakeAuth(signedIn: true),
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
  test('catégories selon le rôle (comme le site)', () {
    expect(settingsFor('shop_manager').map((c) => c.key), ['ventes', 'commandes', 'livraison']);
    expect(settingsFor('operations_manager').map((c) => c.key), ['livraison', 'terrain']);
    expect(settingsFor('member'), isEmpty);
    expect(settingsFor('admin').length, 15);
    expect(siteSettingsPath('securite'), '/admin/reglages?s=securite');
  });

  testWidgets('centre : le gestionnaire boutique ne voit que ses catégories', (tester) async {
    await _show(tester, const SettingsCenterScreen(), role: 'shop_manager');
    expect(find.byKey(const Key('set-cat-commandes')), findsOneWidget);
    expect(find.byKey(const Key('set-cat-securite')), findsNothing);
    expect(find.byKey(const Key('set-cat-ia')), findsNothing);
  });

  testWidgets('terrain : rien n\'est envoyé si l\'identité n\'est pas confirmée', (tester) async {
    final auth = FakeAuth(signedIn: true)
      ..bioAvailable = true
      ..unlockResults = [false, true];
    final calls = await _show(tester, const SettingsSectionScreen(sectionKey: 'terrain', poll: false), auth: auth);
    await tester.tap(find.byKey(const Key('set-f-day-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldSaveSettings'), isEmpty);
    expect(find.text('Identité non confirmée : rien n\'a été changé.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    expect(auth.unlockCalls, 2);
    expect(calls.where((c) => c.$1 == 'fieldSaveSettings').single.$2, {
      'work_hours_enabled': true,
      'work_days': [1, 2, 3, 4, 5, 6],
      'work_start': '08:00',
      'work_end': '17:00',
      'sos_phone': '+22990000000',
      'alert_roles': ['admin', 'operations_manager'],
    });
  });

  testWidgets('modules : interrupteur après confirmation', (tester) async {
    final calls = await _show(tester, const SettingsSectionScreen(sectionKey: 'modules', poll: false));
    await tester.tap(find.byKey(const Key('set-mod-prets')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'moduleSetEnabled').single.$2, {'key': 'prets', 'enabled': true});
  });

  testWidgets('rubrique sensible : bouton du site pour l\'administration seule', (tester) async {
    await _show(tester, const SettingsSectionScreen(sectionKey: 'securite'));
    expect(find.byKey(const Key('set-site')), findsOneWidget);
  });

  testWidgets('rubrique pas encore native : pas de lien du site hors administration', (tester) async {
    await _show(tester, const SettingsSectionScreen(sectionKey: 'livraison'), role: 'shop_manager');
    expect(find.byKey(const Key('set-site')), findsNothing);
    expect(find.textContaining('prochaine version'), findsOneWidget);
  });
}
