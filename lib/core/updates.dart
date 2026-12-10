// Mises à jour de l'application (propriétaire, 04/12/2026 : « bouton mise à jour dès qu'une
// nouvelle version est sortie »). Vérifie la dernière version publiée sur corabeille.com à
// l'ouverture, au retour dans l'application et toutes les 6 heures ; un bandeau propose alors
// « Mettre à jour ». Android (08/12/2026 : « mise à jour directement dans l'application ») : le
// fichier officiel est téléchargé DANS l'application, son empreinte SHA-256 est vérifiée avec
// celle publiée, puis l'installateur d'Android s'ouvre (Android demande toujours de confirmer :
// une application installée hors Play Store ne peut pas s'installer en cachette). Une
// notification signale chaque nouvelle version. Ordinateurs : téléchargement par le navigateur.
// iPhone et iPad : par l'App Store.
import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';

/// Installateur d'Android (MainActivity.kt, canal « corabeille/maj »), remplaçable en essai.
abstract class ApkInstaller {
  Future<String> folder();
  Future<bool> allowed();
  Future<void> openSetting();
  Future<void> install(String path);
}

class ChannelApkInstaller implements ApkInstaller {
  static const _c = MethodChannel('corabeille/maj');
  @override
  Future<String> folder() async => (await _c.invokeMethod<String>('dossier'))!;
  @override
  Future<bool> allowed() async => await _c.invokeMethod<bool>('autorise') ?? false;
  @override
  Future<void> openSetting() => _c.invokeMethod('reglage');
  @override
  Future<void> install(String path) =>
      _c.invokeMethod('installer', {'chemin': path});
}

/// Étapes de la mise à jour dans l'application (Android).
enum UpdatePhase { idle, downloading, verifying, needPermission, ready, failed }

const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.65.0',
);

/// Plateforme de téléchargement de l'appareil (mêmes noms que /api/application).
String? downloadPlatform() {
  try {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
  } catch (_) {}
  return null;
}

typedef LinkOpener = Future<bool> Function(Uri uri);

Future<bool> _openExternal(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

class Updates extends ChangeNotifier {
  Updates(
    this.api, {
    this.current = kAppVersion,
    String? platform,
    LinkOpener? opener,
    ApkInstaller? installer,
  }) : platform = platform ?? downloadPlatform(),
       _open = opener ?? _openExternal,
       _installer = installer ?? ChannelApkInstaller();

  final Api api;
  final String current;
  final String? platform;
  final LinkOpener _open;
  final ApkInstaller _installer;

  /// Appelé une fois par nouvelle version trouvée (notification du téléphone).
  void Function(String version)? onNewVersion;
  final _announced = <String>{};

  UpdatePhase phase = UpdatePhase.idle;

  /// Avancement du téléchargement (0 à 1), ou null si inconnu.
  double? progress;
  String? _apk;

  AppRelease? available;
  bool dismissed = false;
  bool checking = false;
  Timer? _timer;
  AppLifecycleListener? _life;

  bool get supported => platform != null;
  bool get showBanner => available != null && !dismissed;

  /// Vérification maintenant, puis toutes les 6 heures et au retour dans l'application.
  void start() {
    unawaited(check().catchError((_) => false));
    _timer = Timer.periodic(
      const Duration(hours: 6),
      (_) => unawaited(check().catchError((_) => false)),
    );
    _life = AppLifecycleListener(
      onResume: () {
        // Retour du réglage « installer des applications » : on reprend l'installation.
        if (phase == UpdatePhase.needPermission) {
          unawaited(install());
          return;
        }
        unawaited(check().catchError((_) => false));
      },
    );
  }

  /// Vrai si une version plus récente existe pour cet appareil. Lève une erreur si le serveur
  /// ne répond pas (pour l'afficher quand la personne a demandé la vérification).
  Future<bool> check() async {
    if (!supported) return false;
    checking = true;
    notifyListeners();
    try {
      final r = await api.latestApp();
      final newer =
          r != null &&
          r.files.containsKey(platform) &&
          isNewer(r.version, current);
      if (newer && r.version != available?.version) dismissed = false;
      available = newer ? r : null;
      if (newer && _announced.add(r.version)) onNewVersion?.call(r.version);
      return newer;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  bool get busy =>
      phase == UpdatePhase.downloading || phase == UpdatePhase.verifying;

  /// Installe la nouvelle version : dans l'application sur Android, sinon par le navigateur.
  Future<bool> install() async {
    final r = available;
    final url = r?.files[platform];
    if (r == null || url == null || url.isEmpty) return false;
    if (platform != 'android') return _open(api.absolute(url));
    if (busy) return true;
    try {
      // Déjà téléchargée et vérifiée : on rouvre l'installateur.
      if (_apk == null || !File(_apk!).existsSync()) {
        final expected = r.sha256['android'];
        final dir = await _installer.folder();
        final path = '$dir/CORABEILLE-${r.version}.apk';
        _set(UpdatePhase.downloading, 0);
        await api.download(
          api.absolute(url),
          path,
          onProgress: (got, total) {
            final p = total == null || total <= 0 ? null : got / total;
            if (p == null || ((progress ?? 0) - p).abs() >= 0.01 || p >= 1) {
              _set(UpdatePhase.downloading, p);
            }
          },
        );
        _set(UpdatePhase.verifying, null);
        final digest = await crypto.sha256.bind(File(path).openRead()).first;
        if (expected == null || digest.toString() != expected) {
          // Fichier abîmé ou différent de celui publié : jamais installé.
          try {
            File(path).deleteSync();
          } catch (_) {}
          _set(UpdatePhase.failed, null);
          return false;
        }
        _apk = path;
      }
      if (!await _installer.allowed()) {
        _set(UpdatePhase.needPermission, null);
        await _installer.openSetting();
        return true;
      }
      _set(UpdatePhase.ready, null);
      await _installer.install(_apk!);
      return true;
    } catch (_) {
      _set(UpdatePhase.failed, null);
      return false;
    }
  }

  void _set(UpdatePhase p, double? value) {
    phase = p;
    progress = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life?.dispose();
    super.dispose();
  }
}

class UpdateScope extends InheritedNotifier<Updates> {
  const UpdateScope({super.key, required Updates updates, required super.child})
    : super(notifier: updates);

  static Updates? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}
