// Événements (équipe) dans l'application : photos et vidéos de chaque événement, publication.
// evenementsStaffList (tous les événements, brouillons compris) et evenementSave (mise à jour
// partielle : photos, vidéos, is_published) ; médias dans le seau public « media » (usage
// « event » : images, vidéos de 25 Mo au plus). Depuis le 14/12/2026 (lot 1 du plan unifié) :
// création, fiche complète, billetterie, accès, paiement échelonné, QR d'entrée et suppression
// (event_admin.dart).
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/capabilities.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/media_field.dart';
import 'event_admin.dart';
import '../theme.dart';

const kEventRoles = {'admin', 'academic_manager', 'commercial_manager', 'marketing_manager'};

class StaffEventsScreen extends StatefulWidget {
  const StaffEventsScreen({super.key});
  @override
  State<StaffEventsScreen> createState() => _StaffEventsScreenState();
}

class _StaffEventsScreenState extends State<StaffEventsScreen> {
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final r = jsonList(await AppScope.of(context).api.fn('evenementsStaffList', {}));
      if (mounted) setState(() => (_items = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ev_title'))),
      floatingActionButton: items == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('ev-new'),
              onPressed: () async {
                final v = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const EventFormSheet(),
                );
                if (v == null || !context.mounted) return;
                try {
                  await AppScope.of(context).api.fn('evenementSave', {'values': v});
                  await _load();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
                  }
                }
              },
              icon: const Icon(Icons.add),
              label: Text(s.t('ea_new')),
            ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                    children: [
                      if (items.isEmpty) EmptyState(s.t('ev_none'), icon: Icons.event_outlined),
                      if (items.isNotEmpty)
                        ListGroup(
                          children: [
                            for (final e in items)
                              CompactTile(
                                key: Key('ev-${e['id']}'),
                                icon: e['is_published'] == true ? Icons.event_available : Icons.event_note_outlined,
                                title: '${e['titre'] ?? ''}',
                                subtitle: [
                                  dateTime(context, DateTime.tryParse('${e['date_debut'] ?? ''}')),
                                  if ('${e['lieu'] ?? ''}'.isNotEmpty) '${e['lieu']}',
                                  s.t(e['is_published'] == true ? 'ev_published' : 'ev_draft'),
                                  s.t('ev_media', {'p': '${(e['photos'] as List?)?.length ?? 0}', 'v': '${(e['videos'] as List?)?.length ?? 0}'}),
                                ].where((x) => x.isNotEmpty).join(' · '),
                                onTap: () async {
                                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StaffEventScreen(event: e)));
                                  await _load();
                                },
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
    );
  }
}

class StaffEventScreen extends StatefulWidget {
  const StaffEventScreen({super.key, required this.event});
  final Map<String, dynamic> event;
  @override
  State<StaffEventScreen> createState() => _StaffEventScreenState();
}

class _StaffEventScreenState extends State<StaffEventScreen> {
  late Map<String, dynamic> _e = {...widget.event};
  bool _busy = false;

  Future<Object?> _save(Map<String, dynamic> values) async {
    final r = await AppScope.of(context).api.fn('evenementSave', {'id': _e['id'], 'values': values});
    if (mounted) setState(() => _e = {..._e, ...values});
    return r;
  }

