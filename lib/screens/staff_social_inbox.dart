// Messages des réseaux sociaux : fils, réponse envoyée sur le réseau, note interne, attribution,
// état, commentaire masqué. Un collègue attribué ne voit que ses fils.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/remote.dart';

const _filters = ['open', 'mine', 'traite', 'all'];
const _statuses = ['nouveau', 'en_cours', 'traite', 'archive'];

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');
String _label(S s, String prefix, Object? code) => s.has('$prefix$code') ? s.t('$prefix$code') : '${code ?? ''}';

/// Entrée dans la liste des boîtes : visible seulement s'il y a quelque chose à montrer.
class SocialInboxEntry extends StatelessWidget {
  const SocialInboxEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      load: (api) async => jsonMap(await api.fn('socialInboxBoard', {'filter': 'open'})),
      isEmpty: (d) => d['ready'] != true || (d['can_manage'] != true && jsonList(d['threads']).isEmpty),
      builder: (context, d, _) => [
        Card(
          child: ListTile(
            key: const Key('open-social-inbox'),
            leading: const Icon(Icons.forum_outlined),
            title: Text(s.t('soc_title')),
            subtitle: Text(s.t('soc_open', {'n': '${jsonList(d['threads']).length}'})),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/equipe/boites/reseaux'),
          ),
        ),
      ],
    );
  }
}

class SocialInboxScreen extends StatefulWidget {
  const SocialInboxScreen({super.key});
  @override
  State<SocialInboxScreen> createState() => _SocialInboxScreenState();
}

class _SocialInboxScreenState extends State<SocialInboxScreen> {
  String _filter = 'open';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('soc_title'))),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (final f in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(key: Key('soc-f-$f'), label: Text(s.t('soc_f_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RemotePage<Map<String, dynamic>>(
              key: ValueKey(_filter),
              load: (api) async => jsonMap(await api.fn('socialInboxBoard', {'filter': _filter})),
              isEmpty: (d) => jsonList(d['threads']).isEmpty,
              emptyText: 'soc_empty',
              emptyIcon: Icons.forum_outlined,
              builder: (context, d, reload) => [
                for (final th in jsonList(d['threads']))
                  Card(
                    child: ListTile(
                      key: Key('soc-${th['id']}'),
                      title: Text('${th['author_name'] ?? '—'} · ${_label(s, 'soc_n_', th['network'])}'),
                      subtitle: Text('${_label(s, 'soc_s_', th['status'])}\n${th['last'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis),
                      trailing: asInt(th['unread']) > 0
                          ? Badge(label: Text('${asInt(th['unread'])}'), child: const Icon(Icons.chevron_right))
                          : const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => SocialThreadScreen(thread: th, staff: jsonList(d['staff']), canManage: d['can_manage'] == true),
                        ));
                        await reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SocialThreadScreen extends StatefulWidget {
  const SocialThreadScreen({super.key, required this.thread, required this.staff, required this.canManage});
  final Map<String, dynamic> thread;
  final List<Map<String, dynamic>> staff;
  final bool canManage;
  @override
  State<SocialThreadScreen> createState() => _SocialThreadScreenState();
}

class _SocialThreadScreenState extends State<SocialThreadScreen> {
  final _text = TextEditingController();
  late String _status = '${widget.thread['status']}';
  late String? _who = widget.thread['assigned_to'] as String?;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _id => '${widget.thread['id']}';
  bool get _comment => widget.thread['kind'] == 'comment';

  Future<void> _send(String fn, String done, Future<void> Function() reload) async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    if (!await runAction(context, (api) => api.fn(fn, {'thread_id': _id, 'body': body}), done: S.of(context).t(done))) return;
    _text.clear();
    await reload();
  }

  Future<void> _set() async {
    final s = S.of(context);
    final v = await askSheet(context, title: s.t('soc_manage'), fields: [
      AskField('status', s.t('soc_status'), kind: AskKind.choice, initial: _status, options: [for (final x in _statuses) (x, s.t('soc_s_$x'))]),
      if (widget.canManage)
        AskField('assigned_to', s.t('soc_assign'), kind: AskKind.choice, initial: _who ?? '', required: false, options: [
          ('', s.t('soc_nobody')),
          for (final p in widget.staff) ('${p['id']}', '${p['name']}'),
        ]),
    ]);
    if (v == null || !mounted) return;
    final who = widget.canManage ? ('${v['assigned_to'] ?? ''}'.isEmpty ? null : '${v['assigned_to']}') : _who;
    final ok = await runAction(
      context,
      (api) => api.fn('socialInboxSet', {'thread_id': _id, 'status': '${v['status']}', 'assigned_to': who}),
      done: s.t('rs_done'),
    );
    if (ok && mounted) {
      setState(() {
        _status = '${v['status']}';
        _who = who;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.thread['author_name'] ?? '—'}'),
        actions: [IconButton(key: const Key('soc-set'), tooltip: s.t('soc_manage'), onPressed: _set, icon: const Icon(Icons.tune))],
      ),
      body: RemotePage<List<Map<String, dynamic>>>(
        load: (api) async => jsonList(jsonMap(await api.fn('socialInboxThread', {'thread_id': _id}))['items']),
        every: (_) => const Duration(seconds: 30),
        builder: (context, items, reload) => [
          Text('${_label(s, 'soc_n_', widget.thread['network'])} · ${s.t('soc_s_$_status')}', style: Theme.of(context).textTheme.bodySmall),
          for (final i in items)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      [
                        i['direction'] == 'note' ? s.t('soc_note') : '${i['author_name'] ?? '—'}',
                        dateTime(context, _date(i['created_at'])),
                        if (i['send_state'] != null) _label(s, 'soc_x_', i['send_state']),
                        if (i['hide_state'] != null) _label(s, 'soc_h_', i['hide_state']),
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text('${i['body'] ?? ''}'),
                    if (widget.canManage && _comment && i['direction'] == 'in' && (i['hide_state'] == null || i['hide_state'] == 'failed'))
                      Align(
                        alignment: Alignment.centerRight,
                        child: ActionButton(
                          key: Key('soc-hide-${i['id']}'),
                          label: s.t('soc_hide'),
                          style: ActionStyle.text,
                          onPressed: () async {
                            if (await runAction(context, (api) => api.fn('socialInboxHide', {'item_id': '${i['id']}'}), done: s.t('soc_hidden'))) await reload();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          TextField(key: const Key('soc-text'), controller: _text, minLines: 2, maxLines: 6, maxLength: 4000, decoration: InputDecoration(labelText: s.t('soc_text'))),
          Wrap(
            spacing: 8,
            children: [
              ActionButton(
                key: const Key('soc-send'),
                label: s.t(_comment ? 'soc_replyPublic' : 'soc_reply'),
                icon: Icons.send,
                style: ActionStyle.filled,
                onPressed: () => _send('socialInboxReply', 'soc_sent', reload),
              ),
              ActionButton(key: const Key('soc-note'), label: s.t('soc_addNote'), onPressed: () => _send('socialInboxNote', 'rs_done', reload)),
            ],
          ),
        ],
      ),
    );
  }
}
