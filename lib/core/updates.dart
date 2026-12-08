// Mises à jour de l'application (propriétaire, 04/12/2026 : « bouton mise à jour dès qu'une
// nouvelle version est sortie »). Vérifie la dernière version publiée sur corabeille.com à
// l'ouverture, au retour dans l'application et toutes les 6 heures ; un bandeau propose alors
// « Mettre à jour », qui télécharge le fichier officiel signé. iPhone et iPad : par l'App Store.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';

const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.14.0',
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
  }) : platform = platform ?? downloadPlatform(),
       _open = opener ?? _openExternal;

  final Api api;
  final String current;
  final String? platform;
  final LinkOpener _open;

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
      onResume: () => unawaited(check().catchError((_) => false)),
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

  /// Télécharge le fichier officiel de la nouvelle version (navigateur du système).
  Future<bool> install() async {
    final url = available?.files[platform];
    if (url == null || url.isEmpty) return false;
    return _open(api.absolute(url));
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
