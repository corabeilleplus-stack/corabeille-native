// Verrouillage de l'application : échec expliqué, nouvel essai, ou déconnexion.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/main.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets('échec puis réussite ; « Me déconnecter à la place »', (tester) async {
    final auth = FakeAuth(signedIn: true)
      ..bioOn = true
      ..unlockResults = [false, true];
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'items': [], 'page': 0, 'next_page': null}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    await tester.pumpWidget(CorabeilleApp(api: api, auth: auth));
    await tester.pumpAndSettle();
    expect(find.text('Application verrouillée'), findsOneWidget);
    expect(find.textContaining('Déverrouillage non abouti'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unlock')));
    await tester.pumpAndSettle();
    expect(find.text('Application verrouillée'), findsNothing);
    expect(auth.unlockCalls, 2);
  });

  // Audit du 28/12/2026 (N-01) : aucune donnée visible avant l'empreinte ni dans l'aperçu des
  // applications récentes.
  Api quietApi() => Api(
        base: 'https://exemple.test',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'items': [], 'page': 0, 'next_page': null}),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );

  testWidgets('arrière-plan : écran neutre ; retour rapide : rien à refaire', (tester) async {
    final auth = FakeAuth(signedIn: true)
      ..bioOn = true
      ..unlockResults = [true];
    await tester.pumpWidget(CorabeilleApp(api: quietApi(), auth: auth));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-cover')), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byKey(const Key('privacy-cover')), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-cover')), findsNothing);
    expect(find.text('Application verrouillée'), findsNothing);
    expect(auth.unlockCalls, 1);
  });

  testWidgets('sans verrou activé : pas d\'écran neutre', (tester) async {
    final auth = FakeAuth(signedIn: true);
    await tester.pumpWidget(CorabeilleApp(api: quietApi(), auth: auth));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byKey(const Key('privacy-cover')), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(auth.unlockCalls, 0);
  });
}
