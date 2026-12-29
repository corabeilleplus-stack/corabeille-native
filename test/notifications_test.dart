// Notifications dans l'application : liste, nombre non lu, ouverture avec boutons.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/push.dart' show notificationPayload, readNotificationPayload, routeForServerUrl;
import 'package:corabeille/screens/notifications_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Text;
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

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
    expect(routeForServerUrl('/admin/finances'), '/equipe/finances');
    expect(routeForServerUrl('/admin/diagnostics'), '/equipe/diagnostics');
    expect(routeForServerUrl('/admin/reglages?s=comptes&onglet=taches'), '/equipe/comptes?onglet=taches');
    expect(routeForServerUrl('/admin/reglages?s=securite'), '/equipe/comptes?onglet=surveillance');
    expect(routeForServerUrl('/admin/inconnu'), '/equipe');
    expect(routeForServerUrl('/notifications'), '/notifications');
  });

  testWidgets('toucher ouvre la page, lue reste avec « Lu », passagère disparaît, supprimer les lues', (tester) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
              {
                'id': '33333333-3333-4333-8333-333333333333',
                'kind': 'app_update',
                'title': 'Nouvelle version du site',
                'body': 'Quoi de neuf',
                'url': '/maj',
                'created_at': '2026-12-08T09:00:00Z',
                'read_at': null,
              },
            ],
            'next': null,
          });
        }
        return _ok({'done': true, 'unread': 0, 'deleted': 1});
      }),
    );
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/compte', builder: (_, _) => const Scaffold(body: Text('Page compte'))),
      GoRoute(path: '/a-propos', builder: (_, _) => const Scaffold(body: Text('Page version'))),
    ]);
    await tester.pumpWidget(AppScope(
      api: api,
      auth: FakeAuth(signedIn: true),
      cart: Cart(),
      messages: ServerMessages(),
      child: MaterialApp.router(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: router,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Mot de passe changé'), findsOneWidget);
    expect(find.textContaining('· Lu'), findsOneWidget);

    // Toucher : marquée lue et sa page s'ouvre directement.
    await tester.tap(find.byKey(const Key('notif-11111111-1111-4111-8111-111111111111')));
    await tester.pumpAndSettle();
    expect(find.text('Page compte'), findsOneWidget);
    expect(
      calls.where((c) => c.$1 == 'markNotificationsRead').single.$2,
      {'ids': ['11111111-1111-4111-8111-111111111111']},
    );
    router.pop();
    await tester.pumpAndSettle();
    expect(find.textContaining('· Lu'), findsNWidgets(2));

    // Passagère (nouvelle version) : ouverte puis retirée de la liste.
    await tester.tap(find.byKey(const Key('notif-33333333-3333-4333-8333-333333333333')));
    await tester.pumpAndSettle();
    expect(find.text('Page version'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle version du site'), findsNothing);

    // Sans lien : le texte complet s'ouvre, avec « Supprimer » puisqu'elle est lue.
    await tester.tap(find.byKey(const Key('notif-22222222-2222-4222-8222-222222222222')));
    await tester.pumpAndSettle();
    expect(find.text('Sans lien'), findsWidgets);
    expect(find.byKey(const Key('notif-see')), findsNothing);
    expect(find.byKey(const Key('notif-delete-one')), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    // Supprimer toutes les lues, après confirmation.
    await tester.tap(find.byKey(const Key('notif-delete-read')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('notif-delete-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'deleteNotifications').single.$2, {'all_read': true});
    expect(find.text('Mot de passe changé'), findsNothing);
    expect(find.text('Bienvenue'), findsNothing);
  });

  test('contenu caché des notifications : lien et identifiant', () {
    const id = '11111111-1111-4111-8111-111111111111';
    final p = notificationPayload('/membre/commandes', id);
    expect(readNotificationPayload(p).url, '/membre/commandes');
    expect(readNotificationPayload(p).nid, id);
    expect(readNotificationPayload('/livreur').url, '/livreur');
    expect(readNotificationPayload('/livreur').nid, isNull);
    expect(notificationPayload('/fil', null), '/fil');
  });
}
