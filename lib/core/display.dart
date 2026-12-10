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

enum FontScale { small, normal, large, xlarge, xxlarge, huge }

const fontFactors = {
  FontScale.small: 0.9,
  FontScale.normal: 1.0,
  FontScale.large: 1.15,
  FontScale.xlarge: 1.3,
  FontScale.xxlarge: 1.6,
  FontScale.huge: 2.0,
};

/// Police : celle de la charte (Open Sans et Playfair Display), une police très lisible (Atkinson
/// Hyperlegible, pensée pour la basse vision) ou celle de l'appareil.
enum FontChoice { brand, readable, device }

/// Densité : serrée, normale, aérée (espaces et zones de toucher plus grands).
enum Density { compact, normal, comfortable }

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
  FontChoice font = FontChoice.brand;
  bool boldText = false;
  bool textSpacing = false;
  Density density = Density.normal;
  bool bigTargets = false;
  bool strongFocus = false;
  bool haptics = true;
  bool grayscale = false;
  bool bubble = true;

  /// Bulle abeille par-dessus les autres applications (ce téléphone seulement, jamais au compte).
  bool phoneBubble = false;

  /// Dernier changement (pour garder le plus récent entre l'appareil et le compte).
  DateTime? updatedAt;

  /// Appelé après chaque changement fait par la personne (envoi au compte).
  void Function(DisplayPrefs p)? onUserChange;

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
      font = FontChoice.values.firstWhere(
        (f) => f.name == j['fontFamily'],
        orElse: () => FontChoice.brand,
      );
      boldText = j['bold'] == true;
      textSpacing = j['spacing'] == true;
      density = Density.values.firstWhere(
        (f) => f.name == j['density'],
        orElse: () => Density.normal,
      );
      bigTargets = j['bigTargets'] == true;
      strongFocus = j['focus'] == true;
      haptics = j['haptics'] != false;
      grayscale = j['grayscale'] == true;
      bubble = j['bubble'] != false;
      phoneBubble = j['phoneBubble'] == true;
      updatedAt = DateTime.tryParse('${j['updated_at'] ?? ''}');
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
        'fontFamily': font.name,
        'bold': boldText,
        'spacing': textSpacing,
        'density': density.name,
        'bigTargets': bigTargets,
        'focus': strongFocus,
        'haptics': haptics,
        'grayscale': grayscale,
        'bubble': bubble,
        'phoneBubble': phoneBubble,
        'updated_at': updatedAt?.toIso8601String(),
        'lang': language,
      }),
    );
  }

  void update(void Function(DisplayPrefs p) change) {
    change(this);
    updatedAt = DateTime.now().toUtc();
    _save();
    onUserChange?.call(this);
  }

  /// Réglages au format du compte (les mêmes clés que le site, 0054).
  Map<String, Object?> toAccount() => {
    'v': 1,
    'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    'prefs': {
      'theme': theme.name,
      // Le site s'arrête à « xlarge » : les tailles plus grandes restent sur l'appareil.
      'fontScale': fontScale.index > FontScale.xlarge.index
          ? 'xlarge'
          : fontScale.name,
      'highContrast': highContrast,
      'reducedMotion': reducedMotion,
      'dataSaver': dataSaver,
      'textSpacing': textSpacing,
      'readableFont': font == FontChoice.readable,
      'systemFont': font == FontChoice.device,
      'underlineLinks': underlineLinks,
      'strongFocus': strongFocus,
      'haptics': haptics,
      'emergencyBubble': bubble,
    },
  };

  /// Applique les réglages du compte s'ils sont plus récents que ceux de l'appareil.
  bool mergeAccount(Object? raw) {
    if (raw is! Map || raw['v'] != 1 || raw['prefs'] is! Map) return false;
    final at = DateTime.tryParse('${raw['updated_at'] ?? ''}');
    if (at == null || (updatedAt != null && !at.isAfter(updatedAt!))) {
      return false;
    }
    final p = raw['prefs'] as Map;
    T pick<T extends Enum>(List<T> all, Object? v, T current) =>
        all.firstWhere((e) => e.name == v, orElse: () => current);
    theme = pick(ThemePref.values, p['theme'], theme);
    final fs = pick(FontScale.values, p['fontScale'], fontScale);
    // Une taille plus grande choisie sur l'appareil n'est pas réduite par le compte.
    if (!(fontScale.index > FontScale.xlarge.index && fs == FontScale.xlarge)) {
      fontScale = fs;
    }
    bool b(String k, bool cur) => p[k] is bool ? p[k] as bool : cur;
    highContrast = b('highContrast', highContrast);
    reducedMotion = b('reducedMotion', reducedMotion);
    dataSaver = b('dataSaver', dataSaver);
    textSpacing = b('textSpacing', textSpacing);
    underlineLinks = b('underlineLinks', underlineLinks);
    strongFocus = b('strongFocus', strongFocus);
    haptics = b('haptics', haptics);
    bubble = b('emergencyBubble', bubble);
    if (p['readableFont'] == true) {
      font = FontChoice.readable;
    } else if (p['systemFont'] == true) {
      font = FontChoice.device;
    } else if (p.containsKey('readableFont') || p.containsKey('systemFont')) {
      font = FontChoice.brand;
    }
    updatedAt = at;
    _save();
    return true;
  }

  void reset() => update((p) {
    p.theme = ThemePref.system;
    p.fontScale = FontScale.normal;
    p.highContrast = false;
    p.reducedMotion = false;
    p.dataSaver = false;
    p.underlineLinks = false;
    p.font = FontChoice.brand;
    p.boldText = false;
    p.textSpacing = false;
    p.density = Density.normal;
    p.bigTargets = false;
    p.strongFocus = false;
    p.haptics = true;
    p.grayscale = false;
    p.bubble = true;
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
