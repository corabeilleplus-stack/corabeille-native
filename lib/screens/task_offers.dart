// Tâche proposée avec un accès temporaire : textes à lire, accord explicite, réponse. Le serveur
// enregistre la version des textes et ouvre ou non le rôle.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/remote.dart';

class TaskOffers extends StatefulWidget {
  const TaskOffers({super.key, this.onAccepted});

  /// Le rôle vient de changer : l'écran qui contient le bloc doit relire le compte.
  final VoidCallback? onAccepted;
  @override
  State<TaskOffers> createState() => _TaskOffersState();
}

class _TaskOffersState extends State<TaskOffers> {
  final _agreed = <String>{};

  String _role(S s, Object? r) => s.has('role_$r') ? s.t('role_$r') : '$r';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(jsonMap(await api.fn('staffMyStatus'))['offers']),
      builder: (context, offers, reload) {
        Future<void> respond(Map<String, dynamic> o, bool yes) async {
          final ok = await runAction(
            context,
            (api) => api.fn('taskAccessRespond', {
              'grant_id': '${o['id']}',
              'decision': yes ? 'accept' : 'decline',
              'charter_ids': yes ? [for (final c in jsonList(o['charters'])) '${c['id']}'] : const <String>[],
            }),
            done: s.t(yes ? 'tof_accepted' : 'tof_declined'),
          );
          if (!ok) return;
          await reload();
          if (yes) widget.onAccepted?.call();
        }

        return [
          for (final o in offers)
            if (o['status'] == 'active')
              Card(
                child: ListTile(
                  leading: const Icon(Icons.key_outlined),
                  title: Text(s.t('tof_active', {
                    'r': _role(s, o['role']),
                    't': '${o['task_title'] ?? ''}',
                    'd': dateTime(context, DateTime.tryParse('${o['ends_at'] ?? ''}')),
                  })),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(s.t('tof_title'), style: Theme.of(context).textTheme.titleMedium),
                      Text('${o['task_title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      if ('${o['task_description'] ?? ''}'.isNotEmpty) Text('${o['task_description']}'),
                      const SizedBox(height: 6),
                      Text(s.t('tof_intro', {
                        'r': _role(s, o['role']),
                        'd': dateTime(context, DateTime.tryParse('${o['ends_at'] ?? ''}')),
                      })),
                      Text(s.t('tof_note'), style: Theme.of(context).textTheme.bodySmall),
                      for (final c in jsonList(o['charters']))
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text('${c['title'] ?? ''}'),
                          subtitle: Text(s.t('tof_version', {'n': '${c['version'] ?? 1}'})),
                          children: [Text('${c['body'] ?? ''}')],
                        ),
                      CheckboxListTile(
                        key: Key('tof-agree-${o['id']}'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _agreed.contains('${o['id']}'),
                        title: Text(s.t('tof_agree')),
                        onChanged: (v) => setState(() => v == true ? _agreed.add('${o['id']}') : _agreed.remove('${o['id']}')),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionButton(
                            key: Key('tof-yes-${o['id']}'),
                            label: s.t('tof_accept'),
                            style: ActionStyle.filled,
                            onPressed: _agreed.contains('${o['id']}') ? () => respond(o, true) : null,
                          ),
                          ActionButton(
                            key: Key('tof-no-${o['id']}'),
                            label: s.t('tof_decline'),
                            style: ActionStyle.text,
                            onPressed: () => respond(o, false),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ];
      },
    );
  }
}

/// Textes publiés par l'administration, à accepter avant d'ouvrir un écran de travail. Une panne de
/// lecture laisse l'écran ouvert : le serveur garde le contrôle des droits.
class CharterGate extends StatefulWidget {
  const CharterGate({super.key, required this.child});
  final Widget child;

  /// Dernier compte sans texte en attente, pour ne pas relire à chaque écran.
  static String? _clearFor;
  static DateTime? _clearAt;

  @override
  State<CharterGate> createState() => _CharterGateState();
}

class _CharterGateState extends State<CharterGate> {
  List<Map<String, dynamic>> _pending = const [];
  bool _agreed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    final scope = AppScope.of(context);
    final user = scope.auth.userId;
    if (user == null) return;
    final at = CharterGate._clearAt;
    if (CharterGate._clearFor == user && at != null && DateTime.now().difference(at) < const Duration(minutes: 10)) return;
    try {
      final list = [for (final c in jsonList(jsonMap(await scope.api.fn('staffMyStatus'))['pending'])) if (c['id'] != null) c];
      if (list.isEmpty) {
        CharterGate._clearFor = user;
        CharterGate._clearAt = DateTime.now();
      }
      if (mounted) setState(() => _pending = list);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_pending.isEmpty) return widget.child;
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('chg_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.t('chg_intro')),
          for (final c in _pending)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${c['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                    Text(s.t('tof_version', {'n': '${c['version'] ?? 1}'}), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Text('${c['body'] ?? ''}'),
                  ],
                ),
              ),
            ),
          CheckboxListTile(
            key: const Key('chg-agree'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _agreed,
            title: Text(s.t('tof_agree')),
            onChanged: (v) => setState(() => _agreed = v == true),
          ),
          ActionButton(
            key: const Key('chg-ok'),
            label: s.t('chg_ok'),
            style: ActionStyle.filled,
            onPressed: _agreed
                ? () async {
                    final ok = await runAction(
                      context,
                      (api) => api.fn('staffAcceptCharters', {'charter_ids': [for (final c in _pending) '${c['id']}']}),
                    );
                    if (ok) await _load();
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
