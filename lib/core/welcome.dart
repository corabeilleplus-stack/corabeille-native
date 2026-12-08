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
  Future<bool> seen() async {
    try {
      return await _file.exists();
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setSeen(bool value) async {
    try {
      if (value) {
        await Directory(dir).create(recursive: true);
        await _file.writeAsString('1');
      } else if (await _file.exists()) {
        await _file.delete();
      }
    } catch (_) {}
  }
}

abstract class WelcomeStore {
  Future<bool> seen();
  Future<void> setSeen(bool value);
}

class SecureWelcomeStore implements WelcomeStore {
  static const _key = 'welcome_seen_v1';
  final _vault = const FlutterSecureStorage();

  @override
  Future<bool> seen() async {
    try {
      return await _vault.read(key: _key) == '1';
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setSeen(bool value) async {
    try {
      if (value) {
        await _vault.write(key: _key, value: '1');
      } else {
        await _vault.delete(key: _key);
      }
    } catch (_) {}
  }
}

class MemoryWelcomeStore implements WelcomeStore {
  MemoryWelcomeStore({this.value = false});
  bool value;
  @override
  Future<bool> seen() async => value;
  @override
  Future<void> setSeen(bool v) async => value = v;
}
