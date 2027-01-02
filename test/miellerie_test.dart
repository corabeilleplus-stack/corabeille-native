// Miellerie : liaison avec le poste et écrans d'atelier, avec un faux poste en mémoire. L'essai
// contre le vrai logiciel du poste est dans test_poste/.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/poste.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/screens/miellerie_label.dart';
import 'package:corabeille/screens/miellerie_photos.dart';
import 'package:corabeille/screens/miellerie_scan.dart';
import 'package:corabeille/screens/miellerie_screen.dart';
import 'package:corabeille/screens/miellerie_vente.dart';
import 'package:corabeille/ui/common.dart';
import 'package:corabeille/ui/qr_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

final _print = 'ab' * 32;
final _qr = 'cbposte:1:192.168.1.10:8443:$_print:ABCD2345';

/// Plus petite image JPEG utile à l'essai (1 point).
const _jpeg = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/ACv/2Q==';

class _FakePoste {
  final calls = <(String, String, Map<String, String>, Object?)>[];
  String role = 'operateur';
  List<Map<String, dynamic>> lots = [];
  (int, Object?) Function(String path, Object? body)? answer;

  /// Réponses perdues à venir (la demande est bien arrivée).
  int lost = 0;

  Future<(int, String)> call(PosteLink link, String method, String path, Map<String, String> headers, String? body) async {
    final b = body == null ? null : jsonDecode(body);
    calls.add((method, path, headers, b));
    final (status, r) = answer?.call(path, b) ?? _default(path);
    if (headers.containsKey('X-CB-Action') && lost > 0) {
      lost--;
      throw const PosteUnreachable(sent: true);
    }
    return (status, jsonEncode(r));
  }

  (int, Object?) _default(String path) => switch (path) {
        '/v1/tablette' => (200, {'jeton': 'jeton-tablette'}),
        '/v1/personnes' => (200, {'personnes': [{'id': 'p1', 'nom': 'Awa'}]}),
        '/v1/connexion' => (200, {'session': 'session-1'}),
        '/v1/moi' => (200, {'id': 'p1', 'nom': 'Awa', 'role': role, 'atelier': 1}),
        '/v1/lots' => (200, {'lots': lots}),
        '/v1/formats' => (200, {'formats': [{'id': 1, 'nom': 'Pot 500 g', 'poids_net_g': 500, 'tolerance_g': 5}]}),
        '/v1/humidites' => (200, {'avis': 'bloque', 'lot': _lot('V-000001', 'vrac', etat: 'bloque')}),
        '/v1/mises-en-pot' => (200, _lot('P-000001', 'fini')),
        '/v1/receptions' => (200, _lot('R-000001', 'reception')),
        '/v1/extractions' => (200, _lot('V-000001', 'vrac')),
        _ when path.startsWith('/v1/lots/') => (200, {
            ..._lot(path.substring(9), 'vrac'),
            'recoltes': [{'lot': 'R-000001', 'origine': 'Rucher nord', 'ruche': 'R4', 'recolte_le': '2026-12-30'}],
            'pots': 0,
          }),
        _ => (200, <String, dynamic>{}),
      };

  List<(String, String, Map<String, String>, Object?)> to(String path) => calls.where((c) => c.$2 == path).toList();
}

Map<String, dynamic> _lot(String code, String stage, {String etat = 'en_controle', int g = 12000}) =>
    {'code': code, 'stade': stage, 'etat': etat, 'poids_g': g, 'reste_g': g};

Future<(_FakePoste, MemoryPosteStore)> _open(
  WidgetTester tester, {
  String? invitation,
  bool registered = true,
  String lang = 'fr',
}) async {
  final fake = _FakePoste();
  final store = MemoryPosteStore();
  if (registered) {
    store.values['cb-poste-lien'] = jsonEncode(PosteLink('192.168.1.10', 8443, _print, 'jeton-tablette').toJson());
  }
  poste = PosteService(store: store, transport: fake.call);
  tester.view.physicalSize = const Size(800, 1900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    api: Api(base: 'https://exemple.test'),
    auth: FakeAuth(),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: MiellerieScreen(invitation: invitation),
    ),
  ));
  await tester.pumpAndSettle();
  return (fake, store);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

Future<void> _signIn(WidgetTester tester) async {
  await _tap(tester, 'mi-person-p1');
  await _type(tester, 'mi-code', '4829');
  await _tap(tester, 'mi-enter');
}

