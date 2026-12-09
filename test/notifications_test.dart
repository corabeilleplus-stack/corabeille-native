// Notifications dans l'application : liste, nombre non lu, ouverture avec boutons.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/push.dart' show routeForServerUrl;
import 'package:corabeille/screens/notifications_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

http.Response _ok(Object data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('chaque lien de notification ouvre la bonne page de l\'application', () {
    expect(appRouteForNotification({'kind': 'account_change', 'url': '/membre?vue=compte'}), '/compte');
    expect(appRouteForNotification({'kind': 'order', 'url': '/admin/commandes?q=CMD-7'}), '/equipe/commandes?q=CMD-7');
    expect(appRouteForNotification({'kind': 'x', 'url': '/membre/commandes'}), '/commandes');
    expect(appRouteForNotification({'kind': 'x', 'url': null}), isNull);
    expect(appRouteForNotification({'kind': 'x', 'url': '/attestation/AB'}), isNull);
    expect(routeForServerUrl('/admin/finances'), '/equipe');
    expect(routeForServerUrl('/notifications'), '/notifications');
  });

  testWidgets('liste, ouverture, marquée lue', (tester) async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        final name = req.url.pathSegments.last;
        calls.add((name, req.body.isEmpty ? {} : jsonDecode(req.body) as Map<String, dynamic>));
        if (name == 'notificationsPage') {
          return _ok({
            'items': [
              {
                'id': '11111111-1111-4111-8111-111111111111',
                'kind': 'account_change',
                'title': 'Mot de passe changé',
                'body': 'Le mot de passe de votre compte vient d\'être changé.',
                'url': '/membre?vue=compte',
                'created_at': '2026-12-08T18:32:46Z',
                'read_at': null,
              },
              {
                'id': '22222222-2222-4222-8222-222222222222',
                'kind': 'info',
                'title': 'Bienvenue',
                'body': 'Sans lien',
                'url': null,
                'created_at': '2026-12-08T10:00:00Z',
                'read_at': '2026-12-08T11:00:00Z',
              },
            ],
            'next': null,
          });
        }
        return _ok({'done': true, 'unread': 0});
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
        home: const NotificationsScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Mot de passe changé'), findsOneWidget);
    expect(find.text('Tout marquer comme lu'), findsOneWidget);
    await tester.tap(find.byKey(const Key('notif-11111111-1111-4111-8111-111111111111')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notif-see')), findsOneWidget);
    expect(
      calls.where((c) => c.$1 == 'markNotificationsRead').single.$2,
      {'ids': ['11111111-1111-4111-8111-111111111111']},
    );
    // Sans lien : le texte s'ouvre quand même, sans bouton « Voir ».
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('notif-22222222-2222-4222-8222-222222222222')));
    await tester.pumpAndSettle();
    expect(find.text('Sans lien'), findsWidgets);
    expect(find.byKey(const Key('notif-see')), findsNothing);
  });
}
