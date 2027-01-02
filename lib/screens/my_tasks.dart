// « Mes tâches » dans l'application (propriétaire, 09/12/2026 : chaque profil sans renvoi vers le
// site). Mêmes fonctions que /admin/mes-taches : myTasks (tâches confiées et commandes confiées),
// updateAssignedTask (à faire, en cours, faite ; la base vérifie que la tâche est bien à la
// personne). Une commande confiée s'ouvre dans les commandes de l'application.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/push.dart' show routeForServerUrl;
import '../strings.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../core/live_sync.dart';
import '../ui/dashboard.dart';
import '../theme.dart';
<<<<<<< HEAD
import '../ui/remote.dart';
import 'staff_tasks_admin.dart' show askTaskStatus;
=======
>>>>>>> origin/main

const kTaskStatuses = ['pending', 'in_progress', 'done'];

class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});
  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen>
    with SyncRefresh {
  bool _syncStarted = false;
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _started = false;
  String? _busy;

  /// Droits sur l'avancement : {ready, enabled, admin}. Seule l'administration le change directement.
  Map<String, dynamic> _config = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncStarted) {
      _syncStarted = true;
      listenSync(() => _load(), scopes: {'tasks'});
    }
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final api = AppScope.of(context).api;
      final r = await api.fn('myTasks');
      try {
        _config = jsonMap(await api.fn('taskRequestConfig'));
      } catch (_) {}
      if (mounted) {
        setState(() {
          _items = [for (final x in (r as List? ?? const [])) jsonMap(x)];
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _set(Map<String, dynamic> task, String status) async {
    final s = S.of(context);
    setState(() => _busy = '${task['id']}');
    try {
      await AppScope.of(
        context,
      ).api.fn('updateAssignedTask', {'id': task['id'], 'status': status});
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.t('task_saved'))));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('staffTasks'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (items.isEmpty)
                    EmptyState(s.t('staffTasksEmpty'), icon: Icons.task_alt),
                  AdaptiveCards(children: [for (final x in items) _task(context, x)]),
                ],
              ),
            ),
    );
  }

  List<Widget> _request(BuildContext context, Map<String, dynamic> x) {
    final s = S.of(context);
    final asked = x['requested_status'];
    return [
      Text(s.t('task_st_${x['status']}'), style: const TextStyle(fontWeight: FontWeight.w600)),
      if (asked != null)
        Text(s.t('dt_askPending', {'s': s.t('task_st_$asked')}))
      else if (_config['enabled'] == true)
        ActionButton(
          key: Key('task-ask-${x['id']}'),
          label: s.t('dt_ask'),
          onPressed: () async {
            if (await askTaskStatus(context, x)) await _load();
          },
        )
      else
        Text(s.t('dt_readOnly'), style: Theme.of(context).textTheme.bodySmall),
    ];
  }

  Widget _task(BuildContext context, Map<String, dynamic> x) {
    final s = S.of(context);
    final id = '${x['id']}';
    final order = id.startsWith('order:');
    final urgent = x['priority'] == 'high' || x['priority'] == 'urgent';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  urgent ? Icons.priority_high : Icons.task_alt,
                  color: urgent ? Status.danger(context) : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${x['title'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            if (x['due_date'] != null)
              Text(
                s.t('dueOn', {
                  'date': dateTime(
                    context,
                    DateTime.tryParse('${x['due_date']}'),
                    time: false,
                  ),
                }),
              ),
            if ('${x['description'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${x['description']}'),
              ),
            if ('${x['notes'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${x['notes']}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            if (order)
              FilledButton.icon(
                key: Key('task-open-$id'),
                onPressed: () => context.push(
                  routeForServerUrl('${x['url'] ?? '/admin/commandes'}'),
                ),
                icon: const Icon(Icons.receipt_long),
                label: Text(s.t('task_openOrder')),
              )
            else if (_config['admin'] == false)
              ..._request(context, x)
            else
              Wrap(
                spacing: 6,
                children: [
                  for (final st in kTaskStatuses)
                    ChoiceChip(
                      key: Key('task-$id-$st'),
                      label: Text(s.t('task_st_$st')),
                      selected: x['status'] == st,
                      onSelected: _busy != null || x['status'] == st
                          ? null
                          : (_) => _set(x, st),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
