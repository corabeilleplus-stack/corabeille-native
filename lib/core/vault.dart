// Le coffre sécurisé du système est-il utilisable ? Sous Linux, s'il n'y a pas de service de
// secrets (bureau sans trousseau), le module du coffre lève une erreur C++ qui ARRÊTE
// l'application : aucun repli en Dart n'est possible. On vérifie donc d'abord, sur le bus de
// session, que le service org.freedesktop.secrets existe ou peut être lancé.
import 'dart:io';

Future<bool>? _usable;

Future<bool> vaultUsable() => _usable ??= _probe();

Future<bool> _probe() async {
  try {
    if (!Platform.isLinux) return true;
  } catch (_) {
    return true;
  }
  if ((Platform.environment['DBUS_SESSION_BUS_ADDRESS'] ?? '').isEmpty) {
    return false;
  }
  Future<String?> call(String method) async {
    try {
      final r = await Process.run('dbus-send', [
        '--session',
        '--print-reply',
        '--dest=org.freedesktop.DBus',
        '/org/freedesktop/DBus',
        'org.freedesktop.DBus.$method',
      ]).timeout(const Duration(seconds: 3));
      return r.exitCode == 0 ? '${r.stdout}' : null;
    } catch (_) {
      return null;
    }
  }

  final names = await call('ListNames');
  // Pas de bus ou pas d'outil : prudence, pas de coffre.
  if (names == null) {
    return false;
  }
  if (names.contains('"org.freedesktop.secrets"')) return true;
  final activatable = await call('ListActivatableNames');
  return activatable != null &&
      activatable.contains('"org.freedesktop.secrets"');
}
