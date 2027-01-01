// Miellerie, administrateur : donner un code à une personne, relier ou retirer un appareil. Les
// personnes et leurs rôles viennent de la plateforme ; ici on ne les crée pas.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/qr_view.dart';
import '../ui/reason_dialog.dart';
import 'miellerie_forms.dart';

class TeamPage extends StatefulWidget {
  const TeamPage({super.key});
  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  List<Map<String, dynamic>>? _people, _devices;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final people = jsonList((await poste.get('/v1/equipe'))['equipe']);
      final devices = jsonList((await poste.get('/v1/tablettes'))['tablettes']);
      if (mounted) {
        setState(() {
          _people = people;
          _devices = devices;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
      // Réponse perdue : l'accueil propose le renvoi.
      if (poste.pending != null) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _show(String title, Widget content) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          key: const Key('mi-invite'),
          scrollable: true,
          title: Text(title),
          content: content,
          actions: [FilledButton(key: const Key('mi-ok'), onPressed: () => Navigator.pop(c), child: Text(S.of(c).t('close')))],
        ),
      );

  Future<void> _giveCode(Map<String, dynamic> person) => _run(() async {
        final s = S.of(context);
        final code = '${(await poste.ask('/v1/invitations/personne', {'personne': person['id']}))['code']}';
        if (!mounted) return;
        await _show(
          s.t('mi_giveCodeFor', {'name': '${person['nom']}'}),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(code, style: Theme.of(context).textTheme.displaySmall, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Text(s.t('mi_giveCodeHelp')),
            ],
          ),
        );
        await _load();
      });

  Future<void> _addDevice() => _run(() async {
        final s = S.of(context);
        final name = await showDialog<String>(
          context: context,
          builder: (_) => ReasonDialog(title: s.t('mi_addDevice'), label: s.t('mi_deviceName'), keyPrefix: 'mi'),
        );
        if (name == null || name.isEmpty || !mounted) return;
        final r = await poste.ask('/v1/invitations/tablette', {'nom': name, 'atelier': poste.me!['atelier']});
        if (!mounted) return;
        await _show(
          name,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrView(poste.invitation('${r['code']}'), size: 260),
              const SizedBox(height: 12),
              Text(s.t('mi_deviceQrHelp')),
            ],
          ),
        );
        await _load();
      });

  Future<void> _removeDevice(Map<String, dynamic> device) => _run(() async {
        final s = S.of(context);
        final sure = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(s.t('mi_removeDevice')),
            content: Text(s.t('mi_removeDeviceText', {'name': '${device['nom']}'})),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
              FilledButton(key: const Key('mi-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('mi_removeDevice'))),
            ],
          ),
        );
        if (sure != true || !mounted) return;
        await poste.act('/v1/tablettes/retrait', {'tablette': device['id']});
        await _load();
      });

  /// Coupe ou rend l'accès d'une personne, même sans Internet.
  Future<void> _cut(Map<String, dynamic> person, {required bool cut}) => _run(() async {
        final s = S.of(context);
        if (cut) {
          final sure = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(s.t('mi_cutAccess')),
              content: Text(s.t('mi_cutAccessText', {'name': '${person['nom']}'})),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
                FilledButton(key: const Key('mi-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('mi_cutAccess'))),
              ],
            ),
          );
          if (sure != true || !mounted) return;
        }
        await poste.ask(cut ? '/v1/equipe/coupure' : '/v1/equipe/retour', {'personne': person['id']});
        await _load();
      });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final people = _people, devices = _devices;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_a_team'))),
      body: people == null || devices == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : EmptyState(posteError(context, _error!)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.t('mi_people'), style: t.titleLarge),
                if (people.isEmpty) EmptyState(s.t('mi_noPeople')),
                for (final p in people)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${p['nom']}'),
                    subtitle: Text(s.t(
                      p['coupe'] == true
                          ? 'mi_accessCut'
                          : p['code_choisi'] == true
                              ? 'mi_codeChosen'
                              : 'mi_codeMissing',
                      {'role': s.t('mi_role_${p['role']}')},
                    )),
                    trailing: p['coupe'] == true
                        ? OutlinedButton(
                            key: Key('mi-restore-${p['id']}'),
                            onPressed: _busy ? null : () => _cut(p, cut: false),
                            child: Text(s.t('mi_restoreAccess')),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton(
                                key: Key('mi-give-${p['id']}'),
                                onPressed: _busy ? null : () => _giveCode(p),
                                child: Text(s.t('mi_giveCode')),
                              ),
                              // Absent avec un poste plus ancien, qui ne dit rien de `coupe`.
                              if (p['coupe'] == false && p['id'] != poste.me?['id'])
                                IconButton(
                                  key: Key('mi-cut-${p['id']}'),
                                  tooltip: s.t('mi_cutAccess'),
                                  icon: const Icon(Icons.person_off_outlined),
                                  onPressed: _busy ? null : () => _cut(p, cut: true),
                                ),
                            ],
                          ),
                  ),
                const SizedBox(height: 20),
                Text(s.t('mi_devices'), style: t.titleLarge),
                for (final d in devices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.tablet_android_outlined),
                    title: Text('${d['nom']}'),
                    trailing: IconButton(
                      key: Key('mi-remove-${d['id']}'),
                      tooltip: s.t('mi_removeDevice'),
                      icon: const Icon(Icons.link_off),
                      onPressed: _busy ? null : () => _removeDevice(d),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('mi-add-device'),
                  onPressed: _busy ? null : _addDevice,
                  icon: const Icon(Icons.qr_code),
                  label: Text(s.t('mi_addDevice')),
                ),
              ],
            ),
    );
  }
}
