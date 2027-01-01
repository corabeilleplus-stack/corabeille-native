// Aperçus des écrans de la miellerie sur tablette, avec un faux poste. À lancer à la main :
// flutter test test_apercu/miellerie_apercu_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/poste.dart';
import 'package:corabeille/screens/miellerie_scan.dart';
import 'package:corabeille/screens/miellerie_screen.dart';
import 'package:corabeille/theme.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/fakes.dart';

Future<void> _font(String family, String file) async {
  final f = File(file);
  if (!f.existsSync()) return;
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();
}

Map<String, dynamic> _lot(String code, String stage, String state, int g) =>
    {'code': code, 'stade': stage, 'etat': state, 'poids_g': g, 'reste_g': g};

String _role = 'operateur';

Object? _answer(String path) => switch (path) {
      '/v1/personnes' => {
          'personnes': [
            for (final (i, n) in ['Administrateur (essai)', 'Opérateur (essai)', 'Qualité (essai)', 'Responsable (essai)'].indexed)
              {'id': 'p$i', 'nom': n},
          ],
        },
      '/v1/connexion' => {'session': 's'},
      '/v1/moi' => {'id': 'p1', 'nom': _role == 'operateur' ? 'Opérateur (essai)' : 'Administrateur (essai)', 'role': _role, 'atelier': 1},
      '/v1/equipe' => {
          'equipe': [
            for (final (r, n, c) in [
              ('administrateur', 'Administrateur (essai)', true),
              ('operateur', 'Opérateur (essai)', true),
              ('qualite', 'Qualité (essai)', false),
            ])
              {'id': r, 'nom': n, 'role': r, 'code_choisi': c},
          ],
        },
      '/v1/nettoyages' => {
          'nettoyages': [
            {'id': 1, 'nom': 'Plan de travail et outils', 'validite_h': 12, 'avec_photo': false, 'fait_au': 1798800000, 'fait_par': 'Awa', 'a_faire': false},
            {'id': 2, 'nom': 'Extracteur', 'validite_h': 168, 'avec_photo': true, 'fait_au': null, 'fait_par': null, 'a_faire': true},
          ],
        },
      '/v1/ordres' => {
          'ordres': [
            {'numero': 12, 'etat': 'started', 'raison': null, 'format': 1, 'format_nom': "Pot d'essai 500 g", 'quantite': 24, 'faits': 10, 'en_stock': 10, 'pour_le': null, 'consigne': null, 'demandeur': 'Plateforme (essai)'},
            {'numero': 13, 'etat': 'waiting', 'raison': 'Il manque 6 kg de miel contrôlé.', 'format': 2, 'format_nom': "Pot d'essai 1 kg", 'quantite': 12, 'faits': 0, 'en_stock': 0, 'pour_le': '2027-01-20', 'consigne': null, 'demandeur': 'Administrateur (essai)'},
          ],
        },
      '/v1/tablettes' => {'tablettes': [{'id': 1, 'nom': "Tablette d'essai"}]},
      '/v1/invitations/tablette' => {'code': 'ABCD2345'},
      '/v1/formats' => {'formats': [{'id': 1, 'nom': "Pot d'essai 500 g", 'poids_net_g': 500, 'tolerance_g': 5}]},
      '/v1/lots' => {
          'lots': [
            _lot('R-000003', 'reception', 'en_controle', 18350),
            _lot('V-000001', 'vrac', 'libre', 12400),
            _lot('V-000002', 'vrac', 'bloque', 9800),
            _lot('P-000001', 'fini', 'libre', 5010),
          ],
        },
      '/v1/lots/P-000001' => {
          ..._lot('P-000001', 'fini', 'libre', 5010),
          'format': "Pot d'essai 500 g",
          'pots': 10,
          'recoltes': [{'lot': 'R-000001', 'origine': "Rucher d'essai", 'ruche': 'A-1', 'recolte_le': '2026-12-30'}],
          'photos': [],
        },
      '/v1/scans' => {'lot': 'P-000001', 'serie': 'CB00000000006', 'deja': false, 'scannes': 7, 'total': 10},
      '/v1/etiquettes/P-000001' => {
          'etat': 'faite', 'relie': true, 'imprimable': true, 'essai': false,
          'code': 'ESSAI500-270101-01', 'produit': "Miel d'essai 500 g", 'dluo': '2029-01-01',
          'numeros': [for (var i = 0; i < 10; i++) {'serie': 'CB0000000000$i', 'ratee': false, 'scanne': i < 6, 'en_stock': i < 6, 'refus': null}],
        },
      _ => <String, dynamic>{},
    };

