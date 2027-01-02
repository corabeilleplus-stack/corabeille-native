// Essai contre le vrai logiciel du poste (dépôt corabeille-production), sur cette machine, avec sa
// base d'essai. À lancer à la main :
//   CB_POSTE_BIN=…/target/debug/corabeille-production flutter test test_poste
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:corabeille/core/json.dart';
import 'package:corabeille/core/poste.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _m(int v) => {'valeur': v, 'motif': 'Balance non reliée au logiciel'};

void main() {
  final bin = Platform.environment['CB_POSTE_BIN'] ?? '';
  test('de la récolte au pot, avec renvoi d’une action', skip: bin.isEmpty ? 'CB_POSTE_BIN absent' : false, () async {
    final dir = await Directory.systemTemp.createTemp('cb-poste-reel');
    final env = {
      'CB_BASE': '${dir.path}/base.db',
      'CB_CERTIFICAT': '${dir.path}/certificat',
      'CB_ECOUTE': '127.0.0.1:18443',
    };
    // Accord d'un compte CORABEILLE, simulé : sans lui le poste reste fermé.
    final at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final receipt = jsonEncode({'link': 'lien', 'software': 'production', 'computer': 'PC', 'by': 'awa', 'by_name': 'Awa'});
    final signature = Hmac(sha256, utf8.encode('essai')).convert(utf8.encode('$at.$receipt')).toString();
    await File('${dir.path}/activation.json').writeAsString(
      jsonEncode({'secret': 'essai', 'recu': receipt, 'signe_au': at, 'signature': signature, 'recu_au': at}),
    );
    final created = await Process.run(bin, ['initialiser'], environment: env);
    expect(created.exitCode, 0, reason: '${created.stderr}');
    final ready = await Process.run(bin, ['essai'], environment: env);
    expect(ready.exitCode, 0, reason: '${ready.stderr}');
    final out = '${ready.stdout}';
    final tablet = RegExp(r'Code de la tablette : (\S+)').firstMatch(out)!.group(1)!;
    final codes = {
      for (final m in RegExp(r'^(.+) : ([0-9A-Z]{6,16})$', multiLine: true).allMatches(out))
        if (!m.group(1)!.startsWith('Code de')) m.group(1)!: m.group(2)!,
    };
    expect(codes, hasLength(4), reason: out);
    final print = '${(await Process.run(bin, ['empreinte'], environment: env)).stdout}'.trim();
    final server = await Process.start(bin, ['servir'], environment: env);
    // La sortie reste lue jusqu'au bout : fermée trop tôt, elle arrêterait le poste.
    final listening = Completer<void>();
    server.stdout.transform(utf8.decoder).listen((l) => l.contains('écoute') && !listening.isCompleted ? listening.complete() : null);
    await listening.future;

    try {
      // Une réponse perdue : la demande arrive au poste, mais l'appareil ne reçoit rien.
      var lose = false;
      final p = PosteService(
        store: MemoryPosteStore(),
        transport: (l, m, path, h, b) async {
          final r = await posteHttps(l, m, path, h, b);
          if (lose) {
            lose = false;
            throw const PosteUnreachable(sent: true);
          }
          return r;
        },
      );
      await p.register(PosteInvitation('127.0.0.1', 18443, print, tablet));
      for (final c in codes.values) {
        await p.chooseCode(c.toLowerCase(), '4829');
      }
      final people = await p.people();
      expect(people, hasLength(4));
      Future<void> enter(String role) async {
        for (final x in people) {
          await p.signIn('${x['id']}', '4829');
          if (p.role == role) return;
          await p.signOut();
        }
        fail('personne avec le rôle $role');
      }

      await expectLater(p.signIn('${people.first['id']}', '4820'), throwsA(isA<PosteRefused>()));
      await enter('operateur');
      final r = await p.act('/v1/receptions', {
        'origine_type': 'rucher',
        'origine': 'Rucher nord',
        'ruche': 'R4',
        'recolte_le': DateTime.now().toUtc().toIso8601String().substring(0, 10),
        'contenant': 'SEAU-12',
        'poids': _m(18350),
      });
      expect(r['code'], 'R-000001');
      expect((await p.lotIn('SEAU-12'))!['code'], 'R-000001');
      // La plus grande photo acceptée par l'application, envoyée deux fois : gardée une fois.
      final photo = base64Encode(Uint8List(380000)..setAll(0, [0xff, 0xd8, 0xff]));
      for (var i = 0; i < 2; i++) {
        await p.ask('/v1/photos', {'lot': 'R-000001', 'image': photo, 'legende': 'Hausse 4'});
      }
      final sheet = await p.get('/v1/lots/R-000001');
      expect((sheet['contenant'], sheet['cree_au'] is int), ('SEAU-12', true));
      final kept = jsonList(sheet['photos']).single;
      expect((await p.get('/v1/photos/${kept['id']}'))['image'], photo);
      // Pas d'extraction avant le nettoyage.
      final m = {'receptions': ['R-000001'], 'contenant': 'MAT-1', 'miel': _m(12000)};
      await expectLater(
        p.act('/v1/extractions', m),
        throwsA(isA<PosteRefused>().having((e) => e.message, 'message', startsWith('Nettoyage à faire'))),
      );
      final task = jsonList((await p.get('/v1/nettoyages'))['nettoyages']).single;
      await p.ask('/v1/nettoyages/fait', {'nettoyage': task['id']});
      lose = true;
      await expectLater(
        p.act('/v1/extractions', {'receptions': ['R-000001'], 'contenant': 'MAT-1', 'miel': _m(12000)}),
        throwsA(isA<PosteUnreachable>()),
      );
      expect(p.pending, isNotNull);
      expect((await p.resend())['code'], 'V-000001');
      expect(p.pending, isNull);
      expect(jsonList((await p.get('/v1/lots'))['lots']), hasLength(1), reason: 'une seule extraction');
      await p.signOut();

      await enter('qualite');
      final h = await p.act('/v1/humidites', {'lot': 'V-000001', 'mesure': _m(178)});
      expect(h['avis'], 'conforme');
      await p.act('/v1/temperatures', {'lot': 'V-000001', 'mesure': _m(345)});
      expect((await p.act('/v1/liberations', {'lot': 'V-000001'}))['etat'], 'libre');
      await p.signOut();

      await enter('operateur');
      // Ordre d'essai : le miel contrôlé suffit, on peut commencer.
      final order = jsonList((await p.get('/v1/ordres'))['ordres']).single;
      expect((order['etat'], order['quantite'], order['faits']), ('ready', 6, 0));
      final f = jsonList((await p.get('/v1/formats'))['formats']).single;
      await expectLater(
        p.act('/v1/mises-en-pot', {'lot': 'V-000001', 'format': f['id'], 'pots': [_m(400)], 'perte_g': 0}),
        throwsA(isA<PosteRefused>().having((e) => e.message, 'message', contains('Pot 1 refusé'))),
      );
      expect(p.pending, isNull);
      final j = await p.act('/v1/mises-en-pot', {
        'lot': 'V-000001',
        'format': f['id'],
        'pots': [for (var i = 0; i < 10; i++) _m(500 + i % 3)],
        'perte_g': 20,
      });
      final lot = await p.get('/v1/lots/${j['code']}');
      expect((lot['stade'], lot['pots']), ('fini', 10));
      expect(jsonList(lot['recoltes']).single['origine'], 'Rucher nord');
      final t = await p.act('/v1/transvasements', {
        'sources': [{'lot': 'V-000001', 'poids_g': 6971}],
        'contenant': 'MAT-2',
        'obtenu': _m(6900),
      });
      expect((t['code'], t['etat']), ('V-000002', 'en_controle'));
      expect((await p.lotIn('MAT-2'))!['code'], 'V-000002');
      await p.signOut();

      await enter('administrateur');
      final team = jsonList((await p.get('/v1/equipe'))['equipe']);
      expect((team.length, team.every((x) => x['code_choisi'] == true)), (4, true));
      final again = await p.ask('/v1/invitations/tablette', {'nom': 'Tablette 2', 'atelier': p.me!['atelier']});
      final second = PosteService(store: MemoryPosteStore());
      await second.register(PosteInvitation('127.0.0.1', 18443, print, '${again['code']}'));
      expect(await second.people(), hasLength(4));
      final device = jsonList((await p.get('/v1/tablettes'))['tablettes']).firstWhere((d) => d['nom'] == 'Tablette 2');
      await p.act('/v1/tablettes/retrait', {'tablette': device['id']});
      // La cire, des opercules à la cire libérée.
      expect(await p.get('/v1/cire'), {'temperature_max': null});
      await p.ask('/v1/cire', {'temperature_max': 850});
      await p.signOut();
      await enter('operateur');
      await p.act('/v1/receptions', {
        'matiere': 'opercules',
        'origine_type': 'rucher',
        'origine': 'Rucher nord',
        'recolte_le': DateTime.now().toUtc().toIso8601String().substring(0, 10),
        'contenant': 'BAC-1',
        'poids': _m(4000),
      });
      await p.act('/v1/extractions', {'receptions': ['R-000002'], 'contenant': 'BAC-2', 'miel': _m(3000)});
      await p.signOut();
      await enter('qualite');
      expect((await p.act('/v1/temperatures', {'lot': 'V-000003', 'mesure': _m(900)}))['avis'], 'alerte');
      await expectLater(p.act('/v1/liberations', {'lot': 'V-000003'}), throwsA(isA<PosteRefused>()));
      expect((await p.act('/v1/liberations', {'lot': 'V-000003', 'motif': 'Couleur et odeur normales'}))['etat'], 'libre');
      // Une sortie, puis le rappel d'un lot et de ses pots.
      final out = await p.act('/v1/sorties', {'lot': 'V-000003', 'raison': 'echantillon', 'poids': _m(100), 'beneficiaire': 'Laboratoire'});
      expect(out['reste_g'], 2900);
      expect(jsonList((await p.get('/v1/lots/V-000003'))['sorties']).single['beneficiaire'], 'Laboratoire');
      final recall = await p.act('/v1/rappels', {'lot': 'R-000001', 'motif': 'Odeur anormale'});
      expect([for (final l in jsonList(recall['lots'])) l['code']], ['R-000001', 'V-000001', 'P-000001', 'V-000002']);
      expect(recall['pots'], 10);
      await p.act('/v1/rappels/fin',
          {'rappel': recall['id'], 'retrouves': 10, 'remplaces': 0, 'detruits': 10, 'conclusion': 'Lot détruit'});
      expect(jsonList((await p.get('/v1/rappels'))['rappels']).single['detruits'], 10);
      await p.signOut();
      await enter('administrateur');
      await expectLater(second.people(), throwsA(isA<PosteRefused>()));
      second.dispose();
      await p.signOut();
      p.dispose();
    } finally {
      server.kill();
      await server.exitCode;
      await dir.delete(recursive: true);
    }
  });
}
