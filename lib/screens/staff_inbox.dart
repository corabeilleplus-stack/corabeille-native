// Boîtes de réception de l'équipe dans l'application (propriétaire, 10/12/2026 : finir les écrans
// d'équipe encore partiels). Mêmes fonctions et mêmes règles que les boîtes du site :
// inboxOverview (boîtes ouvertes à ce rôle, nouveaux messages), inboxMessages (à traiter, en
// retard, traités, archivés ; recherche), inboxMessage (message, réponses, notes),
// inboxReply (réponse envoyée à la personne, ou note interne), inboxSetStatus (en cours, traité,
// archivé), inboxAssign (« Je m'en occupe »), inboxAttachmentUrl (pièce jointe par lien court).
// Le serveur vérifie l'accès à chaque boîte.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../core/phone_call.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

const kInboxRoles = {
  'admin',
  'academic_manager',
  'commercial_manager',
  'shop_manager',
  'field_technician',
  'marketing_manager',
  'operations_manager',
  'trainer',
};

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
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
      final r = jsonMap(await AppScope.of(context).api.fn('inboxOverview', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final Widget body;
    if (_error != null && d == null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final boxes = jsonList(d['mailboxes']);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            if (boxes.isEmpty)
              EmptyState(s.t('ib_noBox'))
            else
              ListGroup(
                children: [
                  for (final b in boxes)
                    CompactTile(
                      key: Key('ib-box-${b['id']}'),
                      icon: Icons.inbox_outlined,
                      title: '${b['label'] ?? b['address'] ?? ''}',
                      subtitle: '${b['address'] ?? ''}',
                      trailing: (b['unread'] as num? ?? 0) > 0
                          ? Badge(label: Text('${b['unread']}'))
                          : null,
                      onTap: () async {
                        await context.push('/equipe/boites/${b['id']}?nom=${Uri.encodeComponent('${b['label'] ?? ''}')}');
                        if (mounted) await _load();
                      },
                    ),
                ],
              ),
          ],
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('ib_title'))), body: body);
  }
}

class InboxBoxScreen extends StatefulWidget {
  const InboxBoxScreen({super.key, required this.boxId, this.title = ''});
  final String boxId;
  final String title;
  @override
  State<InboxBoxScreen> createState() => _InboxBoxScreenState();
}