Future<void> _open(WidgetTester tester, {required bool registered}) async {
  final store = MemoryPosteStore();
  if (registered) store.values['cb-poste-lien'] = jsonEncode(PosteLink('192.168.1.10', 8443, 'ab' * 32, 'j').toJson());
  JarScanPage.debugNoCamera = true;
  poste = PosteService(store: store, transport: (_, _, path, _, _) async => (200, jsonEncode(_answer(path))));
  tester.view.physicalSize = const Size(1600, 2200);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    api: Api(base: 'https://exemple.test'),
    auth: FakeAuth(),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const MiellerieScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _shot(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('png/$name.png'));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    // ignore: invalid_use_of_visible_for_testing_member
    DeviceCaps.debugOverride = DeviceCaps.tablet;
    await _font('Open Sans', 'assets/fonts/OpenSans.ttf');
    await _font('Playfair Display', 'assets/fonts/PlayfairDisplay.ttf');
    final root = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
    await _font('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  });

  testWidgets('relier la tablette', (tester) async {
    await _open(tester, registered: false);
    await _shot('miellerie-relier');
  });

  testWidgets('choisir son nom, accueil, réception, mise en pot', (tester) async {
    await _open(tester, registered: true);
    await _shot('miellerie-personnes');
    await _tap(tester, 'mi-person-p1');
    await tester.enterText(find.byKey(const Key('mi-code')), '4829');
    await _tap(tester, 'mi-enter');
    await _shot('miellerie-accueil');
    await _tap(tester, 'mi-do-clean');
    await _shot('miellerie-hygiene');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-do-receive');
    await _shot('miellerie-reception');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-do-jar');
    await _tap(tester, 'mi-pick-V-000001');
    await _tap(tester, 'mi-format-1');
    for (final g in ['501', '499', '502']) {
      await tester.enterText(find.byKey(const Key('mi-jar')), g);
      await _tap(tester, 'mi-jar-add');
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _shot('miellerie-mise-en-pot');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-do-transfer');
    await _tap(tester, 'mi-pick-V-000001');
    await _shot('miellerie-transvasement');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mi-lot-P-000001')));
    await _tap(tester, 'mi-lot-P-000001');
    await _shot('miellerie-etiquettes-vente');
    await _tap(tester, 'mi-sale-scan');
    await tester.enterText(find.byKey(const Key('mi-scan-code')), 'CB00000000006');
    await tester.pump();
    await _tap(tester, 'mi-scan-send');
    await _shot('miellerie-mise-en-stock');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await poste.signOut();
    await tester.pumpAndSettle();
  });

  testWidgets('administrateur : personnes et appareils', (tester) async {
    _role = 'administrateur';
    addTearDown(() => _role = 'operateur');
    await _open(tester, registered: true);
    await _tap(tester, 'mi-person-p0');
    await tester.enterText(find.byKey(const Key('mi-code')), '4829');
    await _tap(tester, 'mi-enter');
    await _tap(tester, 'mi-do-products');
    await _shot('miellerie-produits');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'mi-do-team');
    await _shot('miellerie-equipe');
    await _tap(tester, 'mi-add-device');
    await tester.enterText(find.byKey(const Key('mi-reason')), 'Tablette 2');
    await tester.pump();
    await _tap(tester, 'mi-reason-ok');
    await _shot('miellerie-relier-autre');
    await _tap(tester, 'mi-ok');
    await poste.signOut();
    await tester.pumpAndSettle();
  });
}
