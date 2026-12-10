// Écran Notifications : autorisation, familles enregistrées sur le compte, essai réel.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/notifications_settings_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp, Checkbox;
import 'package:permission_handler/permission_handler.dart';

import 'fakes.dart';

final _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _fn(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: _json,
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets('familles reçues enregistrées sur le compte ; essai envoyé', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final saved = <Map<String, dynamic>>[];
    var asked = 0;
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        switch (req.url.path) {
          case '/api/app/v1/fn/notificationPrefs':
            return _fn({'sound': true, 'muted': ['annonces']});
          case '/api/app/v1/fn/saveNotificationPrefs':
            saved.add(jsonDecode(req.body) as Map<String, dynamic>);
            return _fn({'sound': true, 'muted': []});
          case '/api/app/v1/fn/pushNativeTest':
            return _fn({'devices': 1, 'sent': 1, 'ready': true});
        }
        return _fn({});
      }),
    );
    await tester.pumpWidget(
      AppScope(
        api: api,
        auth: FakeAuth(signedIn: true),
        cart: Cart(),
        messages: ServerMessages(),
        child: MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: NotificationsSettingsScreen(
            permission: ({bool ask = false}) async {
              if (ask) asked++;
              return asked > 0 ? PermissionStatus.granted : PermissionStatus.denied;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bloquées : touchez pour les autoriser'), findsOneWidget);
    await tester.tap(find.byKey(const Key('notif-allow')));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Autorisées'), findsOneWidget);

    // « Annonces » coupée sur le compte : case décochée ; on la recoche.
    Checkbox sw(String f) => tester.widget<Checkbox>(
      find.descendant(of: find.byKey(Key('notif-family-$f')), matching: find.byType(Checkbox)),
    );
    expect(sw('annonces').value, isFalse);
    expect(sw('commandes').value, isTrue);
    expect(sw('compte').onChanged, isNull); // sécurité du compte : toujours envoyée
    await tester.ensureVisible(find.byKey(const Key('notif-family-annonces')));
    await tester.tap(find.byKey(const Key('notif-family-annonces')));
    await tester.pumpAndSettle();
    expect(saved.single, {'muted': []});

    await tester.ensureVisible(find.byKey(const Key('notif-test')));
    await tester.tap(find.byKey(const Key('notif-test')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Envoyée à 1 téléphone'), findsOneWidget);
  });
}
