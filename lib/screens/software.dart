// Logiciels installés sur place (serveur 0248, propriétaire 01/01/2027) : même page que /admin/logiciels du site.
//  • softwareMine : les logiciels ouverts à la personne ; softwareTicket : billet à usage unique pour un fichier ;
//  • sur un ordinateur, le fichier est enregistré dans le dossier choisi, son empreinte SHA-256 est vérifiée, puis il
//    s'ouvre (Windows) ou s'installe par une commande à copier (Ubuntu) ; un fichier différent est effacé ;
//  • le système de l'appareil choisit le fichier, et la version déjà installée est lue (core/installed_software.dart) :
//    la page propose alors la mise à jour, ou dit que tout est à jour ;
//  • sur un téléphone ou une tablette : la mise à jour de l'application elle-même ; le logiciel va sur l'ordinateur ;
//  • administrateur : softwareAdmin et softwareAccessSet (qui peut télécharger quoi, derniers téléchargements).
// Les droits sont décidés par le serveur, encore une fois au moment où le fichier part.
import 'dart:async';
import 'dart:io' show File;

import 'package:crypto/crypto.dart' as crypto;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../core/installed_software.dart';
import '../core/json.dart';
import '../core/updates.dart' show downloadPlatform;
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart' show SectionTitle;
import '../ui/update_banner.dart' show UpdateTile;
import 'staff_security_center.dart' show SoftwareActivationsSection;

const kSoftware = ['production', 'ruchers', 'rh', 'comptabilite'];

/// Nom de fichier sans chemin ni signe spécial (le nom vient du serveur).
String safeFileName(String name) => name.split(RegExp(r'[/\\]')).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

/// Télécharge puis vérifie l'empreinte ; rend le chemin, ou null si le fichier ne correspond pas (il est effacé).
Future<String?> downloadVerified(Api api, Uri url, String path, String? sha256, {void Function(double?)? onProgress}) async {
  final file = File(path);
  var good = false;
  try {
    await api.download(url, path, onProgress: (got, total) => onProgress?.call(total == null || total <= 0 ? null : got / total));
    final digest = await crypto.sha256.bind(file.openRead()).first;
    good = sha256 != null && digest.toString() == sha256.toLowerCase();
    return good ? path : null;
  } finally {
    if (!good && file.existsSync()) file.deleteSync();
  }
}

Future<String?> _pickFolder() => FilePicker.pickDirectory().then((u) => u?.toFilePath());
Future<bool> _openFile(String path) => launchUrl(Uri.file(path));

class SoftwareScreen extends StatefulWidget {
  const SoftwareScreen({super.key, this.code = '', this.platform, this.pickFolder = _pickFolder, this.openFile = _openFile, this.installed = installedSoftware});

  /// Code d'un ordinateur à accepter, lu dans son QR.
  final String code;

  /// Système de l'appareil (remplaçable en essai).
  final String? platform;
  final Future<String?> Function() pickFolder;
  final Future<bool> Function(String path) openFile;
  final Future<String?> Function(String software, String? platform) installed;
  @override
  State<SoftwareScreen> createState() => _SoftwareScreenState();
}

class _SoftwareScreenState extends State<SoftwareScreen> {
  late final String? _platform = widget.platform ?? downloadPlatform();
  Map<String, dynamic>? _d, _admin;
  Object? _error;
  bool _started = false;
  int? _busy;
  double? _progress;
  String? _access;
  final _done = <int, String>{};
  final _installed = <String, String>{};

