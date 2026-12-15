// Rémunération (0183/0184) dans l'application : Mon travail (membre, responsable), Personnel
// (administrateur, comptable), temps actif seulement pendant le pointage, signatures du PDF.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/contract_pdf.dart';
import 'package:corabeille/core/hr_ping.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/my_work.dart';
import 'package:corabeille/screens/staff_personnel.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FilledButton, GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
http.Response _ko(String error) =>
    http.Response(jsonEncode({'ok': false, 'status': 403, 'error': error}), 403, headers: _json);

const u = '00000000-0000-0000-0000-0000000000e2';

Map<String, dynamic> _me() => {
  'me': u,
  'profile': {'user_id': u, 'kind': 'salaried', 'pay_period': 'month', 'receiver': null, 'active': true},
  'session': null,
  'mood': null,
  'file': null,
  'certs': [],
  'leaves': [],
  'contracts': [
    {'id': 'c1', 'title': 'Contrat exemple', 'status': 'issued', 'start_on': '2026-12-01'},
  ],
  'timesheets': [
    {
      'id': 's1',
      'period_start': '2026-12-01',
      'period_end': '2026-12-30',
      'status': 'draft',
      'gross_xof': 0,
      'deductions_xof': 0,
      'net_xof': 0,
      'employer_charges_xof': 0,
      'measures': {},
      'components': {'contributions': []},
      'flags': ['contract_missing'],
    },
  ],
  'inactivity_minutes': 10,
  'consent': {'version': 'sante-2026-12-v1', 'text': "J'accepte (texte d'exemple)."},
};

Map<String, dynamic> _board(String role) => {
  'me': 'a1',
  'is_admin': role == 'admin',
  'is_accountant': role == 'accountant',
  'names': {u: 'Membre Exemple'},
  'profiles': [
    {'user_id': u, 'kind': 'salaried', 'pay_period': 'month', 'base_monthly_xof': 1000, 'active': true},
  ],
  'timesheets': [],
  'task_types': [],
  'activities': [],
  'settings': {'inactivity_minutes': 10},
  'contributions': [],
  'statements': [],
  'pending_tasks': [],
  if (role == 'admin') ...{
    'staff': [
      {
        'user_id': u,
        'roles': ['shop_manager'],
      },
    ],
    'files': [
      {'user_id': u, 'status': 'submitted'},
    ],
    'certs': [],
    'leaves': [],
    'templates': [
      {
        'id': 't1',
        'kind': 'salaried',
        'version': 1,
        'title': 'Modèle salarié',
        'body': 'Texte',
        'source': 'proposal',
        'status': 'draft',
      },
    ],
    'contracts': [],
  },
};

