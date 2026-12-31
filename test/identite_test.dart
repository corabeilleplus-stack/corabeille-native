// Vérification d'identité par API (Didit, 0239), comme le site : état lisible, lancement du module natif
// avec le jeton du serveur puis relecture par le serveur ; administration : règles et examen.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/identity_check.dart';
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
  Widget home,
  Map<String, Object? Function(Map<String, dynamic>)> answers,
) async {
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('état lisible d\'une vérification', () {
    expect(identityState(null), 'none');
    expect(identityState({'status': 'Approved'}), 'approved');
    expect(identityState({'status': 'Approved', 'review_status': 'pending'}), 'review');
    expect(identityState({'status': 'Approved', 'valid_until': '2020-01-01T00:00:00Z'}), 'expired');
    expect(identityState({'status': 'In Progress'}), 'open');
    expect(identityState({'status': 'Declined'}), 'failed');
  });

  testWidgets('lance le module natif avec le jeton du serveur, puis fait relire le résultat', (tester) async {
    final launched = <String>[];
    identityLauncher = (token, lang) async {
      launched.add('$token/$lang');
      return 'completed';
    };
    addTearDown(() => identityLauncher = (t, l) async => 'cancelled');
    var started = false;
    final calls = await _show(tester, const IdentityScreen(), {
      'identityMyStatus': (_) => {
            'open': true,
            'required': ['courier'],
            'checks': started
                ? [
                    {'id': 'c1', 'purpose': 'courier', 'status': 'In Progress'},
                  ]
                : [],
          },
      'identityStart': (b) {
        started = true;
        return {'session_token': 'tok123456789', 'status': 'Not Started'};
      },
      'identityRefresh': (_) => {'id': 'c1', 'status': 'Approved'},
    });
    expect(find.text('Livreur'), findsOneWidget);
    await tester.tap(find.byKey(const Key('idc-start-courier')));
    await tester.pumpAndSettle();
    expect(launched, ['tok123456789/fr']);
    final start = calls.firstWhere((c) => c.$1 == 'identityStart').$2;
    expect(start, {'purpose': 'courier', 'language': 'fr', 'platform': 'native'});
    expect(calls.where((c) => c.$1 == 'identityRefresh').single.$2, {'check_id': 'c1'});
  });

  testWidgets('vérification fermée : pas de bouton', (tester) async {
    await _show(tester, const IdentityScreen(), {
      'identityMyStatus': (_) => {'open': false, 'required': ['producer'], 'checks': []},
    });
    expect(find.byKey(const Key('idc-closed')), findsOneWidget);
    expect(find.byKey(const Key('idc-start-producer')), findsNothing);
  });

  testWidgets('administration : règle exigée avec qui valide, examen d\'un cas', (tester) async {
    final calls = await _show(tester, const IdentityAdminScreen(), {
      'identityAdminBoard': (_) => {
            'settings': {'didit_enabled': false, 'didit_workflow_id': null, 'validity_days': null},
            'rules': [
              {'purpose': 'producer', 'required': false, 'mode': null},
            ],
            'keys': {'api': false, 'webhook': true},
            'encryption': true,
            'webhook_url': 'https://corabeille.com/api/didit/webhook',
            'checks': [
              {
                'id': 'c9',
                'purpose': 'producer',
                'status': 'Approved',
                'review_status': 'pending',
                'review_reason': 'name_mismatch',
                'name_match': false,
                'full_name': 'Awa K.',
              },
            ],
          },
    });
    expect(find.text('Clé DIDIT_API_KEY manquante'), findsOneWidget);
    expect(find.text('Nom différent du compte'), findsOneWidget);
    await tester.tap(find.byKey(const Key('idc-rule-producer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('idc-mode-producer-didit_then_human')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('idc-save')));
    await tester.tap(find.byKey(const Key('idc-save')));
    await tester.pumpAndSettle();
    final saved = calls.firstWhere((c) => c.$1 == 'identityAdminSave').$2;
    expect(saved['settings'], {
      'didit_enabled': false,
      'didit_workflow_id': null,
      'validity_days': null,
      'kyb_enabled': false,
      'didit_kyb_workflow_id': null,
    });
    expect(saved['business_rules'], []);
    expect(saved['rules'], [
      {'purpose': 'producer', 'required': true, 'mode': 'didit_then_human'},
    ]);
    await tester.ensureVisible(find.byKey(const Key('idc-approve-c9')));
    await tester.tap(find.byKey(const Key('idc-approve-c9')));
    await tester.pumpAndSettle();
    expect(calls.firstWhere((c) => c.$1 == 'identityAdminReview').$2, {'check_id': 'c9', 'decision': 'approved', 'kind': 'person'});
  });

  testWidgets('mes entreprises : contrôle au registre par le module natif, puis relecture', (tester) async {
    final launched = <String>[];
    identityLauncher = (token, lang) async {
      launched.add(token);
      return 'completed';
    };
    addTearDown(() => identityLauncher = (t, l) async => 'cancelled');
    var started = false;
    final calls = await _show(tester, const IdentityScreen(), {
      'identityMyStatus': (_) => {
            'open': false,
            'required': [],
            'checks': [],
            'business_open': true,
            'businesses': [
              {
                'subject_type': 'partner',
                'subject_id': 'org-1',
                'name': 'Miel du Zou',
                'number': 'RB/ABC/24 A 1',
                'purposes': ['partner'],
                'checks': started
                    ? [
                        {'id': 'b1', 'purpose': 'partner', 'status': 'In Progress'},
                      ]
                    : [],
              },
            ],
          },
      'identityBusinessStart': (b) {
        started = true;
        return {'session_token': 'kybtok123456', 'status': 'Not Started'};
      },
    });
    expect(find.text('Miel du Zou · RCCM RB/ABC/24 A 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('idc-biz-partner-org-1-partner')));
    await tester.pumpAndSettle();
    expect(launched, ['kybtok123456']);
    expect(calls.firstWhere((c) => c.$1 == 'identityBusinessStart').$2,
        {'purpose': 'partner', 'language': 'fr', 'platform': 'native', 'subject_type': 'partner', 'subject_id': 'org-1'});
    expect(calls.where((c) => c.$1 == 'identityBusinessRefresh').single.$2, {'check_id': 'b1'});
  });
}