  bool get _computer => _platform == 'windows' || _platform == 'linux';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final d = jsonMap(await api.fn('softwareMine'));
      if (_computer) {
        for (final x in jsonList(d['software'])) {
          final v = await widget.installed('${x['key']}', _platform);
          v == null ? _installed.remove('${x['key']}') : _installed['${x['key']}'] = v;
        }
      }
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    await _loadAdmin();
  }

  /// Réservé à l'administrateur : le serveur refuse les autres, la partie reste alors cachée.
  Future<void> _loadAdmin() async {
    try {
      final a = jsonMap(await AppScope.of(context).api.fn('softwareAdmin'));
      if (mounted) setState(() => _admin = a['ready'] == true ? a : null);
    } catch (e) {
      if (e is! ApiError || e.status != 403) _say('lgs_loadError');
    }
  }

  void _say(String key) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t(key))));
  }

  Future<void> _download(String software, Map<String, dynamic> f) async {
    final api = AppScope.of(context).api;
    final id = asInt(f['id']);
    final folder = await widget.pickFolder();
    if (folder == null || !mounted) return;
    setState(() => (_busy = id, _progress = null));
    try {
      final t = jsonMap(await api.fn('softwareTicket', {'software': software, 'fileId': id}));
      final sep = _platform == 'windows' ? r'\' : '/';
      final path = await downloadVerified(
        api,
        api.absolute('${t['url']}'),
        '$folder$sep${safeFileName('${f['name']}')}',
        f['sha256'] as String?,
        onProgress: (p) {
          if (mounted && (p == null || (p - (_progress ?? 0)).abs() >= 0.01)) setState(() => _progress = p);
        },
      );
      if (path == null) {
        _say('lgs_badFile');
      } else if (mounted) {
        setState(() => _done[id] = path);
      }
    } catch (_) {
      _say('lgs_downloadError');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _open(String path) async {
    var ok = false;
    try {
      ok = await widget.openFile(path);
    } catch (_) {}
    if (!ok) _say('lgs_openError');
  }

  Future<void> _setAccess(String user, String software, bool allowed) async {
    setState(() => _access = '$user:$software');
    try {
      await AppScope.of(context).api.fn('softwareAccessSet', {'userId': user, 'software': software, 'allowed': allowed});
      _say(allowed ? 'lgs_granted' : 'lgs_revoked');
      if (mounted) await _loadAdmin();
    } catch (_) {
      _say('lgs_saveError');
    } finally {
      if (mounted) setState(() => _access = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final small = Theme.of(context).textTheme.bodySmall;
    final list = jsonList(d?['software']);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('lgs_title'))),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(errorText(context, _error!))))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
                    Text(s.t('lgs_intro'), style: small),
                    const SizedBox(height: 8),
                    if (d['ready'] != true)
                      EmptyState(s.t('lgs_notOpen'), icon: Icons.install_desktop)
                    else if (list.isEmpty)
                      EmptyState(s.t('lgs_none'), icon: Icons.install_desktop)
                    else ...[
                      if (!_computer)
                        ...[
                          const Card(child: UpdateTile()),
                          Card(child: ListTile(leading: const Icon(Icons.computer), title: Text(s.t('lgs_useComputer')))),
                        ],
                      for (final x in list) _card(x, d['connected'] == true),
                    ],
                    SoftwareActivationsSection(key: ValueKey(_admin != null), admin: _admin != null, code: widget.code),
                    if (_admin != null) ..._adminPart(_admin!),
                  ]),
                ),
    );
  }

  Widget _card(Map<String, dynamic> x, bool connected) {
    final s = S.of(context);
    final theme = Theme.of(context).textTheme;
    final key = '${x['key']}';
    final r = jsonMap(x['release']);
    final all = jsonList(r['files']);
    final files = [for (final f in all) if (f['platform'] == _platform) f];
    final main = [for (final f in files) if (f['kind'] == 'simple') f];
    final others = [for (final f in files) if (f['kind'] != 'simple') f];
    final have = _installed[key];
    final newer = have != null && isNewer('${r['version']}', have);
    return Card(
      key: Key('lgs-$key'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('lgs_name_$key'), style: theme.titleMedium),
          Text(s.t('lgs_about_$key'), style: theme.bodySmall),
          const SizedBox(height: 6),
          if (all.isEmpty)
            Text(s.t(x['error'] == true
                ? 'lgs_unreadable'
                : key == 'production' && !connected
                    ? 'lgs_notConnected'
                    : 'lgs_soon'))
          else ...[
            Text([
              s.t('lgs_version', {'v': '${r['version']}'}),
              dateTime(context, DateTime.tryParse('${r['published_at']}')?.toLocal(), time: false),
            ].where((t) => t.isNotEmpty).join(' · ')),
            if (r['trial'] == true) Text(s.t('lgs_trial'), style: theme.bodySmall),
            if (_computer && files.isEmpty) Text(s.t('lgs_noFile')),
            if (have != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  s.t(newer ? 'lgs_haveOld' : 'lgs_haveLast', {'v': have}),
                  key: Key('lgs-have-$key'),
                  style: theme.titleSmall,
                ),
              ),
            if (_computer && (have == null || newer))
              for (final f in main) _file(key, f, update: newer ? '${r['version']}' : null),
            if (newer) Text(s.t('lgs_updateKeeps'), style: theme.bodySmall),
            if (_computer && others.isNotEmpty)
              ExpansionTile(
                key: Key('lgs-others-$key'),
                tilePadding: EdgeInsets.zero,
                title: Text(s.t('lgs_others')),
                children: [for (final f in others) _file(key, f)],
              ),
          ],
        ]),
      ),
    );
  }

  Widget _file(String software, Map<String, dynamic> f, {String? update}) {
    final s = S.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final id = asInt(f['id']);
    final path = _done[id];
    final command = 'sudo apt install "$path"';
    final mb = (asInt(f['size']) / 1000000).toStringAsFixed(1).replaceAll('.', s.lang == 'fr' ? ',' : '.');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_platform == 'windows') Text(s.t('lgs_kind_${f['kind']}'), style: small),
        if (path == null)
          FilledButton.icon(
            key: Key('lgs-get-$id'),
            onPressed: _busy != null ? null : () => _download(software, f),
            icon: const Icon(Icons.download),
            label: Text(update == null ? s.t('lgs_download', {'size': mb}) : s.t('lgs_update', {'v': update, 'size': mb})),
          ),
        if (_busy == id) Padding(padding: const EdgeInsets.only(top: 6), child: LinearProgressIndicator(value: _progress)),
        if (path != null) ...[
          Text(s.t('lgs_saved', {'path': path})),
          if (_platform == 'windows') ...[
            Text(s.t('lgs_windowsHelp'), style: small),
            FilledButton(key: Key('lgs-open-$id'), onPressed: () => _open(path), child: Text(s.t('lgs_open'))),
          ] else ...[
            Text(s.t('lgs_ubuntuHelp'), style: small),
            SelectableText(command, style: const TextStyle(fontFamily: 'monospace')),
            OutlinedButton.icon(
              key: Key('lgs-copy-$id'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: command));
                _say('lgs_copied');
              },
              icon: const Icon(Icons.copy),
              label: Text(s.t('lgs_copy')),
            ),
          ],
        ],
      ]),
    );
  }

  List<Widget> _adminPart(Map<String, dynamic> a) {
    final s = S.of(context);
    final theme = Theme.of(context).textTheme;
    final people = jsonList(a['people']);
    final log = jsonList(a['downloads']);
    String name(Map<String, dynamic> p) => '${p['name'] ?? ''}'.isEmpty ? s.t('lgs_unnamed') : '${p['name']}';
    return [
      SectionTitle(s.t('lgs_access')),
      Text(s.t('lgs_accessIntro'), style: theme.bodySmall),
      if (people.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(s.t('lgs_noStaff'))),
      for (final p in people)
        Card(
          key: Key('lgs-p-${p['id']}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(name(p), style: theme.titleSmall),
              Text([for (final r in (p['roles'] as List? ?? const [])) s.has('role_$r') ? s.t('role_$r') : '$r'].join(', '), style: theme.bodySmall),
              for (final k in kSoftware)
                SwitchListTile(
                  key: Key('lgs-a-${p['id']}-$k'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('lgs_name_$k')),
                  value: (p['software'] as List? ?? const []).contains(k),
                  onChanged: _access != null ? null : (v) => _setAccess('${p['id']}', k, v),
                ),
            ]),
          ),
        ),
      SectionTitle(s.t('lgs_log')),
      if (log.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(s.t('lgs_logEmpty'))),
      for (final x in log)
        ListTile(
          dense: true,
          title: Text(name(x)),
          subtitle: Text([
            '${s.t('lgs_name_${x['software']}')} ${x['version']}',
            dateTime(context, DateTime.tryParse('${x['at']}')?.toLocal()),
          ].join(' · ')),
        ),
    ];
  }
}
