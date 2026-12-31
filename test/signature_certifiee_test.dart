// Signature électronique Didit (serveur 0245) : rien quand elle n'est pas exigée ; sinon module natif Didit avec le
// jeton du serveur, puis relecture par le serveur avant la confirmation habituelle.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/certified_signature.dart';
import 'package:corabeille/screens/identity_check.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Builder, BuildContext, Key, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);

Future<(BuildContext, List<(String, Map<String, dynamic>)>)> _ctx(
  WidgetTester tester,
  Map<String, Object? Function(Map<String, dynamic>)> answers,
) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  late BuildContext ctx;
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      final f = answers[name];
      return _ok(f == null ? {'ok': true} : f(body));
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
      home: Scaffold(body: Builder(builder: (c) => (ctx = c, const SizedBox()).$2)),
    ),
  ));
  return (ctx, calls);
}

void main() {
  testWidgets('non exigée : la confirmation continue sans Didit', (tester) async {
    final (ctx, calls) = await _ctx(tester, {'signatureStatus': (_) => {'required': false}});
    expect(await ensureCertifiedSignature(ctx, 'hr_contract', 'c-1'), isTrue);
    expect(calls.map((c) => c.$1), ['signatureStatus']);
  });

  testWidgets('exigée : module natif avec le jeton du serveur, puis relecture', (tester) async {
    String? usedToken;
    identityLauncher = (token, lang) async => (usedToken = token, 'completed').$2;
    addTearDown(() => identityLauncher = (t, l) async => 'cancelled');
    final (ctx, calls) = await _ctx(tester, {
      'signatureStatus': (_) => {'required': true, 'open': true, 'done': false, 'level': 'aes'},
      'signatureStart': (_) => {'request_id': 'req-1', 'session_token': 'tok-1'},
      'signatureRefresh': (_) => {'status': 'signed'},
    });
    final f = ensureCertifiedSignature(ctx, 'hr_contract', 'c-1');
    await tester.pumpAndSettle();
    expect(find.textContaining('niveau avancé'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sig-start')));
    await tester.pumpAndSettle();
    expect(await f, isTrue);
    expect(usedToken, 'tok-1');
    final start = calls.firstWhere((c) => c.$1 == 'signatureStart').$2;
    expect(start, {'type': 'hr_contract', 'subject_id': 'c-1', 'language': 'fr', 'platform': 'native'});
    expect(calls.last.$2, {'request_id': 'req-1'});
  });

  testWidgets('exigée mais pas encore ouverte : arrêt', (tester) async {
    final (ctx, _) = await _ctx(tester, {
      'signatureStatus': (_) => {'required': true, 'open': false, 'done': false, 'level': 'simple'},
    });
    expect(await ensureCertifiedSignature(ctx, 'bourse_contract', 'k-1'), isFalse);
  });
}
