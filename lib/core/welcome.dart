// Ouverture animée et bienvenue (propriétaire, 10/12/2026) : jouées une seule fois à la première
// installation ; après une mise à jour, seule l'ouverture animée, une fois ; ensuite plus jamais,
// sauf données de l'application effacées ou réinstallation. On garde la version vue.
// Écran de bienvenue vu ou non (aucun module en plus) : coffre de l'appareil sur téléphone et
// tablette, petit fichier dans le dossier de l'application sur ordinateur (sous Linux, le coffre
// du système peut manquer et son module arrête alors l'application). En cas d'erreur, l'écran
// n'est pas imposé : il ne doit jamais bloquer l'application.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Magasin adapté à l'appareil.
WelcomeStore defaultWelcomeStore() {
  try {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      return FileWelcomeStore(appDataDir());
    }
  } catch (_) {}
  return SecureWelcomeStore();
}

/// Dossier des données de l'application sur ordinateur (aussi pour les réglages d'affichage).
String appDataDir() {
  final env = Platform.environment;
  if (Platform.isWindows) {
    return '${env['APPDATA'] ?? env['LOCALAPPDATA'] ?? '.'}\\CORABEILLE';
  }
  if (Platform.isMacOS) {
    return '${env['HOME'] ?? '.'}/Library/Application Support/com.corabeille.app';
  }
  final xdg = env['XDG_DATA_HOME'];
  return '${xdg != null && xdg.isNotEmpty ? xdg : '${env['HOME'] ?? '.'}/.local/share'}/com.corabeille.app';
}

class FileWelcomeStore implements WelcomeStore {
  FileWelcomeStore(this.dir);
  final String dir;
  File get _file => File('$dir${Platform.pathSeparator}welcome_seen_v1');

  @override
  Future<String?> seenVersion() async {
    try {
      if (!await _file.exists()) return null;
      final v = (await _file.readAsString()).trim();
      // Ancien fichier (« 1 ») : bienvenue vue sur une version plus ancienne.
      return v.isEmpty || v == '1' ? 'old' : v;
    } catch (_) {
      return 'unknown';
    }
  }

  @override
  Future<void> markSeen(String version) async {
    try {
      await Directory(dir).create(recursive: true);
      await _file.writeAsString(version);
    } catch (_) {}
  }
}

abstract class WelcomeStore {
  /// Version de l'application à laquelle l'ouverture a été vue ; null = jamais (installation).
  Future<String?> seenVersion();
  Future<void> markSeen(String version);
}

class SecureWelcomeStore implements WelcomeStore {
  static const _legacy = 'welcome_seen_v1';
  static const _key = 'welcome_seen_version';
  final _vault = const FlutterSecureStorage();

  @override
  Future<String?> seenVersion() async {
    try {
      final v = await _vault.read(key: _key);
      if (v != null && v.isNotEmpty) return v;
      return await _vault.read(key: _legacy) == '1' ? 'old' : null;
    } catch (_) {
      // Coffre illisible : on n'impose rien (l'ouverture ne bloque jamais l'application).
      return 'unknown';
    }
  }

  @override
  Future<void> markSeen(String version) async {
    try {
      await _vault.write(key: _key, value: version);
    } catch (_) {}
  }
}

class MemoryWelcomeStore implements WelcomeStore {
  MemoryWelcomeStore({this.value = false, this.version});

  /// Vue (sur n'importe quelle version) ; [version] : version vue, si connue.
  bool value;
  String? version;
  @override
  Future<String?> seenVersion() async => version ?? (value ? 'same' : null);
  @override
  Future<void> markSeen(String v) async {
    value = true;
    version = v;
  }
}