Future<List<(String, Map<String, dynamic>)>> _pump(
  WidgetTester tester,
  Widget home,
  Map<String, Object? Function(Map<String, dynamic>)> answers,
) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      final a = answers[name];
      if (a == null) return _ok({'ok': true});
      final r = a(body);
      return r is http.Response ? r : _ok(r);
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
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Coffre de l'appareil simulé (pointage posé sur l'appareil).
  final vault = <String, String>{};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async {
      final args = (call.arguments as Map?)?.cast<String, Object?>() ?? {};
      switch (call.method) {
        case 'write':
          vault['${args['key']}'] = '${args['value']}';
          return null;
        case 'read':
          return vault['${args['key']}'];
        case 'delete':
          vault.remove('${args['key']}');
          return null;
      }
      return null;
    },
  );

  test('rubrique et temps actif : seulement pendant le pointage et après un geste récent', () async {
    expect(hrAreaOf('/equipe/Mon Travail'), 'equipe/mon-travail');
    expect(hrAreaOf('/'), 'accueil');
    final p = HrPing.instance;
    await p.setClockedIn(false);
    p.touch();
    expect(p.tick(), isFalse); // pas pointé
    await p.setClockedIn(true);
    expect(vault['cb-hr-clock'], 'in');
    expect(p.tick(DateTime.now().add(const Duration(minutes: 5))), isFalse); // pas de geste récent
    await p.setClockedIn(false);
    expect(vault.containsKey('cb-hr-clock'), isFalse);
  });

  test('bloc de signatures du PDF', () {
    final lines = contractSignatureLines(S('fr'), {
      'body_sha256': 'a' * 64,
      'employee_signed_at': '2026-12-15T09:00:00Z',
      'employee_name': 'Membre Exemple',
      'admin_signed_at': null,
    });
    expect(lines[0], contains('a' * 64));
    expect(lines[1], startsWith('Accepté par Membre Exemple le 15/12/2026'));
    expect(lines[2], "Pas encore contre-signé par l'administration.");
  });

  testWidgets('Mon travail : pointage, contrat, signal, fiche avec accord avant le code', (tester) async {
    var open = false;
    final calls = await _pump(tester, const MyWorkScreen(), {
      'hrMe': (_) => {
        ..._me(),
        if (open) 'session': {'id': 'x', 'started_at': '2026-12-15T08:00:00Z'},
      },
      'hrBoard': (_) => _ko('forbidden'),
      'hrClock': (_) {
        open = true;
        return {'id': 'x'};
      },
    });
    expect(find.text("Pointer l'arrivée"), findsOneWidget);
    expect(find.text('Contrat exemple'), findsOneWidget);
    expect(find.textContaining('Pas de contrat signé'), findsOneWidget);
    expect(find.byKey(const Key('hr-team')), findsNothing);

    await tester.tap(find.byKey(const Key('hr-clock-btn')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'hrClock').single.$2, {'action': 'in'});
    expect(vault['cb-hr-clock'], 'in');
    expect(find.text('Pointer le départ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hr-file-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hr-with-health')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('hr-file-save'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('hr-consent')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('hr-file-save'))).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('hr-file-save')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'accountSendCode' && c.$2['purpose'] == 'hr'), isTrue);
    expect(calls.any((c) => c.$1 == 'hrFileSave'), isFalse);
  });

  testWidgets('responsable : son équipe et le contrôle de qualité', (tester) async {
    final calls = await _pump(tester, const MyWorkScreen(), {
      'hrMe': (_) => {'profile': null},
      'hrBoard': (_) => {
        'me': 'm1',
        'is_admin': false,
        'is_accountant': false,
        'names': {u: 'Membre Exemple'},
        'profiles': [
          {'user_id': u, 'kind': 'task'},
        ],
        'timesheets': [],
        'task_types': [
          {'code': 'colis', 'label': 'Colis', 'active': true},
        ],
        'pending_tasks': [
          {'id': 't1', 'user_id': u, 'task_type': 'colis', 'quantity': 2},
        ],
      },
    });
    expect(find.byKey(const Key('hr-team')), findsOneWidget);
    expect(find.text('Membre Exemple · Colis × 2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hr-q-ok-t1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'hrTaskQuality').single.$2, {'task_id': 't1', 'quality': 'validated'});
  });

  testWidgets('Personnel administrateur : onglets, fiche à vérifier, modèle à approuver', (tester) async {
    final calls = await _pump(tester, const PersonnelScreen(), {'hrBoard': (_) => _board('admin')});
    for (final t in ['Équipe', 'Feuilles de temps', 'Cotisations', 'Contrats', 'Santé', 'Réglages']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.textContaining("Fiche d'assurance et d'urgence : À vérifier"), findsOneWidget);
    await tester.tap(find.text('Contrats'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hr-template-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hr-approve-t1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'hrTemplateApprove').single.$2, {'id': 't1'});
  });

  testWidgets('Personnel comptable : ni santé ni contrats, réglages en lecture', (tester) async {
    await _pump(tester, const PersonnelScreen(), {'hrBoard': (_) => _board('accountant')});
    expect(find.text('Santé'), findsNothing);
    expect(find.text('Contrats'), findsNothing);
    expect(find.textContaining("Fiche d'assurance"), findsNothing);
    expect(find.byKey(const Key('hr-profile-add')), findsNothing);
    await tester.tap(find.text('Réglages'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hr-settings-edit')), findsNothing);
    expect(find.text('non réglé'), findsWidgets);
  });

  test('règle de cotisation en clair', () {
    expect(
      contributionRule(S('fr'), {
        'employee_pct': 4,
        'employer_pct': 10,
        'brackets': [
          {'upto': 50000, 'pct': 0},
          {'upto': null, 'pct': 10},
        ],
      }),
      'salarié 4 % · employeur 10 % · barème : ≤ 50000 F CFA : 0 %, au-delà : 10 %',
    );
  });
}
