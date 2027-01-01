// Version d'un logiciel CORABEILLE vraiment installé sur cet ordinateur (propriétaire, 01/01/2027 : « si déjà installé, il
// lui propose la mise à jour »). Windows : clé écrite par l'installateur ; Ubuntu : registre des paquets. Lecture seule.
import 'dart:io' show Process, ProcessResult;

typedef CommandRunner = Future<ProcessResult> Function(String command, List<String> args);

Future<ProcessResult> _run(String command, List<String> args) =>
    Process.run(command, args).timeout(const Duration(seconds: 5));

const _packages = {'production': 'corabeille-production'};
const _registryKeys = {'production': r'HKLM\Software\CORABEILLE\Production'};
final _number = RegExp(r'\d+\.\d+\.\d+');

/// « 0.2.0 », ou null si le logiciel n'est pas installé ou si l'appareil ne permet pas de le savoir.
Future<String?> installedSoftware(String software, String? platform, {CommandRunner run = _run}) async {
  try {
    final ProcessResult r;
    if (platform == 'windows' && _registryKeys.containsKey(software)) {
      r = await run('reg', ['query', _registryKeys[software]!, '/v', 'Version', '/reg:64']);
    } else if (platform == 'linux' && _packages.containsKey(software)) {
      r = await run('dpkg-query', ['-W', r'-f=${Status} ${Version}', _packages[software]!]);
      if (!'${r.stdout}'.startsWith('install ok installed')) return null;
    } else {
      return null;
    }
    return r.exitCode == 0 ? _number.firstMatch('${r.stdout}')?.group(0) : null;
  } catch (_) {
    return null;
  }
}
