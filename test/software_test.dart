// Logiciels installés sur place (serveur 0248) : téléchargement vérifié sur ordinateur, fichier différent effacé,
// téléphone sans téléchargement, accès gérés par l'administrateur seulement.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/installed_software.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/software.dart';
import 'package:corabeille/ui/common.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _bytes = 'contenu du logiciel';
final _sum = crypto.sha256.convert(utf8.encode(_bytes)).toString();

http.Response _json(Object? data, [int status = 200]) => http.Response(
      jsonEncode(status == 200 ? {'ok': true, 'status': 200, 'data': data} : {'ok': false, 'status': status, 'error': 'forbidden'}),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _mine({String? sum}) => {
      'ready': true,
      'connected': true,
      'software': [
        {
          'key': 'production',
          'error': false,
          'release': {
            'version': '0.2.0',
            'trial': true,
            'published_at': '2027-01-01T13:30:00Z',
            'files': [
              {'id': 1, 'name': 'p_windows.exe', 'size': 2500000, 'platform': 'windows', 'kind': 'simple', 'sha256': sum ?? _sum},
              {'id': 2, 'name': 'p_windows_portable.zip', 'size': 2500000, 'platform': 'windows', 'kind': 'portable', 'sha256': _sum},
              {'id': 3, 'name': 'p_amd64.deb', 'size': 2500000, 'platform': 'linux', 'kind': 'simple', 'sha256': _sum},
            ],
          },
        },
      ],
    };

const _admin = {
  'ready': true,
  'people': [
    {'id': 'u2', 'name': 'Ada', 'roles': ['field_technician'], 'software': []},
  ],
  'downloads': [],
};

Future<List<(String, Map<String, dynamic>)>> _pump(
  WidgetTester tester,
  String platform, {
  Map<String, dynamic>? mine,
  Map<String, dynamic>? admin,
  Future<String?> Function()? folder,
  Future<bool> Function(String)? open,
  String? installed,
}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.method == 'GET') return http.Response(_bytes, 200);
      calls.add((name, Map<String, dynamic>.from(jsonDecode(req.body) as Map)));
      return switch (name) {
        'softwareMine' => _json(mine ?? _mine()),
        'softwareAdmin' => admin == null ? _json(null, 403) : _json(admin),
        'softwareTicket' => _json({'url': '/api/logiciels/billet', 'name': 'x'}),
        _ => _json({'saved': true}),
      };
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
      home: SoftwareScreen(
        platform: platform,
        pickFolder: folder ?? () async => null,
        openFile: open ?? (_) async => true,
        installed: (_, _) async => installed,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('nom de fichier : jamais de chemin', () {
    expect(safeFileName(r'..\..\a b.exe'), 'a_b.exe');
    expect(safeFileName('/etc/x.deb'), 'x.deb');
  });

  test('empreinte vérifiée ; fichier différent ou sans empreinte effacé', () async {
    final dir = Directory.systemTemp.createTempSync('lgs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final api = Api(base: 'https://exemple.test', client: MockClient((_) async => http.Response(_bytes, 200)));
    final url = Uri.parse('https://exemple.test/f');
    expect(await downloadVerified(api, url, '${dir.path}/a', _sum), '${dir.path}/a');
    expect(await downloadVerified(api, url, '${dir.path}/b', 'b' * 64), isNull);
    expect(File('${dir.path}/b').existsSync(), isFalse);
    expect(await downloadVerified(api, url, '${dir.path}/c', null), isNull);
    expect(File('${dir.path}/c').existsSync(), isFalse);
  });

  testWidgets('Windows : ses fichiers seulement, billet, puis ouverture', (tester) async {
    final dir = Directory.systemTemp.createTempSync('lgs');
    addTearDown(() => dir.deleteSync(recursive: true));
    String? opened;
    final calls = await _pump(tester, 'windows', folder: () async => dir.path, open: (p) async {
      opened = p;
      return true;
    });
    expect(find.byKey(const Key('lgs-get-3')), findsNothing);
    expect(find.textContaining('un assistant vous guide'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('lgs-get-1')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'softwareTicket').single.$2, {'software': 'production', 'fileId': 1});
    await tester.tap(find.byKey(const Key('lgs-open-1')));
    await tester.pumpAndSettle();
    expect(opened, endsWith('p_windows.exe'));
  });

  test('version installée : Windows par le registre, Ubuntu par les paquets, rien ailleurs', () async {
    final seen = <String>[];
    CommandRunner out(String text, [int code = 0]) => (c, a) async {
      seen.add(c);
      return ProcessResult(1, code, text, '');
    };
    expect(await installedSoftware('production', 'windows', run: out('    Version    REG_SZ    0.2.0\r\n')), '0.2.0');
    expect(await installedSoftware('production', 'windows', run: out('', 1)), isNull);
    expect(await installedSoftware('production', 'linux', run: out('install ok installed 0.1.0')), '0.1.0');
    expect(await installedSoftware('production', 'linux', run: out('deinstall ok config-files 0.1.0')), isNull);
    expect(await installedSoftware('production', 'linux', run: (_, _) async => throw const ProcessException('x', [])), isNull);
    expect(await installedSoftware('rh', 'windows', run: out('0.1.0')), isNull);
    expect(await installedSoftware('production', 'android', run: out('0.1.0')), isNull);
    expect(seen.toSet(), {'reg', 'dpkg-query'});
  });

  testWidgets('ancienne version installée : mise à jour proposée', (tester) async {
    await _pump(tester, 'windows', installed: '0.1.0');
    expect(find.textContaining('Mettre à jour vers la version 0.2.0'), findsOneWidget);
    expect(find.textContaining('Version 0.1.0 installée'), findsOneWidget);
  });

  testWidgets('dernière version installée : à jour, pas de bouton principal', (tester) async {
    await _pump(tester, 'windows', installed: '0.2.0');
    expect(find.textContaining('elle est à jour'), findsOneWidget);
    expect(find.byKey(const Key('lgs-get-1')), findsNothing);
  });

  testWidgets('dossier non choisi : aucun billet demandé', (tester) async {
    final calls = await _pump(tester, 'linux');
    await tester.tap(find.byKey(const Key('lgs-get-3')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'softwareTicket'), isFalse);
  });

  testWidgets('téléphone : pas de téléchargement ; membre : pas de gestion des accès', (tester) async {
    await _pump(tester, 'android');
    expect(find.textContaining('Ouvrez cette page sur l\'ordinateur'), findsOneWidget);
    expect(find.byKey(const Key('lgs-get-1')), findsNothing);
    expect(find.text('Personnes autorisées'), findsNothing);
  });

  testWidgets('aucun logiciel ouvert : message clair', (tester) async {
    await _pump(tester, 'windows', mine: {'ready': true, 'connected': true, 'software': []});
    expect(find.textContaining("Demandez l'autorisation"), findsOneWidget);
  });

  testWidgets('administrateur : autoriser une personne', (tester) async {
    final calls = await _pump(tester, 'android', admin: _admin);
    await tester.tap(find.byKey(const Key('lgs-a-u2-production')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'softwareAccessSet').single.$2, {'userId': 'u2', 'software': 'production', 'allowed': true});
    expect(find.text('Accès donné.'), findsOneWidget);
  });
}
