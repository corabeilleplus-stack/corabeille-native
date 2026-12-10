// Synchronisation instantanée : un signal venu d'un autre appareil relit l'écran concerné,
// et seulement lui (core/live_sync.dart).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/live_sync.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/my_tasks.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

void main() {
  testWidgets('« tâches » changé ailleurs : la liste est relue ; un autre sujet ne la relit pas', (tester) async {
    var calls = 0;
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        if (req.url.pathSegments.last == 'myTasks') calls++;
        return http.Response(
          jsonEncode({'ok': true, 'status': 200, 'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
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
        home: const MyTasksScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(calls, 1);

    LiveSync.instance.emit('profile');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(calls, 1);

    LiveSync.instance.emit('tasks');
    LiveSync.instance.emit('tasks'); // regroupés
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });
}
