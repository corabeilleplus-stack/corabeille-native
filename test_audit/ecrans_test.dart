// Audit des écrans natifs (31/12/2026) : chaque écran sans paramètre du routeur, sur cinq tailles d'appareil
// (petit téléphone 320 × 568, téléphone 360 × 780, grand téléphone 412 × 915, tablette 820 × 1180, fenêtre
// 1280 × 800) et en gros caractères (×1,3) sur le petit téléphone. Relevé : débordements de mise en page (« overflowed
// by »), autres erreurs de rendu, textes restés sous forme de clé. Serveur simulé (réponses vides), compte connecté
// « admin ». Lancement : flutter test test_audit/ecrans_test.dart ; résultat dans build/audit-ecrans.json.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/main.dart' show buildRouter;
import 'package:corabeille/ui/common.dart';
import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter/widgets.dart' show MediaQuery, MediaQueryData, TextScaler, Text, Builder, View, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import '../test/fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

List<String> staticRoutes() {
  final src = File('lib/main.dart').readAsStringSync();
  final out = <String>{};
  for (final m in RegExp(r"GoRoute\(\s*path:\s*'(/[^']*)'").allMatches(src)) {
    final p = m.group(1)!;
    if (!p.contains(':')) out.add(p);
  }
  return out.toList()..sort();
}

void main() {
  final sizes = <(String, Size, double)>[
    ('telephone-320', const Size(320, 568), 1.0),
    ('telephone-320-gros', const Size(320, 568), 1.3),
    ('telephone-360', const Size(360, 780), 1.0),
    ('telephone-412', const Size(412, 915), 1.0),
    ('tablette-820', const Size(820, 1180), 1.0),
    ('fenetre-1280', const Size(1280, 800), 1.0),
  ];
  final results = <Map<String, Object?>>[];

  tearDownAll(() {
    Directory('build').createSync(recursive: true);
    File('build/audit-ecrans.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(results));
    final over = results.where((r) => (r['debordements'] as List).isNotEmpty).length;
    final err = results.where((r) => (r['erreurs'] as List).isNotEmpty).length;
    // ignore: avoid_print
    print('écrans × tailles : ${results.length} ; avec débordement : $over ; avec autre erreur : $err');
  });

  for (final route in staticRoutes()) {
    testWidgets('écran $route', (tester) async {
      final api = Api(
        base: 'https://exemple.test',
        client: MockClient((req) async {
          if (req.url.path == '/api/app/v1/moi') {
            return http.Response(jsonEncode({'id': 'u1', 'role': 'admin', 'full_name': 'Audit'}), 200, headers: _json);
          }
          return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': {}}), 200, headers: _json);
        }),
      );
      for (final (name, size, scale) in sizes) {
        final overflows = <String>[];
        final errors = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (FlutterErrorDetails d) {
          final msg = d.exceptionAsString();
          (msg.contains('overflowed by') ? overflows : errors).add(msg.split('\n').first);
        };
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final router = buildRouter(api);
        await tester.pumpWidget(AppScope(
          api: api,
          auth: FakeAuth(signedIn: true),
          cart: Cart(),
          messages: ServerMessages(),
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQueryData.fromView(View.of(context)).copyWith(textScaler: TextScaler.linear(scale)),
              child: MaterialApp.router(
                locale: const Locale('fr'),
                supportedLocales: const [Locale('fr'), Locale('en')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                routerConfig: router,
              ),
            ),
          ),
        ));
        router.go(route);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        final rawKeys = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where((s) => RegExp(r'^[a-z][a-z0-9]{1,6}_[a-zA-Z0-9_]{2,}$').hasMatch(s))
            .toSet()
            .toList();
        FlutterError.onError = previous;
        final ex = tester.takeException();
        if (ex != null) errors.add(ex.toString().split('\n').first);
        results.add({
          'route': route,
          'taille': name,
          'debordements': overflows.toSet().toList(),
          'erreurs': errors.toSet().take(3).toList(),
          'cles_brutes': rawKeys,
        });
        await tester.pumpWidget(const SizedBox.shrink());
      }
      tester.view.reset();
    });
  }
}