/// Ferme la connexion : plus de minuterie en cours à la fin de l'essai.
Future<void> _end(WidgetTester tester) async {
  await poste.signOut();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('nouvelle version du poste : annoncée seulement quand il y en a une', (tester) async {
    final (fake, _) = await _open(tester);
    await _signIn(tester);
    expect(find.byKey(const Key('mi-update')), findsNothing);
    await _end(tester);
    fake.answer = (path, _) => path == '/v1/moi'
        ? (200, {'id': 'p1', 'nom': 'Awa', 'role': 'operateur', 'atelier': 1, 'mise_a_jour': '0.3.0'})
        : fake._default(path);
    await _signIn(tester);
    expect(find.textContaining('0.3.0'), findsOneWidget);
    await _end(tester);
  });

  test('QR du poste : seule une adresse de réseau local est acceptée', () {
    final i = PosteInvitation.parse(_qr.toUpperCase())!;
    expect((i.host, i.port, i.fingerprint, i.code), ('192.168.1.10', 8443, _print, 'ABCD2345'));
    for (final host in ['10.0.0.4', '172.16.0.1', '172.31.9.9']) {
      expect(PosteInvitation.parse('cbposte:1:$host:8443:$_print:ABCD2345'), isNotNull, reason: host);
    }
    for (final host in ['8.8.8.8', '172.32.0.1', '127.0.0.1', '192.169.1.1', '999.1.1.1', 'exemple.com']) {
      expect(PosteInvitation.parse('cbposte:1:$host:8443:$_print:ABCD2345'), isNull, reason: host);
    }
    expect(PosteInvitation.parse('cbposte:1:10.0.0.4:70000:$_print:ABCD2345'), isNull);
    expect(understandScan(_qr).value, startsWith('/miellerie?poste='));
    expect(Uri.parse(understandScan(_qr).value).queryParameters['poste'], _qr);
  });

  test('poids et mesures : virgule ou point, sans arrondi', () {
    expect(parseFixed('12,5', 3), 12500);
    expect(parseFixed('0.005', 3), 5);
    expect(parseFixed('18,5', 1), 185);
    for (final bad in ['', '-1', '12,5555', '1 2', 'abc', '12,', '18,55x']) {
      expect(parseFixed(bad, 3), isNull, reason: bad);
    }
    expect(parseFixed('500,5', 0), isNull);
    expect(formatFixed(12500, 3, 'fr'), '12,5');
    expect(formatFixed(5, 3, 'en'), '0.005');
    expect(formatFixed(12000, 3, 'fr'), '12');
  });

  test('sans poste joignable : rien n’est envoyé, rien ne reste en attente', () async {
    final store = MemoryPosteStore();
    final fake = _FakePoste();
    var off = false;
    poste = PosteService(
      store: store,
      transport: (l, m, p, h, b) => off ? throw const PosteUnreachable(sent: false) : fake.call(l, m, p, h, b),
    );
    await poste.register(PosteInvitation.parse(_qr)!);
    await poste.signIn('p1', '4829');
    off = true;
    await expectLater(poste.act('/v1/blocages', {'lot': 'V-000001', 'motif': 'essai'}), throwsA(isA<PosteUnreachable>()));
    expect(poste.pending, isNull);
    expect(store.values.containsKey('cb-poste-attente'), isFalse);
    poste.dispose();
  });

  test('certificat : seule l’empreinte enregistrée est acceptée', () async {
    final dir = await Directory.systemTemp.createTemp('cb-poste');
    final made = await Process.run('openssl', [
      'req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-days', '2', //
      '-subj', '/CN=poste.corabeille.internal', '-keyout', '${dir.path}/k.pem', '-out', '${dir.path}/c.pem',
    ]);
    expect(made.exitCode, 0, reason: '${made.stderr}');
    final print = '${(await Process.run('openssl', ['x509', '-in', '${dir.path}/c.pem', '-noout', '-fingerprint', '-sha256'])).stdout}'
        .split('=')
        .last
        .trim()
        .replaceAll(':', '')
        .toLowerCase();
    final server = await HttpServer.bindSecure(
      '127.0.0.1',
      0,
      SecurityContext()
        ..useCertificateChain('${dir.path}/c.pem')
        ..usePrivateKey('${dir.path}/k.pem'),
    );
    var seen = 0;
    server.listen((r) async {
      seen++;
      r.response.write('{"ok":true}');
      await r.response.close();
    });
    final good = await HttpOverrides.runWithHttpOverrides(
      () => posteHttps(PosteLink('127.0.0.1', server.port, print, 't'), 'GET', '/v1/personnes', {}, null),
      _RealHttp(),
    );
    expect(good, (200, '{"ok":true}'));
    await expectLater(
      HttpOverrides.runWithHttpOverrides(
        () => posteHttps(PosteLink('127.0.0.1', server.port, _print, 't'), 'GET', '/v1/personnes', {}, null),
        _RealHttp(),
      ),
      throwsA(isA<PosteUnreachable>().having((e) => e.sent, 'sent', isFalse)),
    );
    expect(seen, 1, reason: 'aucune demande ne part vers un autre certificat');
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  testWidgets('relier l’appareil : accord demandé, puis liste des personnes', (tester) async {
    final (fake, store) = await _open(tester, registered: false, invitation: _qr);
    expect(find.textContaining('192.168.1.10'), findsOneWidget);
    expect(fake.calls, isEmpty, reason: 'rien avant l’accord');
    await _tap(tester, 'mi-reg-ok');
    expect(fake.to('/v1/tablette').single.$4, {'code': 'ABCD2345'});
    expect(store.values['cb-poste-lien'], contains('jeton-tablette'));
    expect(find.byKey(const Key('mi-person-p1')), findsOneWidget);
  });

  testWidgets('un autre QR est refusé', (tester) async {
    final (fake, _) = await _open(tester, registered: false);
    await _type(tester, 'mi-reg-text', 'https://exemple.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('pas celui d’un poste'.replaceAll('’', "'")), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('code faux : message du poste ; première fois : code choisi', (tester) async {
    final (fake, _) = await _open(tester);
    fake.answer = (path, _) => path == '/v1/connexion' ? (401, {'erreur': 'Nom ou code refusé.'}) : fake._default(path);
    await _signIn(tester);
    expect(find.text('Nom ou code refusé.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-first');
    await _type(tester, 'mi-once', 'abcd2345');
    await _type(tester, 'mi-new-code', '4829');
    await _type(tester, 'mi-new-code2', '4820');
    await _tap(tester, 'mi-first-ok');
    expect(fake.to('/v1/code'), isEmpty);
    await _type(tester, 'mi-new-code2', '4829');
    await _tap(tester, 'mi-first-ok');
    expect(fake.to('/v1/code').single.$4, {'code_unique': 'ABCD2345', 'code': '4829'});
  });

  testWidgets('réception : résumé, envoi unique, code du lot', (tester) async {
    final (fake, _) = await _open(tester);
    await _signIn(tester);
    await _tap(tester, 'mi-do-receive');
    await _tap(tester, 'mi-save');
    expect(find.byKey(const Key('mi-error')), findsOneWidget, reason: 'champs vides');
    await _type(tester, 'mi-name', 'Rucher nord');
    await _type(tester, 'mi-hive', 'R4');
    await _tap(tester, 'mi-date');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _type(tester, 'mi-container', 'SEAU-12');
    await _type(tester, 'mi-weight', '18,35');
    await _tap(tester, 'mi-save');
    expect(find.text('18,35 kg'), findsOneWidget);
    expect(fake.to('/v1/receptions'), isEmpty, reason: 'rien avant la vérification');
    await _tap(tester, 'mi-confirm');
    final (_, _, headers, body) = fake.to('/v1/receptions').single;
    expect(headers['X-CB-Tablette'], 'jeton-tablette');
    expect(headers['X-CB-Session'], 'session-1');
    expect(headers['X-CB-Action'], hasLength(36));
    expect(body, {
      'origine_type': 'rucher',
      'origine': 'Rucher nord',
      'ruche': 'R4',
      'recolte_le': DateTime.now().toIso8601String().substring(0, 10),
      'contenant': 'SEAU-12',
      'poids': {'valeur': 18350, 'motif': 'Balance non reliée au logiciel'},
    });
    expect(find.text('R-000001'), findsOneWidget);
    await _tap(tester, 'mi-ok');
    expect(find.byKey(const Key('mi-do-receive')), findsOneWidget);
    await _end(tester);
  });

  testWidgets('réponse perdue : la même action est renvoyée avec le même identifiant', (tester) async {
    final (fake, store) = await _open(tester);
    fake.lots = [_lot('R-000001', 'reception')];
    await _signIn(tester);
    await _tap(tester, 'mi-do-extract');
    await _tap(tester, 'mi-pick-R-000001');
    await _type(tester, 'mi-container', 'MAT-1');
    await _type(tester, 'mi-weight', '9');
    await _tap(tester, 'mi-save');
    fake.lost = 1;
    await _tap(tester, 'mi-confirm');
    expect(find.byKey(const Key('mi-pending')), findsOneWidget);
    expect(store.values['cb-poste-attente'], contains('/v1/extractions'));
    expect(tester.widget<ListTile>(find.byKey(const Key('mi-do-receive'))).enabled, isFalse);
    await _tap(tester, 'mi-resend');
    final sent = fake.to('/v1/extractions');
    expect(sent, hasLength(2));
    expect(sent[0].$3['X-CB-Action'], sent[1].$3['X-CB-Action']);
    expect(sent[0].$4, sent[1].$4);
    await _tap(tester, 'mi-ok');
    expect(find.byKey(const Key('mi-pending')), findsNothing);
    expect(store.values.containsKey('cb-poste-attente'), isFalse);
    await _end(tester);
  });

  testWidgets('humidité trop forte : le blocage est montré', (tester) async {
    final (fake, _) = await _open(tester);
    fake
      ..role = 'qualite'
      ..lots = [_lot('R-000001', 'reception'), _lot('V-000001', 'vrac')];
    await _signIn(tester);
    expect(find.byKey(const Key('mi-do-receive')), findsNothing, reason: 'réservé à l’atelier');
    await _tap(tester, 'mi-do-humidity');
    expect(find.byKey(const Key('mi-pick-R-000001')), findsNothing);
    await _tap(tester, 'mi-pick-V-000001');
    await _type(tester, 'mi-value', '21,4');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect((fake.to('/v1/humidites').single.$4! as Map)['mesure'], {'valeur': 214, 'motif': "Lecture à la main de l'appareil"});
    expect(find.textContaining('le lot est bloqué'), findsOneWidget);
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('mise en pot : lot libéré seulement, pot hors tolérance écarté', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('V-000001', 'vrac'), _lot('V-000002', 'vrac', etat: 'libre')];
    await _signIn(tester);
    await _tap(tester, 'mi-do-jar');
    expect(find.byKey(const Key('mi-pick-V-000001')), findsNothing);
    await _tap(tester, 'mi-pick-V-000002');
    await _tap(tester, 'mi-format-1');
    for (final g in ['501', '480', '499']) {
      await _type(tester, 'mi-jar', g);
      await _tap(tester, 'mi-jar-add');
      if (g == '480') expect(find.textContaining('hors tolérance : 480 g'), findsOneWidget);
    }
    await _type(tester, 'mi-loss', '20');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    final why = {'motif': 'Balance non reliée au logiciel'};
    expect(fake.to('/v1/mises-en-pot').single.$4, {
      'lot': 'V-000002',
      'format': 1,
      'pots': [{'valeur': 501, ...why}, {'valeur': 499, ...why}],
      'perte_g': 20,
    });
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('balance reliée : poids lu, corrigé à la main, puis pots pesés', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('R-000001', 'reception'), _lot('V-000002', 'vrac', etat: 'libre')];
    int? grams;
    Map<String, dynamic> machine(int id, String name, String language) =>
        {'id': id, 'nom': name, 'langue': language, 'poids_g': language == 'ohaus' ? grams : null};
    var machines = [machine(1, 'Imprimante', 'zpl_noir')];
    fake.answer = (path, _) => path == '/v1/machines' ? (200, {'machines': machines}) : fake._default(path);
    await _signIn(tester);

    Future<Object?> extract({String? typed}) async {
      await _tap(tester, 'mi-do-extract');
      await _tap(tester, 'mi-pick-R-000001');
      await _type(tester, 'mi-container', 'FUT-1');
      if (find.byKey(const Key('mi-scale')).evaluate().isNotEmpty) await _tap(tester, 'mi-scale');
      if (typed != null) await _type(tester, 'mi-weight', typed);
      await _tap(tester, 'mi-save');
      await _tap(tester, 'mi-confirm');
      await _tap(tester, 'mi-ok');
      return (fake.to('/v1/extractions').last.$4! as Map)['miel'];
    }

    const byHand = {'valeur': 9000, 'motif': 'Balance non reliée au logiciel'};
    expect(await extract(typed: '9'), byHand, reason: 'une imprimante ne pèse pas');
    grams = 11250;
    machines = [machine(2, 'Balance des fûts', 'ohaus')];
    expect(await extract(), {'valeur': 11250, 'appareil': 'Balance des fûts'});
    expect(await extract(typed: '9'), byHand, reason: 'corrigé à la main');

    await _tap(tester, 'mi-do-jar');
    await _tap(tester, 'mi-pick-V-000002');
    await _tap(tester, 'mi-format-1');
    for (final g in [null, 480, 501]) {
      grams = g;
      machines = [machine(2, 'Balance des fûts', 'ohaus'), machine(3, 'Balance des pots', 'ohaus')];
      await _tap(tester, 'mi-scale');
      await _tap(tester, 'mi-scale-3');
      expect(find.text('1 : 501 g'), g == 501 ? findsOneWidget : findsNothing);
    }
    await _type(tester, 'mi-loss', '0');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect((fake.to('/v1/mises-en-pot').single.$4! as Map)['pots'], [
      {'valeur': 501, 'appareil': 'Balance des pots'}
    ]);
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('transvasement : poids proposé, deux lots versés, résumé', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('V-000001', 'vrac'), _lot('V-000002', 'vrac', etat: 'libre', g: 5500), _lot('R-000001', 'reception')];
    await _signIn(tester);
    await _tap(tester, 'mi-do-transfer');
    expect(find.byKey(const Key('mi-pick-R-000001')), findsNothing);
    await _tap(tester, 'mi-pick-V-000002');
    await _tap(tester, 'mi-pick-V-000001');
    await _type(tester, 'mi-pour-V-000001', '2,5');
    await _type(tester, 'mi-container', 'MAT-3');
    await _type(tester, 'mi-weight', '7,9');
    await _tap(tester, 'mi-save');
    expect(find.textContaining('V-000002 : 5,5 kg'), findsOneWidget);
    await _tap(tester, 'mi-confirm');
    expect(fake.to('/v1/transvasements').single.$4, {
      'sources': [{'lot': 'V-000001', 'poids_g': 2500}, {'lot': 'V-000002', 'poids_g': 5500}],
      'contenant': 'MAT-3',
      'obtenu': {'valeur': 7900, 'motif': 'Balance non reliée au logiciel'},
    });
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('cire : réception, fonte, moulage, sans mélange avec le miel', (tester) async {
    final (fake, _) = await _open(tester);
    Map<String, dynamic> wax(String code, String stage, {String etat = 'libre'}) =>
        {..._lot(code, stage, etat: etat), 'filiere': 'cire', 'matiere': stage == 'reception' ? 'cadres' : null};
    fake
      ..lots = [_lot('R-000001', 'reception'), wax('R-000002', 'reception'), _lot('V-000001', 'vrac', etat: 'libre'), wax('V-000002', 'vrac')]
      ..answer = (path, _) => switch (path) {
            '/v1/cire' => (200, {'temperature_max': 850}),
            '/v1/formats' => (200, {
                'formats': [
                  {'id': 1, 'nom': 'Pot 500 g', 'poids_net_g': 500, 'tolerance_g': 5, 'filiere': 'miel'},
                  {'id': 2, 'nom': 'Pain 1 kg', 'poids_net_g': 1000, 'tolerance_g': 20, 'filiere': 'cire'},
                ],
              }),
            '/v1/machines' => (200, {
                'machines': [
                  {'id': 4, 'nom': 'Balance des pains', 'langue': 'sics', 'genre': 'balance', 'poids_g': 1012},
                  {'id': 5, 'nom': 'Sonde du bac', 'langue': 'modbus', 'genre': 'sonde', 'mesure': 'temperature', 'dixiemes': 655},
                ],
              }),
            '/v1/temperatures' => (200, {'avis': 'conforme', 'lot': wax('V-000002', 'vrac')}),
            _ => fake._default(path),
          };
    await _signIn(tester);
    expect(find.textContaining('Vieux cadres reçus'), findsOneWidget);
    expect(find.textContaining('mi_'), findsNothing);
    final cire = find.descendant(of: find.byKey(const Key('mi-kind')), matching: find.text('Cire'));

    await _tap(tester, 'mi-do-receive');
    await tester.tap(cire);
    await tester.pumpAndSettle();
    await _type(tester, 'mi-name', 'Rucher nord');
    await _tap(tester, 'mi-date');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _type(tester, 'mi-container', 'BAC-1');
    await _type(tester, 'mi-weight', '4');
    await _tap(tester, 'mi-save');
    expect(find.byKey(const Key('mi-error')), findsOneWidget, reason: 'matière à choisir');
    await _tap(tester, 'mi-matter-opercules');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect((fake.to('/v1/receptions').single.$4! as Map)['matiere'], 'opercules');
    await _tap(tester, 'mi-ok');

    await _tap(tester, 'mi-do-extract');
    await _tap(tester, 'mi-pick-R-000001');
    expect(find.byKey(const Key('mi-pick-R-000002')), findsNothing);
    await tester.tap(cire);
    await tester.pumpAndSettle();
    expect(find.text('Fonte de la cire'), findsOneWidget);
    await _tap(tester, 'mi-pick-R-000002');
    await _type(tester, 'mi-container', 'BAC-2');
    await _type(tester, 'mi-weight', '3');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect((fake.to('/v1/extractions').single.$4! as Map)['receptions'], ['R-000002'], reason: 'le miel choisi avant est oublié');
    await _tap(tester, 'mi-ok');

    await _tap(tester, 'mi-do-jar');
    await tester.tap(cire);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mi-format-1')), findsNothing);
    expect(find.byKey(const Key('mi-pick-V-000001')), findsNothing);
    await _tap(tester, 'mi-pick-V-000002');
    await _tap(tester, 'mi-format-2');
    await _tap(tester, 'mi-scale');
    expect(find.text('1 pains, 1,012 kg'), findsOneWidget);
    await _type(tester, 'mi-loss', '0');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect((fake.to('/v1/mises-en-pot').single.$4! as Map)['pots'], [{'valeur': 1012, 'appareil': 'Balance des pains'}]);
    await _tap(tester, 'mi-ok');

    await _tap(tester, 'mi-do-humidity');
    expect(find.byKey(const Key('mi-pick-V-000002')), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-do-temperature');
    await _tap(tester, 'mi-pick-V-000002');
    await _tap(tester, 'mi-scale');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect(fake.to('/v1/temperatures').single.$4, {'lot': 'V-000002', 'mesure': {'valeur': 655, 'appareil': 'Sonde du bac'}});
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('cire : la qualité écrit son contrôle avant de libérer', (tester) async {
    final (fake, _) = await _open(tester);
    final lot = {..._lot('V-000002', 'vrac'), 'filiere': 'cire', 'recoltes': <Object>[], 'pots': 0};
    fake
      ..role = 'qualite'
      ..lots = [lot]
      ..answer = (path, _) => path == '/v1/lots/V-000002' ? (200, lot) : fake._default(path);
    await _signIn(tester);
    await _tap(tester, 'mi-lot-V-000002');
    expect(find.text('Cire en vrac'), findsOneWidget);
    await _tap(tester, 'mi-release');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.to('/v1/liberations'), isEmpty);
    await _type(tester, 'mi-reason', 'Couleur et odeur normales');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.to('/v1/liberations').single.$4, {'lot': 'V-000002', 'motif': 'Couleur et odeur normales'});
    await _end(tester);
  });

  testWidgets('sortie : échantillon, perte expliquée, don réservé au responsable', (tester) async {
    final (fake, _) = await _open(tester);
    final lot = {..._lot('V-000001', 'vrac', etat: 'libre'), 'recoltes': <Object>[], 'pots': 0};
    fake
      ..role = 'qualite'
      ..lots = [lot]
      ..answer = (path, _) => switch (path) {
            '/v1/lots/V-000001' => (200, lot),
            '/v1/sorties' => (200, _lot('V-000001', 'vrac', etat: 'libre', g: 11750)),
            _ => fake._default(path),
          };
    await _signIn(tester);
    await _tap(tester, 'mi-lot-V-000001');
    expect(find.byKey(const Key('mi-out')), findsNothing, reason: 'poste plus ancien');
    expect(find.byKey(const Key('mi-recall')), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    lot['sorties'] = [{'raison': 'don', 'poids_g': 500, 'beneficiaire': 'École', 'note': null, 'au': 1, 'par': 'Awa'}];
    await _tap(tester, 'mi-lot-V-000001');
    expect(find.text('Don : 0,5 kg'), findsOneWidget);
    await _tap(tester, 'mi-out');
    expect(find.byKey(const Key('mi-out-don')), findsNothing);
    await _type(tester, 'mi-weight', '0,25');
    await _tap(tester, 'mi-save');
    expect(find.byKey(const Key('mi-error')), findsOneWidget, reason: 'à qui ?');
    await _type(tester, 'mi-who', 'Laboratoire');
    await _tap(tester, 'mi-save');
    await _tap(tester, 'mi-confirm');
    expect(fake.to('/v1/sorties').single.$4, {
      'lot': 'V-000001',
      'raison': 'echantillon',
      'poids': {'valeur': 250, 'motif': 'Balance non reliée au logiciel'},
      'beneficiaire': 'Laboratoire',
    });
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('rappel : ouvert par la qualité, vu de tous, terminé avec son bilan', (tester) async {
    final (fake, _) = await _open(tester);
    final lot = {..._lot('V-000001', 'vrac'), 'recoltes': <Object>[], 'pots': 0, 'sorties': <Object>[]};
    final recall = <String, dynamic>{
      'id': 1, 'lot': 'V-000001', 'motif': 'Odeur anormale', 'au': 1, 'par': 'Awa', 'clos_au': null, 'pots': 12, 'en_stock': 8,
      'lots': [
        {'code': 'V-000001', 'stade': 'vrac', 'filiere': 'miel', 'contenant': 'FUT-1', 'reste_g': 3000, 'pots': 0, 'en_stock': 0, 'plateforme': null},
        {'code': 'P-000001', 'stade': 'fini', 'filiere': 'miel', 'contenant': null, 'reste_g': 6000, 'pots': 12, 'en_stock': 8, 'plateforme': 'L27-001'},
      ],
    };
    var recalls = <Object>[];
    fake
      ..role = 'qualite'
      ..lots = [lot]
      ..answer = (path, body) {
        if (path == '/v1/lots/V-000001') return (200, lot);
        if (path != '/v1/rappels') return fake._default(path);
        if (body != null) recalls = [recall];
        return body == null ? (200, {'rappels': recalls}) : (200, recall);
      };
    await _signIn(tester);
    expect(find.byKey(const Key('mi-do-recall')), findsOneWidget);
    expect(find.byKey(const Key('mi-recall-1')), findsNothing);
    await _tap(tester, 'mi-lot-V-000001');
    await _tap(tester, 'mi-recall');
    await _type(tester, 'mi-reason', 'Odeur anormale');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.calls.lastWhere((c) => c.$1 == 'POST').$4, {'lot': 'V-000001', 'motif': 'Odeur anormale'});
    expect(find.textContaining('12 pots concernés, dont 8'), findsOneWidget);
    expect(find.textContaining('Arrêtez aussi la vente'), findsOneWidget, reason: 'poste 0.12.0');
    for (final (sale, text) in [
      ('en_attente', 'pas encore arrêtée sur le site : L27-001'),
      ('refusee', 'Arrêtez aussi la vente'),
      ('faite', 'Vente arrêtée sur le site : L27-001'),
    ]) {
      (recall['lots'] as List)[1]['vente'] = sale;
      tester.state<NavigatorState>(find.byType(Navigator).last).popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
      await _tap(tester, 'mi-recall-1');
      expect(find.textContaining(text), findsOneWidget);
      expect(find.textContaining('L27-001'), findsOneWidget);
    }
    expect(find.textContaining('mi_'), findsNothing);
    await _tap(tester, 'mi-recall-end-1');
    await _tap(tester, 'mi-end-ok');
    expect(fake.to('/v1/rappels/fin'), isEmpty);
    for (final (k, v) in [('found', '9'), ('replaced', '2'), ('destroyed', '9'), ('note', 'Lot détruit')]) {
      await _type(tester, 'mi-end-$k', v);
    }
    await _tap(tester, 'mi-end-ok');
    expect(fake.to('/v1/rappels/fin').single.$4,
        {'rappel': 1, 'retrouves': 9, 'remplaces': 2, 'detruits': 9, 'conclusion': 'Lot détruit'});
    await _end(tester);

    fake.role = 'operateur';
    await _signIn(tester);
    expect(find.textContaining('Rappel en cours'), findsOneWidget);
    await _tap(tester, 'mi-recall-1');
    expect(find.byKey(const Key('mi-recall-end-1')), findsNothing);
    await _end(tester);
  });

  testWidgets('administrateur : code donné, appareil relié par QR, appareil retiré', (tester) async {
    final (fake, _) = await _open(tester);
    fake.role = 'administrateur';
    fake.answer = (path, _) => switch (path) {
          '/v1/equipe' => (200, {'equipe': [{'id': 'p2', 'nom': 'Bio', 'role': 'qualite', 'code_choisi': false}]}),
          '/v1/tablettes' => (200, {'tablettes': [{'id': 7, 'nom': 'Tablette 1'}]}),
          '/v1/invitations/personne' || '/v1/invitations/tablette' => (200, {'code': 'ABCD2345'}),
          _ => fake._default(path),
        };
    await _signIn(tester);
    expect(find.byKey(const Key('mi-do-receive')), findsNothing);
    await _tap(tester, 'mi-do-team');
    expect(find.text('Qualité · pas encore de code'), findsOneWidget);
    await _tap(tester, 'mi-give-p2');
    expect(find.text('ABCD2345'), findsOneWidget);
    await _tap(tester, 'mi-ok');
    await _tap(tester, 'mi-add-device');
    await _type(tester, 'mi-reason', 'Tablette 2');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.to('/v1/invitations/tablette').single.$4, {'nom': 'Tablette 2', 'atelier': 1});
    final qr = tester.widget<QrView>(find.byType(QrView)).data;
    final i = PosteInvitation.parse(qr)!;
    expect((i.host, i.port, i.fingerprint, i.code), ('192.168.1.10', 8443, _print, 'ABCD2345'));
    await _tap(tester, 'mi-ok');
    await _tap(tester, 'mi-remove-7');
    await _tap(tester, 'mi-confirm');
    expect(fake.to('/v1/tablettes/retrait').single.$4, {'tablette': 7});
    await _end(tester);
  });

  testWidgets('administrateur : accès coupé puis rendu, absent avec un poste plus ancien', (tester) async {
    final (fake, _) = await _open(tester);
    fake.role = 'administrateur';
    var cut = false;
    fake.answer = (path, _) {
      if (path == '/v1/equipe/coupure') cut = true;
      if (path == '/v1/equipe/retour') cut = false;
      return switch (path) {
        '/v1/equipe' => (200, {
            'equipe': [
              {'id': 'p2', 'nom': 'Bio', 'role': 'qualite', 'code_choisi': true, 'coupe': cut},
              {'id': 'p3', 'nom': 'Cossi', 'role': 'operateur', 'code_choisi': true},
            ]
          }),
        '/v1/tablettes' => (200, {'tablettes': <Object>[]}),
        '/v1/equipe/coupure' || '/v1/equipe/retour' => (200, <String, Object>{}),
        _ => fake._default(path),
      };
    };
    await _signIn(tester);
    await _tap(tester, 'mi-do-team');
    expect(find.byKey(const Key('mi-cut-p3')), findsNothing);
    await _tap(tester, 'mi-cut-p2');
    await _tap(tester, 'mi-confirm');
    expect(fake.to('/v1/equipe/coupure').single.$4, {'personne': 'p2'});
    expect(find.text('Qualité · accès coupé'), findsOneWidget);
    expect(find.byKey(const Key('mi-give-p2')), findsNothing);
    await _tap(tester, 'mi-restore-p2');
    expect(find.text('Qualité · code choisi'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('photos d’un lot : prise, légende, envoi, agrandissement ; image trop lourde refusée', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('R-000001', 'reception')];
    final jpeg = base64Decode(_jpeg);
    final photos = <Map<String, dynamic>>[];
    fake.answer = (path, body) {
      if (path == '/v1/lots/R-000001') return (200, {..._lot('R-000001', 'reception'), 'recoltes': <Object>[], 'pots': 0, 'photos': photos});
      if (path == '/v1/photos') {
        photos.add({'id': 4, 'au': 1798800000, 'par': 'Awa', 'legende': (body as Map)['legende']});
        return (200, <String, Object>{});
      }
      if (path == '/v1/photos/4') return (200, {'image': _jpeg});
      return fake._default(path);
    };
    Uint8List? taken = Uint8List(400000)..setAll(0, [0xff, 0xd8, 0xff]);
    debugPickPhoto = () async => taken;
    addTearDown(() => debugPickPhoto = null);
    await _signIn(tester);
    await _tap(tester, 'mi-lot-R-000001');
    await _tap(tester, 'mi-photo-add');
    expect(find.textContaining('380 Ko'), findsOneWidget);
    expect(fake.to('/v1/photos'), isEmpty);
    taken = jpeg;
    await _tap(tester, 'mi-photo-add');
    await _type(tester, 'mi-reason', 'Hausse 4');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.to('/v1/photos').single.$4, {'lot': 'R-000001', 'image': _jpeg, 'legende': 'Hausse 4'});
    expect(find.text('Hausse 4'), findsOneWidget);
    await _tap(tester, 'mi-photo-4');
    expect(find.byKey(const Key('mi-photo-big')), findsOneWidget);
    await _tap(tester, 'mi-ok');
    await _end(tester);
  });

  testWidgets('étiquette interne : PDF fabriqué ; code du lot reconnu au scan', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('V-000001', 'vrac')];
    fake.answer = (path, _) {
      final (status, r) = fake._default(path);
      return (status, path == '/v1/lots/V-000001' ? {...r! as Map, 'cree_au': 1798800000, 'contenant': 'MAT-1'} : r);
    };
    Uint8List? pdf;
    LotLabelDialog.debugPrint = (p) async => pdf = p;
    addTearDown(() => LotLabelDialog.debugPrint = null);
    await _signIn(tester);
    await _tap(tester, 'mi-do-humidity');
    await _type(tester, 'mi-find', 'v-000001');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(fake.to('/v1/contenant'), isEmpty);
    expect(tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue, 'V-000001');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-lot-V-000001');
    await _tap(tester, 'mi-label');
    await tester.tap(find.byKey(const Key('mi-print')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(String.fromCharCodes(pdf!.take(5)), '%PDF-');
    expect(find.byType(LotLabelDialog), findsNothing);
    await _end(tester);
  });

  testWidgets('hygiène : rappel, nettoyage coché avec photo, liste de l’administrateur', (tester) async {
    final (fake, _) = await _open(tester);
    final tasks = [
      {'id': 3, 'nom': 'Extracteur', 'validite_h': 168, 'avec_photo': true, 'fait_au': null, 'fait_par': null, 'a_faire': true},
    ];
    fake.answer = (path, _) {
      if (path == '/v1/nettoyages/fait') tasks[0] = {...tasks[0], 'a_faire': false, 'fait_au': 1798800000, 'fait_par': 'Awa'};
      if (path == '/v1/nettoyages/retrait') tasks.clear();
      return path == '/v1/nettoyages' ? (200, {'nettoyages': tasks}) : fake._default(path);
    };
    debugPickPhoto = () async => base64Decode(_jpeg);
    addTearDown(() => debugPickPhoto = null);
    await _signIn(tester);
    expect(find.textContaining('avant de produire : Extracteur'), findsOneWidget);
    await _tap(tester, 'mi-do-clean');
    expect(find.text('Chaque semaine'), findsOneWidget);
    await _tap(tester, 'mi-clean-3');
    expect(fake.to('/v1/nettoyages/fait').single.$4, {'nettoyage': 3, 'image': _jpeg});
    expect(find.textContaining('Fait par Awa'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mi-clean-notice')), findsNothing);
    await poste.signOut();
    await tester.pumpAndSettle();

    fake.role = 'administrateur';
    await _signIn(tester);
    await _tap(tester, 'mi-do-clean');
    expect(find.byKey(const Key('mi-clean-3')), findsNothing);
    await _tap(tester, 'mi-clean-add');
    await _type(tester, 'mi-clean-name', 'Sol');
    await _tap(tester, 'mi-clean-photo');
    await _tap(tester, 'mi-clean-save');
    expect(fake.to('/v1/nettoyages/ajout').single.$4, {'nom': 'Sol', 'validite_h': 12, 'avec_photo': true});
    await _tap(tester, 'mi-clean-remove-3');
    await _tap(tester, 'mi-confirm');
    expect(fake.to('/v1/nettoyages/retrait').single.$4, {'nettoyage': 3});
    expect(find.textContaining("Aucun nettoyage n'est prévu"), findsOneWidget);
    await _end(tester);
  });

  testWidgets('ordres de production : attente, puis mise en pot avec le bon format', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('V-000001', 'vrac', etat: 'libre')];
    final order = {
      'numero': 7, 'etat': 'waiting', 'raison': 'Il manque 1,5 kg de miel contrôlé.', 'format': 1, 'format_nom': 'Pot 500 g',
      'quantite': 6, 'faits': 0, 'en_stock': 0, 'pour_le': '2027-01-20', 'consigne': null, 'demandeur': 'Plateforme',
    };
    fake.answer = (path, _) => path == '/v1/ordres' ? (200, {'ordres': [order, for (var i = 1; i < 5; i++) {...order, 'numero': 7 + i}]}) : fake._default(path);
    await _signIn(tester);
    expect(find.byKey(const Key('mi-order-11')), findsNothing);
    await _tap(tester, 'mi-orders-all');
    expect(find.byKey(const Key('mi-order-11')), findsOneWidget);
    fake.answer = (path, _) => path == '/v1/ordres' ? (200, {'ordres': [order]}) : fake._default(path);
    await poste.signOut();
    await tester.pumpAndSettle();
    await _signIn(tester);
    expect(find.text('En attente'), findsOneWidget);
    expect(find.textContaining('Il manque 1,5 kg'), findsOneWidget);
    expect(find.byKey(const Key('mi-order-jar-7')), findsNothing);
    await poste.signOut();
    await tester.pumpAndSettle();

    order.addAll({'etat': 'started', 'raison': null, 'faits': 2});
    await _signIn(tester);
    expect(find.textContaining('2 pots remplis sur 6'), findsOneWidget);
    await _tap(tester, 'mi-order-jar-7');
    await _tap(tester, 'mi-pick-V-000001');
    // Le format vient de l'ordre : on pèse tout de suite.
    await _type(tester, 'mi-jar', '500');
    await _tap(tester, 'mi-jar-add');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await poste.signOut();
    await tester.pumpAndSettle();

    // Tout est rempli : il reste les étiquettes. Un poste ancien ne connaît pas les ordres.
    order['faits'] = 6;
    await _signIn(tester);
    expect(find.textContaining('Tous les pots sont remplis'), findsOneWidget);
    expect(find.byKey(const Key('mi-order-jar-7')), findsNothing);
    await poste.signOut();
    await tester.pumpAndSettle();
    fake.answer = (path, _) => path == '/v1/ordres' ? (404, {'erreur': 'Appel inconnu.'}) : fake._default(path);
    await _signIn(tester);
    expect(find.text('À produire'), findsNothing);
    expect(find.byKey(const Key('mi-lot-V-000001')), findsOneWidget);
    await _end(tester);
  });

  testWidgets('étiquettes de vente : demande, attente, impression, étiquette ratée', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('P-000001', 'fini', etat: 'libre')];
    var labels = <String, dynamic>{'etat': 'a_demander', 'relie': false, 'imprimable': true, 'essai': false, 'numeros': []};
    fake.answer = (path, _) => switch (path) {
          '/v1/lots/P-000001' => (200, {..._lot('P-000001', 'fini', etat: 'libre'), 'format': 'Pot 500 g', 'pots': 2, 'recoltes': []}),
          '/v1/etiquettes/P-000001' => (200, labels),
          _ => fake._default(path),
        };
    Uint8List? pdf;
    SaleLabels.debugPrint = (p) async => pdf = p;
    addTearDown(() => SaleLabels.debugPrint = null);
    await _signIn(tester);
    await _tap(tester, 'mi-lot-P-000001');
    expect(find.textContaining('relier ce format'), findsOneWidget);
    expect(find.byKey(const Key('mi-sale-ask')), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    labels = {...labels, 'relie': true};
    await _tap(tester, 'mi-lot-P-000001');
    labels = {...labels, 'etat': 'en_attente'};
    await _tap(tester, 'mi-sale-ask');
    expect(fake.to('/v1/etiquettes').single.$4, {'lot': 'P-000001'});
    expect(find.textContaining('Numéros demandés'), findsOneWidget);
    labels = {
      ...labels,
      'etat': 'faite',
      'code': 'MIEL500-270101-01',
      'produit': 'Miel essai',
      'dluo': '2029-01-01',
      'numeros': [for (final n in ['CB00000000001', 'CB00000000002']) {'serie': n, 'ratee': false}],
    };
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Imprimer 2 étiquettes'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('mi-sale-print')));
    await tester.tap(find.byKey(const Key('mi-sale-print')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(String.fromCharCodes(pdf!.take(5)), '%PDF-');

    await _tap(tester, 'mi-sale-spoiled');
    await _type(tester, 'mi-spoiled-find', 'CB-00000-00000-2');
    expect(find.byKey(const Key('mi-spoiled-CB00000000001')), findsNothing);
    await _tap(tester, 'mi-spoiled-CB00000000002');
    await _tap(tester, 'mi-spoiled-ok');
    await _type(tester, 'mi-reason', 'déchirée');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.to('/v1/etiquettes/ratees').single.$4, {
      'lot': 'P-000001',
      'numeros': ['CB00000000002'],
      'motif': 'déchirée',
    });
    await _end(tester);
  });

  testWidgets('mise en stock : chaque pot étiqueté est scanné, doublon et refus dits', (tester) async {
    JarScanPage.debugNoCamera = true;
    addTearDown(() => JarScanPage.debugNoCamera = false);
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('P-000001', 'fini', etat: 'libre')];
    var scan = (200, <String, dynamic>{'lot': 'P-000001', 'serie': 'CB00000000001', 'deja': false, 'scannes': 1, 'total': 2});
    fake.answer = (path, _) => switch (path) {
          '/v1/ordres' => (200, {'ordres': []}),
          '/v1/scans' => scan,
          '/v1/lots/P-000001' => (200, {..._lot('P-000001', 'fini', etat: 'libre'), 'format': 'Pot 500 g', 'pots': 2, 'recoltes': []}),
          '/v1/etiquettes/P-000001' => (200, {
              'etat': 'faite', 'relie': true, 'imprimable': true, 'essai': false,
              'code': 'MIEL500-270101-01', 'produit': 'Miel essai', 'dluo': '2029-01-01',
              'numeros': [
                {'serie': 'CB00000000001', 'ratee': false, 'scanne': true, 'en_stock': true, 'refus': null},
                {'serie': 'CB00000000002', 'ratee': false, 'scanne': true, 'en_stock': false, 'refus': 'Lot rappelé.'},
              ],
            }),
          _ => fake._default(path),
        };
    await _signIn(tester);
    await _tap(tester, 'mi-do-scan');
    await _type(tester, 'mi-scan-code', 'https://corabeille.com/v/CB-00000-00000-1');
    await _tap(tester, 'mi-scan-send');
    expect(fake.to('/v1/scans').single.$4, {'code': 'https://corabeille.com/v/CB-00000-00000-1'});
    expect(find.text('Pot CB-00000-00000-1 scanné'), findsOneWidget);
    expect(find.text('Lot P-000001 : 1 sur 2'), findsOneWidget);
    scan = (200, {...scan.$2, 'deja': true});
    await _type(tester, 'mi-scan-code', 'CB-00000-00000-1');
    await _tap(tester, 'mi-scan-send');
    expect(find.textContaining('déjà scanné'), findsOneWidget);
    scan = (422, {'erreur': "Ce code n'est pas celui d'un pot de la miellerie."});
    await _type(tester, 'mi-scan-code', 'autre');
    await _tap(tester, 'mi-scan-send');
    expect(find.textContaining("n'est pas celui d'un pot"), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await _tap(tester, 'mi-lot-P-000001');
    expect(find.text('Pots scannés : 2 sur 2. En stock : 1.'), findsOneWidget);
    expect(find.textContaining('Lot rappelé.'), findsOneWidget);
    expect(find.byKey(const Key('mi-sale-scan')), findsOneWidget);
    await _end(tester);
  });

  testWidgets('produits vendus : l’administrateur relie un format à la boutique', (tester) async {
    final (fake, _) = await _open(tester);
    fake.role = 'administrateur';
    await _signIn(tester);
    await _tap(tester, 'mi-do-products');
    expect(find.text('Pas encore relié'), findsOneWidget);
    await _tap(tester, 'mi-format-1');
    await _type(tester, 'mi-product-sku', 'miel500');
    await _type(tester, 'mi-product-name', 'Miel essai');
    await _type(tester, 'mi-product-months', '24');
    await _tap(tester, 'mi-product-save');
    expect(fake.to('/v1/formats/produit').single.$4, {'format': 1, 'sku': 'MIEL500', 'nom': 'Miel essai', 'dluo_mois': 24});
    await _end(tester);
  });

  testWidgets('la qualité libère ; une connexion finie ferme les fiches', (tester) async {
    final (fake, _) = await _open(tester);
    fake
      ..role = 'qualite'
      ..lots = [_lot('V-000001', 'vrac')];
    await _signIn(tester);
    await _tap(tester, 'mi-lot-V-000001');
    expect(find.text('Rucher nord, ruche R4'), findsOneWidget);
    await _tap(tester, 'mi-release');
    await _tap(tester, 'mi-reason-ok');
    expect(fake.to('/v1/liberations').single.$4, {'lot': 'V-000001'});
    await _tap(tester, 'mi-block');
    await _type(tester, 'mi-reason', 'Odeur anormale');
    fake.answer = (path, _) => (401, {'erreur': 'Connexion terminée.'});
    await _tap(tester, 'mi-reason-ok');
    expect(poste.me, isNull);
    expect(find.byKey(const Key('mi-release')), findsNothing);
    expect(find.byKey(const Key('mi-do-humidity')), findsNothing);
  });

  testWidgets('cinq minutes sans toucher l’écran : la connexion se ferme', (tester) async {
    final (fake, _) = await _open(tester);
    await _signIn(tester);
    await _tap(tester, 'mi-do-receive');
    await tester.pump(const Duration(minutes: 4));
    await tester.tap(find.byKey(const Key('mi-name')));
    await tester.pump(const Duration(minutes: 4));
    expect(poste.me, isNotNull);
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(poste.me, isNull);
    expect(fake.to('/v1/deconnexion'), hasLength(1));
    expect(find.byKey(const Key('mi-person-p1')), findsOneWidget);
  });

  testWidgets('connexion finie pendant la réponse affichée : retour au choix du nom', (tester) async {
    final (fake, _) = await _open(tester);
    fake.lots = [_lot('R-000001', 'reception')];
    await _signIn(tester);
    await _tap(tester, 'mi-do-temperature');
    await _tap(tester, 'mi-pick-R-000001');
    await _type(tester, 'mi-value', '35');
    await _tap(tester, 'mi-save');
    fake.answer = (path, _) => path == '/v1/temperatures'
        ? (200, {'avis': 'conforme', 'lot': _lot('R-000001', 'reception')})
        : fake._default(path);
    await _tap(tester, 'mi-confirm');
    expect(find.text('Mesure conforme.'), findsOneWidget);
    await _end(tester);
    expect(find.byKey(const Key('mi-person-p1')), findsOneWidget);
  });

  testWidgets('en anglais, sans texte manquant', (tester) async {
    final (fake, _) = await _open(tester, lang: 'en');
    fake.lots = [_lot('V-000001', 'vrac', etat: 'libre')];
    await _signIn(tester);
    expect(find.text('Jarring'), findsOneWidget);
    expect(find.textContaining('mi_'), findsNothing);
    await _tap(tester, 'mi-do-jar');
    expect(find.textContaining('mi_'), findsNothing);
    await _end(tester);
  });
}

/// Les essais Flutter bloquent le réseau par défaut ; ici le serveur est sur cette machine.
class _RealHttp extends HttpOverrides {}