  Future<void> _edit() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => EventFormSheet(event: _e),
    );
    if (v == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final done = S.of(context).t('ea_saved');
    try {
      await _save(v);
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  Future<void> _delete() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.t('ea_delete')),
        content: Text(s.t('ea_deleteWarn', {'t': '${_e['titre'] ?? ''}'})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
          FilledButton(
            key: const Key('ev-delete-ok'),
            style: FilledButton.styleFrom(backgroundColor: Status.dangerFill),
            onPressed: () => Navigator.pop(d, true),
            child: Text(s.t('ea_delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('evenementDelete', {'id': _e['id']});
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
        setState(() => _busy = false);
      }
    }
  }

  List<String> _list(String k) => [for (final x in (_e[k] as List?) ?? const []) '$x'];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${_e['titre'] ?? s.t('ev_title')}'),
        actions: [
          IconButton(
            key: const Key('ev-edit'),
            tooltip: s.t('ea_edit'),
            onPressed: _busy ? null : _edit,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ActionGrid(actions: [
            QuickAction(
              id: 'ev-ticketing',
              icon: Icons.confirmation_number_outlined,
              label: s.t('ea_ticketing'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => TicketingScreen(eventId: '${_e['id']}', title: '${_e['titre'] ?? ''}'),
              )),
            ),
            QuickAction(
              id: 'ev-audience',
              icon: Icons.groups_outlined,
              label: s.t('ea_audience'),
              onTap: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => AudienceSheet(eventId: '${_e['id']}'),
              ),
            ),
            QuickAction(
              id: 'ev-schedule',
              icon: Icons.payments_outlined,
              label: s.t('ea_schedule'),
              onTap: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => ScheduleSheet(kind: 'evenement', targetId: '${_e['id']}'),
              ),
            ),
            QuickAction(
              id: 'ev-entry-qr',
              icon: Icons.qr_code_2,
              label: s.t('ea_entry'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => EntrySettingsScreen(eventId: '${_e['id']}'),
              )),
            ),
            if (DeviceCaps.of(context).canScan)
              QuickAction(
                id: 'ev-entry-control',
                icon: Icons.qr_code_scanner,
                label: s.t('ea_entryControl'),
                onTap: () => context.push('/equipe/entrees/${_e['id']}'),
              ),
            QuickAction(
              id: 'ev-delete',
              icon: Icons.delete_outline,
              label: s.t('ea_delete'),
              onTap: _busy ? null : _delete,
            ),
          ]),
          const SizedBox(height: 12),
          SwitchListTile(
            key: const Key('ev-published'),
            contentPadding: EdgeInsets.zero,
            value: _e['is_published'] == true,
            title: Text(s.t('ev_publishedSwitch')),
            onChanged: _busy
                ? null
                : (v) async {
                    final messenger = ScaffoldMessenger.of(context);
                    setState(() => _busy = true);
                    try {
                      await _save({'is_published': v});
                    } catch (e) {
                      if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
          ),
          // Activité de l'événement (0185) : caisse où ses recettes sont comptées. Administration
          // seulement ; le serveur refuse les autres rôles (rien n'est alors affiché).
          EventActivityTile(eventId: '${_e['id']}'),
          const SizedBox(height: 12),
          MediaListEditor(
            keyPrefix: 'ev-photo',
            purpose: 'event',
            title: s.t('ev_photos'),
            items: _list('photos'),
            max: 100,
            save: (next) => _save({'photos': next}),
          ),
          const SizedBox(height: 20),
          MediaListEditor(
            keyPrefix: 'ev-video',
            purpose: 'event',
            title: s.t('ev_videos'),
            items: _list('videos'),
            allowed: const {'video/mp4', 'video/webm'},
            maxBytes: 25 * 1024 * 1024,
            max: 100,
            save: (next) => _save({'videos': next}),
          ),
        ],
      ),
    );
  }
}

/// « Compté dans » : Événements ou Formations et camps (mêmes fonctions que le site :
/// eventActivities, eventActivitySet). Invisible si la personne n'est pas administrateur.
class EventActivityTile extends StatefulWidget {
  const EventActivityTile({super.key, required this.eventId});
  final String eventId;
  @override
  State<EventActivityTile> createState() => _EventActivityTileState();
}

class _EventActivityTileState extends State<EventActivityTile> {
  String? _value;
  bool _allowed = false;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final all = jsonMap(await AppScope.of(context).api.fn('eventActivities'));
      if (!mounted) return;
      setState(() {
        _allowed = true;
        _value = '${all[widget.eventId] ?? 'evenements'}';
      });
    } catch (_) {
      if (mounted) setState(() => _allowed = false);
    }
  }

  Future<void> _set(String v) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final before = _value;
    setState(() {
      _busy = true;
      _value = v;
    });
    try {
      await AppScope.of(context).api.fn('eventActivitySet', {'id': widget.eventId, 'activity': v});
      messenger.showSnackBar(SnackBar(content: Text(s.t('evAct_saved'))));
    } catch (_) {
      if (mounted) setState(() => _value = before);
      messenger.showSnackBar(SnackBar(content: Text(s.t('evAct_failed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_allowed || _value == null) return const SizedBox.shrink();
    final s = S.of(context);
    return DropdownButtonFormField<String>(
      isExpanded: true,
      key: const Key('ev-activity'),
      initialValue: _value,
      decoration: InputDecoration(labelText: s.t('evAct_label')),
      items: [
        DropdownMenuItem(value: 'evenements', child: Text(s.t('evAct_evenements'))),
        DropdownMenuItem(value: 'formations', child: Text(s.t('evAct_formations'))),
      ],
      onChanged: _busy ? null : (v) => v == null || v == _value ? null : _set(v),
    );
  }
}
