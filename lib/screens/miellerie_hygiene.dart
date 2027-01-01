// Miellerie, hygiène : nettoyages à cocher, et leur liste écrite par l'administrateur. Le poste
// refuse l'extraction, le transvasement et la mise en pot tant qu'un nettoyage est à faire.
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'miellerie_forms.dart';
import 'miellerie_photos.dart';

/// Nettoyages de l'atelier, ou null si le poste est trop ancien pour les connaître.
Future<List<Map<String, dynamic>>?> loadCleaning() async {
  try {
    final list = (await poste.get('/v1/nettoyages'))['nettoyages'];
    return list == null ? null : jsonList(list);
  } on PosteRefused catch (e) {
    if (e.status == 404) return null;
    rethrow;
  }
}

/// Rappel sur l'accueil : rien si tout est propre.
class CleaningNotice extends StatelessWidget {
  const CleaningNotice(this.tasks, {super.key});
  final List<Map<String, dynamic>> tasks;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final due = [for (final t in tasks) if (t['a_faire'] == true) '${t['nom']}'];
    if (tasks.isNotEmpty && due.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('mi-clean-notice'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: toneColor(context, Tone.warn), borderRadius: BorderRadius.circular(12)),
      child: Text(tasks.isEmpty ? s.t('mi_cleanNone') : s.t('mi_cleanDue', {'what': due.join(', ')})),
    );
  }
}

String _every(S s, Object? hours) =>
    const [12, 168, 720].contains(hours) ? s.t('mi_every_$hours') : s.t('mi_everyHours', {'n': '$hours'});

class HygienePage extends StatefulWidget {
  const HygienePage({super.key});
  @override
  State<HygienePage> createState() => _HygienePageState();
}

class _HygienePageState extends State<HygienePage> {
  List<Map<String, dynamic>>? _tasks;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final tasks = await loadCleaning();
      if (mounted) {
        setState(() {
          _tasks = tasks ?? const [];
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<bool> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!await work() || !mounted) return;
      Haptics.success(context);
      await _load();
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

  Future<void> _tick(Map<String, dynamic> task) => _run(() async {
        String? image;
        if (task['avec_photo'] == true) {
          final bytes = await pickPostePhoto(context);
          if (bytes == null) return false;
          image = base64Encode(bytes);
        }
        await poste.ask('/v1/nettoyages/fait', {'nettoyage': task['id'], 'image': ?image});
        return true;
      });

  Future<void> _add() => _run(() async {
        final task = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _NewTask());
        if (task == null || !mounted) return false;
        await poste.act('/v1/nettoyages/ajout', task);
        return true;
      });

  Future<void> _remove(Map<String, dynamic> task) => _run(() async {
        final s = S.of(context);
        final sure = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(s.t('mi_cleanRemove')),
            content: Text(s.t('mi_cleanRemoveText', {'name': '${task['nom']}'})),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
              FilledButton(key: const Key('mi-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('mi_cleanRemove'))),
            ],
          ),
        );
        if (sure != true || !mounted) return false;
        await poste.act('/v1/nettoyages/retrait', {'nettoyage': task['id']});
        return true;
      });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final admin = poste.role == 'administrateur';
    final tasks = _tasks;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_a_clean'))),
      body: tasks == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : EmptyState(posteError(context, _error!)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (tasks.isEmpty) CleaningNotice(tasks),
                for (final c in tasks)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Expanded(child: Text('${c['nom']}', style: t.titleMedium)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: toneColor(context, c['a_faire'] == true ? Tone.warn : Tone.ok),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(s.t(c['a_faire'] == true ? 'mi_cleanTodo' : 'mi_cleanOk'), style: t.labelSmall),
                            ),
                          ]),
                          const SizedBox(height: 4),
                          Text(_every(s, c['validite_h'])),
                          Text(c['fait_au'] == null
                              ? s.t('mi_cleanNever')
                              : s.t('mi_cleanLast', {
                                  'name': '${c['fait_par']}',
                                  'date': dateTime(context, DateTime.fromMillisecondsSinceEpoch(asInt(c['fait_au']) * 1000)),
                                })),
                          const SizedBox(height: 8),
                          if (admin)
                            OutlinedButton(
                              key: Key('mi-clean-remove-${c['id']}'),
                              onPressed: _busy || poste.pending != null ? null : () => _remove(c),
                              child: Text(s.t('mi_cleanRemove')),
                            )
                          else
                            FilledButton.icon(
                              key: Key('mi-clean-${c['id']}'),
                              onPressed: _busy ? null : () => _tick(c),
                              icon: Icon(c['avec_photo'] == true ? Icons.add_a_photo_outlined : Icons.check),
                              label: Text(s.t('mi_cleanTick')),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (admin) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('mi-clean-add'),
                    onPressed: _busy || poste.pending != null ? null : _add,
                    icon: const Icon(Icons.add),
                    label: Text(s.t('mi_cleanAdd')),
                  ),
                ],
              ],
            ),
    );
  }
}

class _NewTask extends StatefulWidget {
  const _NewTask();
  @override
  State<_NewTask> createState() => _NewTaskState();
}

class _NewTaskState extends State<_NewTask> {
  final _name = TextEditingController();
  int _hours = 12;
  bool _photo = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final name = _name.text.trim();
    return AlertDialog(
      scrollable: true,
      title: Text(s.t('mi_cleanAdd')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('mi-clean-name'),
            controller: _name,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: s.t('mi_cleanWhat')),
            onChanged: (_) => setState(() {}),
          ),
          DropdownButtonFormField<int>(
            key: const Key('mi-clean-every'),
            initialValue: _hours,
            decoration: InputDecoration(labelText: s.t('mi_cleanEvery')),
            items: [for (final h in const [12, 168, 720]) DropdownMenuItem(value: h, child: Text(s.t('mi_every_$h')))],
            onChanged: (v) => setState(() => _hours = v!),
          ),
          SwitchListTile(
            key: const Key('mi-clean-photo'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('mi_cleanPhoto')),
            value: _photo,
            onChanged: (v) => setState(() => _photo = v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('mi-clean-save'),
          onPressed: name.isEmpty ? null : () => Navigator.pop(context, {'nom': name, 'validite_h': _hours, 'avec_photo': _photo}),
          child: Text(s.t('mi_save')),
        ),
      ],
    );
  }
}
