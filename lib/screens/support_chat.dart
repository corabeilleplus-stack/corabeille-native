// Assistance par chat (Chatwoot Cloud, serveur 0243, 31/12/2026) : écran natif, aucune page web.
// Le serveur parle à Chatwoot pour le compte connecté seulement (supportThreads, supportMessages, supportSend) ;
// l'application ne connaît ni Chatwoot ni ses secrets. Le site et l'application web utilisent le chat officiel.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});
  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  Map<String, dynamic>? _d;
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
      final d = jsonMap(await AppScope.of(context).api.fn('supportThreads', {}));
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(int? id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SupportThreadScreen(conversationId: id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    Widget body;
    if (d == null) {
      body = _error != null ? ErrorState(_error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    } else if (d['open'] != true) {
      body = EmptyState(s.t('sup_closed'), key: const Key('sup-closed'), icon: Icons.support_agent_outlined);
    } else {
      final threads = jsonList(d['threads']);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(s.t('sup_intro'), style: t.bodyMedium),
          const SizedBox(height: 12),
          if (threads.isEmpty) Text(s.t('sup_none'), key: const Key('sup-none'), style: t.bodySmall),
          for (final c in threads)
            Card(
              child: ListTile(
                key: Key('sup-thread-${c['id']}'),
                leading: const Icon(Icons.forum_outlined),
                title: Text(s.t('sup_thread', {'n': '${c['id']}'})),
                subtitle: Text(
                  '${jsonMap(c['last'])['content'] ?? ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(s.t('sup_st_${c['status']}'), style: t.labelSmall),
                onTap: () => _open((c['id'] as num?)?.toInt()),
              ),
            ),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.t('sup_title'))),
      body: SafeArea(child: body),
      floatingActionButton: d?['open'] == true
          ? FloatingActionButton.extended(
              key: const Key('sup-new'),
              onPressed: () => _open(null),
              icon: const Icon(Icons.add_comment_outlined),
              label: Text(s.t('sup_new')),
            )
          : null,
    );
  }
}

/// Une conversation : messages (relus toutes les 15 s tant que l'écran est ouvert) et zone d'écriture.
class SupportThreadScreen extends StatefulWidget {
  const SupportThreadScreen({super.key, this.conversationId});

  /// null : nouvelle conversation, créée au premier message.
  final int? conversationId;
  @override
  State<SupportThreadScreen> createState() => _SupportThreadScreenState();
}

class _SupportThreadScreenState extends State<SupportThreadScreen> {
  final _text = TextEditingController();
  List<Map<String, dynamic>> _messages = const [];
  int? _id;
  bool _busy = false;
  Object? _error;
  Timer? _poll;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _id = widget.conversationId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      _poll = Timer.periodic(const Duration(seconds: 15), (_) => unawaited(_load()));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = _id;
    if (id == null) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('supportMessages', {'conversation_id': id}));
      if (mounted) setState(() => (_messages = jsonList(r['messages']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _send() async {
    final content = _text.text.trim();
    if (content.isEmpty || _busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('supportSend', {'conversation_id': _id, 'content': content}));
      _text.clear();
      _id = (r['conversation_id'] as num?)?.toInt() ?? _id;
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(_id == null ? s.t('sup_new') : s.t('sup_thread', {'n': '$_id'}))),
      body: SafeArea(
        child: Column(children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(errorText(context, _error!), style: t.bodySmall?.copyWith(color: scheme.error)),
            ),
          Expanded(
            child: _messages.isEmpty
                ? Center(child: Text(s.t('sup_empty'), key: const Key('sup-empty'), style: t.bodySmall))
                : ListView(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final m in _messages.reversed)
                        Align(
                          alignment: m['mine'] == true ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            constraints: const BoxConstraints(maxWidth: 420),
                            decoration: BoxDecoration(
                              color: m['mine'] == true ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(Radii.m),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (m['mine'] != true && '${m['author'] ?? ''}'.isNotEmpty)
                                Text('${m['author']}', style: t.labelSmall),
                              Text('${m['content'] ?? ''}'),
                              if ((m['attachments'] as List? ?? const []).isNotEmpty)
                                Text(s.t('sup_attachment'), style: t.labelSmall?.copyWith(color: scheme.primary)),
                            ]),
                          ),
                        ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('sup-input'),
                  controller: _text,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 4000,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(hintText: s.t('sup_write'), counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const Key('sup-send'),
                tooltip: s.t('sup_send'),
                onPressed: _busy ? null : _send,
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
