// Réglages communs des essais : le guide du profil est considéré comme déjà vu (sinon il
// s'ouvrirait par-dessus les écrans essayés) ; test/guide_test.dart le vérifie à part.
import 'dart:async';

import 'package:corabeille/core/guide_store.dart';
import 'package:corabeille/main.dart' show guideStore;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  guideStore = MemoryGuideStore(allSeen: true);
  await testMain();
}
