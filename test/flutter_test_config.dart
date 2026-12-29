// Réglages communs des essais : le guide du profil est considéré comme déjà vu (sinon il
// s'ouvrirait par-dessus les écrans essayés) ; test/guide_test.dart le vérifie à part.
import 'dart:async';
import 'dart:ui';

import 'package:corabeille/core/capabilities.dart';
import 'package:corabeille/core/guide_store.dart';
import 'package:corabeille/main.dart' show guideStore;
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  guideStore = MemoryGuideStore(allSeen: true);
  // Les essais tournent sur un ordinateur : par défaut ils jouent un téléphone ;
  // test/capabilities_test.dart essaie les autres appareils.
  DeviceCaps.debugOverride = DeviceCaps.phone;
  // Revue des écrans (29/12/2026) : toute la suite peut être rejouée sur un autre écran et une autre
  // taille de texte pour relever les débordements, par exemple :
  //   flutter test --dart-define=LARGEUR=320 --dart-define=HAUTEUR=640 --dart-define=TEXTE=1.3
  const w = String.fromEnvironment('LARGEUR');
  if (w.isNotEmpty) {
    final h = double.parse(const String.fromEnvironment('HAUTEUR', defaultValue: '640'));
    final t = double.parse(const String.fromEnvironment('TEXTE', defaultValue: '1.0'));
    setUp(() {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      binding.platformDispatcher.views.first.physicalSize = Size(double.parse(w) * 2, h * 2);
      binding.platformDispatcher.views.first.devicePixelRatio = 2;
      binding.platformDispatcher.textScaleFactorTestValue = t;
    });
  }
  await testMain();
}