class _InboxBoxScreenState extends State<InboxBoxScreen> {
  String _status = 'a_traiter';
  String _q = '';
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _started = false;
  Timer? _debounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('inboxMessages', {
        'mailbox_id': widget.boxId,
        'status': _status,
        if (_q.trim().isNotEmpty) 'search': _q.trim(),
      }));
      if (mounted) setState(() => (_items = jsonList(r['items']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title.isEmpty ? s.t('ib_title') : widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              key: const Key('ib-search'),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: s.t('ib_search')),
              onChanged: (v) {
                _q = v;
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () => unawaited(_load()));
              },
            ),
          ),
          SizedBox(
            height: 64,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final st in const ['a_traiter', 'en_retard', 'traite', 'archive', 'tous'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('ib-st-$st'),
                      label: Text(s.t('ib_f_$st')),
                      selected: _status == st,
                      onSelected: (_) {
                        setState(() => (_status = st, _items = null));
                        unawaited(_load());
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _error != null && items == null
                ? Center(child: ErrorState(_error!, onRetry: _load))
                : items == null
                    ? const Center(child: CircularProgressIndicator())
                    : items.isEmpty
                        ? Center(child: EmptyState(s.t('ib_empty')))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                              children: [
                                ListGroup(
                                  children: [
                                    for (final m in items)
                                      CompactTile(
                                        key: Key('ib-msg-${m['id']}'),
                                        icon: m['status'] == 'nouveau' ? Icons.mark_email_unread_outlined : Icons.mail_outline,
                                        title: '${m['sender_name'] ?? m['sender_email'] ?? ''}',
                                        subtitle: [
                                          if ('${m['case_number'] ?? ''}'.isNotEmpty) '${m['case_number']}',
                                          '${m['subject'] ?? m['source_title'] ?? ''}',
                                          dateTime(context, DateTime.tryParse('${m['created_at']}')),
                                        ].where((x) => x.isNotEmpty).join(' · '),
                                        onTap: () async {
                                          await context.push('/equipe/boites/message/${m['id']}');
                                          if (mounted) await _load();
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class InboxMessageScreen extends StatefulWidget {
  const InboxMessageScreen({super.key, required this.id});
  final String id;
  @override
  State<InboxMessageScreen> createState() => _InboxMessageScreenState();
}

class _InboxMessageScreenState extends State<InboxMessageScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  String _kind = 'reponse';
  final _body = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('inboxMessage', {'id': widget.id}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final s = S.of(context);
    final text = _body.text.trim();
    if (text.isEmpty) return;
    await _run('inboxReply', {'message_id': widget.id, 'kind': _kind, 'body': text, 'attachments': [..._files]},
        s.t(_kind == 'reponse' ? 'ib_sent' : 'ib_noted'));
    if (mounted) {
      setState(() {
        _body.clear();
        _files.clear();
      });
    }
  }

  /// Fichier joint à la réponse : emplacement signé (seau inbox-attachments), envoi, puis la
  /// réponse le cite ({path, name, type, size}) ; le serveur vérifie le contenu réel.
  final _files = <Map<String, dynamic>>[];
  Future<void> _attach() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context,
        allowed: const {'application/pdf', kDocx, kXlsx, 'image/jpeg', 'image/png', 'image/webp'}, maxBytes: 10 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final name = m.name.length > 120 ? m.name.substring(m.name.length - 120) : m.name;
      final slot = jsonMap(await api.fn('inboxReplyUploadSlot',
          {'message_id': widget.id, 'name': name, 'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, {'bucket': 'inbox-attachments', 'path': slot['path'], 'token': slot['token']}, m);
      if (mounted) setState(() => _files.add({'path': path, 'name': name, 'type': m.type, 'size': m.bytes.length}));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _takeIt() async {
    final s = S.of(context);
    try {
      final me = await AppScope.of(context).api.me();
      if (!mounted) return;
      await _run('inboxAssign', {'message_id': widget.id, 'assignee': me.id}, s.t('ib_taken'));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  Future<void> _file(Map<String, dynamic> f) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('inboxAttachmentUrl', {'message_id': widget.id, 'path': '${f['path']}', 'inline': false}));
      final url = '${r['url'] ?? ''}';
      if (url.startsWith('https://')) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('ib_title'))),
        body: Center(child: _error != null ? ErrorState(_error!, onRetry: _load) : const CircularProgressIndicator()),
      );
    }
    final m = jsonMap(d['message']);
    final features = jsonMap(d['features']);
    final replies = jsonList(d['replies']);
    final files = jsonList(m['attachments']);
    final status = '${m['status']}';
    return Scaffold(
      appBar: AppBar(title: Text('${m['case_number'] ?? m['subject'] ?? s.t('ib_title')}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          ListGroup(
            children: [
              CompactTile(
                icon: Icons.person_outline,
                title: '${m['sender_name'] ?? ''}${'${m['organisation'] ?? ''}'.isEmpty ? '' : ' · ${m['organisation']}'}',
                subtitle: [m['sender_email'], m['sender_phone']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                trailing: '${m['sender_phone'] ?? ''}'.isEmpty
                    ? null
                    : IconButton(tooltip: s.t('ib_call'), icon: const Icon(Icons.call), onPressed: () => callNumber(context, '${m['sender_phone']}')),
              ),
              CompactTile(
                icon: Icons.flag_outlined,
                title: s.has('ib_s_$status') ? s.t('ib_s_$status') : status,
                subtitle: '${m['assignee_name'] ?? ''}'.isEmpty ? null : s.t('ib_assignee', {'name': '${m['assignee_name']}'}),
              ),
            ],
          ),
          if ('${m['subject'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${m['subject']}', style: t.titleSmall)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            // Texte sélectionnable (copier) : zone d'au moins 48 points, même pour un message court.
            child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: SelectableText('${m['body'] ?? ''}')),
          ),
          if (files.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final f in files)
                  ActionChip(avatar: const Icon(Icons.attach_file, size: 18), label: Text('${f['name'] ?? s.t('ib_file')}'), onPressed: () => _file(f)),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (features['assign'] == true)
                OutlinedButton.icon(key: const Key('ib-take'), onPressed: _busy ? null : _takeIt, icon: const Icon(Icons.pan_tool_alt_outlined), label: Text(s.t('ib_take'))),
              for (final st in const ['en_cours', 'traite', 'archive'])
                if (status != st)
                  OutlinedButton(
                    key: Key('ib-set-$st'),
                    onPressed: _busy ? null : () => _run('inboxSetStatus', {'id': widget.id, 'status': st}, s.t('ib_saved')),
                    child: Text(s.t('ib_to_$st')),
                  ),
            ],
          ),
          if (replies.isNotEmpty) ...[
            SectionTitle(s.t('ib_thread')),
            for (final r in replies)
              Card(
                color: r['kind'] == 'note' ? Theme.of(context).colorScheme.surfaceContainerHighest : null,
                child: ListTile(
                  leading: Icon(r['kind'] == 'note' ? Icons.sticky_note_2_outlined : Icons.reply),
                  title: Text('${r['body'] ?? ''}'),
                  subtitle: Text([
                    s.t(r['kind'] == 'note' ? 'ib_note' : 'ib_reply'),
                    dateTime(context, DateTime.tryParse('${r['created_at']}')),
                    if ('${r['send_error'] ?? ''}'.isNotEmpty) s.t('ib_sendFailed'),
                  ].join(' · ')),
                ),
              ),
          ],
          SectionTitle(s.t('ib_write')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'reponse', label: Text(s.t('ib_reply'))),
              ButtonSegment(value: 'note', label: Text(s.t('ib_note'))),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('ib-body'),
            controller: _body,
            minLines: 3,
            maxLines: 8,
            maxLength: 8000,
            decoration: InputDecoration(labelText: s.t(_kind == 'reponse' ? 'ib_replyHint' : 'ib_noteHint')),
          ),
          if (_kind == 'reponse')
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final f in _files)
                  InputChip(
                    label: Text('${f['name']}'),
                    onDeleted: _busy ? null : () => setState(() => _files.remove(f)),
                  ),
                if (_files.length < 5)
                  TextButton.icon(
                    key: const Key('ib-attach'),
                    onPressed: _busy ? null : _attach,
                    icon: const Icon(Icons.attach_file),
                    label: Text(s.t('ib_attach')),
                  ),
              ],
            ),
          FilledButton.icon(
            key: const Key('ib-send'),
            onPressed: _busy ? null : _send,
            icon: Icon(_kind == 'reponse' ? Icons.send : Icons.save_outlined),
            label: Text(s.t(_kind == 'reponse' ? 'ib_send' : 'ib_saveNote')),
          ),
        ],
      ),
    );
  }
}
