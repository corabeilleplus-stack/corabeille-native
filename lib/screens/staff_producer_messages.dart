// Messages des producteurs côté équipe (14/12/2026, plan unifié lot 3) : mêmes fonctions que
// l'onglet Messages de /admin/producteurs — fils par producteur avec les non-lus
// (producerInbox), fil d'un producteur (producerThread / producerMessagePost avec producer_id,
// photos par producerChatUpload), et annonce envoyée à tous les producteurs vérifiés
// (producerAnnounce, rôles autorisés par le serveur : can_announce).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'producer_space.dart' show ProducerMessages;

class ProducerInboxTab extends StatefulWidget {
  const ProducerInboxTab({super.key, required this.board});
  final Map<String, dynamic> board;
  @override
  State<ProducerInboxTab> createState() => _ProducerInboxTabState();
}

class _ProducerInboxTabState extends State<ProducerInboxTab> {
  Map<String, dynamic>? _d;
  Timer? _poll;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      _poll = Timer.periodic(const Duration(seconds: 60), (_) => unawaited(_load()));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('producerInbox', {}));
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _d = {'error': errorText(context, e)});
    }
  }

  Future<void> _announce() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, String>>(context: context, isScrollControlled: true, builder: (_) => const _AnnounceSheet());
    if (v == null || !mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('producerAnnounce', v));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('pm_announced', {'n': '${r['recipients'] ?? 0}'}))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['error'] != null) return ListView(children: [EmptyState('${d['error']}')]);
    if (d['ready'] != true) return ListView(children: [EmptyState(s.t('sp_notReady'))]);
    final profiles = jsonList(widget.board['profiles']);
    final nameOf = {for (final p in profiles) '${p['user_id']}': '${p['display_name'] ?? p['farm_name'] ?? '—'}'};
    final threads = {for (final t in jsonList(d['threads'])) '${t['producer_id']}': t};
    final ids = [
      ...threads.keys,
      for (final p in profiles)
        if (p['status'] == 'verified' && !threads.containsKey('${p['user_id']}')) '${p['user_id']}',
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
        children: [
          if (d['can_announce'] == true)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const Key('pm-announce'),
                onPressed: _announce,
                icon: const Icon(Icons.campaign_outlined),
                label: Text(s.t('pm_announce')),
              ),
            ),
          const SizedBox(height: 8),
          if (ids.isEmpty)
            EmptyState(s.t('pm_none'), icon: Icons.forum_outlined)
          else
            AdaptiveListGroup(children: [
              for (final id in ids)
                CompactTile(
                  key: Key('pm-thread-$id'),
                  icon: Icons.forum_outlined,
                  title: nameOf[id] ?? '—',
                  subtitle: threads[id] == null
                      ? s.t('pm_start')
                      : '${'${jsonMap(threads[id]!['last'])['body'] ?? ''}'.isEmpty ? s.t('pm_file') : jsonMap(threads[id]!['last'])['body']} · '
                          '${dateTime(context, DateTime.tryParse('${jsonMap(threads[id]!['last'])['created_at'] ?? ''}'))}',
                  trailing: asInt(threads[id]?['unread']) > 0 ? Badge(label: Text('${threads[id]!['unread']}')) : const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: Text(nameOf[id] ?? '—')),
                        body: ProducerMessages(producerId: id),
                      ),
                    ));
                    if (mounted) await _load();
                  },
                ),
            ]),
        ],
      ),
    );
  }
}

class _AnnounceSheet extends StatefulWidget {
  const _AnnounceSheet();
  @override
  State<_AnnounceSheet> createState() => _AnnounceSheetState();
}

class _AnnounceSheetState extends State<_AnnounceSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = _title.text.trim().length >= 3 && _body.text.trim().length >= 3;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('pm_announce'), style: Theme.of(context).textTheme.titleMedium),
        Text(s.t('pm_announceHelp'), style: Theme.of(context).textTheme.bodySmall),
        TextField(key: const Key('pm-title'), controller: _title, maxLength: 120, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('pm_subject'))),
        TextField(key: const Key('pm-body'), controller: _body, minLines: 3, maxLines: 8, maxLength: 4000, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('pm_text'))),
        FilledButton(
          key: const Key('pm-send'),
          onPressed: ok ? () => Navigator.pop(context, {'title': _title.text.trim(), 'body': _body.text.trim()}) : null,
          child: Text(s.t('pm_send')),
        ),
      ]),
    );
  }
}
