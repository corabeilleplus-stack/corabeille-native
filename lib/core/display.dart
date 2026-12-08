// Affichage et accessibilité (mêmes réglages que le site, src/lib/preferences.ts) : thème, taille
// du texte, contraste renforcé, mouvement réduit, économie de données, liens soulignés, langue.
// Gardés sur l'appareil (coffre sur téléphone et tablette, petit fichier sur ordinateur, comme le
// guide de bienvenue). Les réglages du système (sombre, taille du texte, animations réduites,
// contraste) sont toujours respectés en plus : on ne peut que renforcer, jamais affaiblir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'welcome.dart' show appDataDir;

enum ThemePref { system, light, dark }

enum FontScale { small, normal, large, xlarge }

const fontFactors = {
  FontScale.small: 0.9,
  FontScale.normal: 1.0,
  FontScale.large: 1.15,
  FontScale.xlarge: 1.3,
};

abstract class DisplayStore {
  Future<String?> load();
  Future<void> save(String json);
}

class FileDisplayStore implements DisplayStore {
  FileDisplayStore(this.dir);
  final String dir;
  File get _file => File('$dir${Platform.pathSeparator}display_v1.json');
  @override
  Future<String?> load() async {
    try {
      return await _file.exists() ? await _file.readAsString() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String json) async {
    try {
      await Directory(dir).create(recursive: true);
      await _file.writeAsString(json);
    } catch (_) {}
  }
}

class SecureDisplayStore implements DisplayStore {
  static const _key = 'display_v1';
  final _vault = const FlutterSecureStorage();
  @override
  Future<String?> load() async {
    try {
      return await _vault.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String json) async {
    try {
      await _vault.write(key: _key, value: json);
    } catch (_) {}
  }
}

class MemoryDisplayStore implements DisplayStore {
  String? value;
  @override
  Future<String?> load() async => value;
  @override
  Future<void> save(String json) async => value = json;
}

DisplayStore defaultDisplayStore() {
  try {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      return FileDisplayStore(appDataDir());
    }
  } catch (_) {}
  return SecureDisplayStore();
}

class DisplayPrefs extends ChangeNotifier {
  DisplayPrefs([DisplayStore? store]) : _store = store ?? MemoryDisplayStore();
  final DisplayStore _store;

  ThemePref theme = ThemePref.system;
  FontScale fontScale = FontScale.normal;
  bool highContrast = false;
  bool reducedMotion = false;
  bool dataSaver = false;
  bool underlineLinks = false;

  /// Langue choisie : null = celle de l'appareil.
  String? language;

  Future<void> load() async {
    try {
      final raw = await _store.load();
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      theme = ThemePref.values.firstWhere(
        (t) => t.name == j['theme'],
        orElse: () => ThemePref.system,
      );
      fontScale = FontScale.values.firstWhere(
        (f) => f.name == j['font'],
        orElse: () => FontScale.normal,
      );
      highContrast = j['contrast'] == true;
      reducedMotion = j['motion'] == true;
      dataSaver = j['saver'] == true;
      underlineLinks = j['underline'] == true;
      language = j['lang'] == 'fr' || j['lang'] == 'en'
          ? j['lang'] as String
          : null;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    notifyListeners();
    await _store.save(
      jsonEncode({
        'theme': theme.name,
        'font': fontScale.name,
        'contrast': highContrast,
        'motion': reducedMotion,
        'saver': dataSaver,
        'underline': underlineLinks,
        'lang': language,
      }),
    );
  }

  void update(void Function(DisplayPrefs p) change) {
    change(this);
    _save();
  }

  void reset() => update((p) {
    p.theme = ThemePref.system;
    p.fontScale = FontScale.normal;
    p.highContrast = false;
    p.reducedMotion = false;
    p.dataSaver = false;
    p.underlineLinks = false;
    p.language = null;
  });
}

/// Réglages d'affichage disponibles dans tous les écrans.
class DisplayScope extends InheritedNotifier<DisplayPrefs> {
  const DisplayScope({
    super.key,
    required DisplayPrefs prefs,
    required super.child,
  }) : super(notifier: prefs);

  static DisplayPrefs? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DisplayScope>()?.notifier;
}
