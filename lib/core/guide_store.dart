// Guide du profil vu ou non, par compte et par profil (propriétaire, 10/12/2026 : le guide passe
// à la première ouverture, puis après inscription ou connexion, adapté au profil ; il reste
// toujours accessible). Téléphone et tablette : coffre de l'appareil ; ordinateur : petit fichier.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'welcome.dart' show appDataDir;

abstract class GuideStore {
  Future<bool> seen(String userId, String role);
  Future<void> setSeen(String userId, String role);
  static String key(String userId, String role) =>
      'guide_v1_${userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}_${role.replaceAll(RegExp(r'[^a-z_]'), '')}';
}

GuideStore defaultGuideStore() {
  try {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      return _FileGuideStore(appDataDir());
    }
  } catch (_) {}
  return _SecureGuideStore();
}

class _SecureGuideStore implements GuideStore {
  final _vault = const FlutterSecureStorage();
  @override
  Future<bool> seen(String userId, String role) async {
    try {
      return await _vault.read(key: GuideStore.key(userId, role)) == '1';
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setSeen(String userId, String role) async {
    try {
      await _vault.write(key: GuideStore.key(userId, role), value: '1');
    } catch (_) {}
  }
}

class _FileGuideStore implements GuideStore {
  _FileGuideStore(this.dir);
  final String dir;
  File _f(String u, String r) =>
      File('$dir${Platform.pathSeparator}${GuideStore.key(u, r)}');
  @override
  Future<bool> seen(String userId, String role) async {
    try {
      return await _f(userId, role).exists();
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setSeen(String userId, String role) async {
    try {
      await Directory(dir).create(recursive: true);
      await _f(userId, role).writeAsString('1');
    } catch (_) {}
  }
}

class MemoryGuideStore implements GuideStore {
  MemoryGuideStore({this.allSeen = false});

  /// Essais : guide déjà vu partout (il n'interrompt pas les autres essais).
  final bool allSeen;
  final Set<String> done = {};
  @override
  Future<bool> seen(String userId, String role) async =>
      allSeen || done.contains(GuideStore.key(userId, role));
  @override
  Future<void> setSeen(String userId, String role) async =>
      done.add(GuideStore.key(userId, role));
}
