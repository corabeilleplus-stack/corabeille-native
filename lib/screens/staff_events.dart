// Événements (équipe) dans l'application : photos et vidéos de chaque événement, publication.
// evenementsStaffList (tous les événements, brouillons compris) et evenementSave (mise à jour
// partielle : photos, vidéos, is_published) ; médias dans le seau public « media » (usage
// « event » : images, vidéos de 25 Mo au plus). La création complète reste sur le site.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/media_field.dart';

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
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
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

  List<String> _list(String k) => [for (final x in (_e[k] as List?) ?? const []) '$x'];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('${_e['titre'] ?? s.t('ev_title')}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
