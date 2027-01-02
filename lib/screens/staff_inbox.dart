// Boîtes de réception de l'équipe dans l'application (propriétaire, 10/12/2026 : finir les écrans
// d'équipe encore partiels). Mêmes fonctions et mêmes règles que les boîtes du site :
// inboxOverview (boîtes ouvertes à ce rôle, nouveaux messages), inboxMessages (à traiter, en
// retard, traités, archivés ; recherche), inboxMessage (message, réponses, notes),
// inboxReply (réponse envoyée à la personne, ou note interne), inboxSetStatus (en cours, traité,
// archivé), inboxAssign (« Je m'en occupe »), inboxAttachmentUrl (pièce jointe par lien court).
// Lot 4a (27/12/2026, parité avec le site) : réponses types (inboxTemplates), confier ou libérer
// (inboxAssignees), catégorie (inboxCategories, inboxSetCategory), transfert vers une autre boîte
// (mailboxChoices, inboxTransfer), historique de la personne (inboxPersonHistory), compteurs de la
// boîte (inboxBoxCounts). Chaque partie se cache si l'option est éteinte ou indisponible.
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
import 'staff_social_inbox.dart';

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
            const SocialInboxEntry(),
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
  Map<String, dynamic>? _counts;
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
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('inboxMessages', {
        'mailbox_id': widget.boxId,
        'status': _status,
        if (_q.trim().isNotEmpty) 'search': _q.trim(),
      }));
      if (mounted) setState(() => (_items = jsonList(r['items']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    try {
      final c = jsonMap(await api.fn('inboxBoxCounts', {'mailbox_id': widget.boxId}));
      if (mounted) setState(() => _counts = c);
    } catch (_) {
      // Compteurs facultatifs : la liste reste utilisable sans eux.
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    final counts = _counts;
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
          if (counts != null)
            Padding(
              key: const Key('ib-counts'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                [
                  s.t('ib_counts', {'n': '${counts['nouveau'] ?? 0}', 'c': '${counts['en_cours'] ?? 0}', 'l': '${counts['en_retard'] ?? 0}'}),
                  if (counts['response_hours'] != null) s.t('ib_responseHours', {'h': '${counts['response_hours']}'}),
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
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
  final _trNote = TextEditingController();
  List<Map<String, dynamic>> _templates = const [];
  List<Map<String, dynamic>> _people = const [];
  List<Map<String, dynamic>> _categories = const [];
  bool _categoriesReady = false;
  List<Map<String, dynamic>> _boxes = const [];
  List<Map<String, dynamic>>? _history;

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
    _trNote.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('inboxMessage', {'id': widget.id}));
      if (mounted) setState(() => (_d = r, _error = null));
      unawaited(_loadExtras(r));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Parties facultatives du message : chacune se cache si elle est éteinte ou indisponible.
  Future<void> _loadExtras(Map<String, dynamic> d) async {
    final api = AppScope.of(context).api;
    final features = jsonMap(d['features']);
    final boxId = '${jsonMap(d['mailbox'])['id'] ?? ''}';
    Future<Object?> get(String fn, Map<String, dynamic> body) async {
      try {
        return await api.fn(fn, body);
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait([
      features['templates'] == true && boxId.isNotEmpty ? get('inboxTemplates', {'mailbox_id': boxId}) : Future.value(null),
      features['assign'] == true ? get('inboxAssignees', {'message_id': widget.id}) : Future.value(null),
      get('inboxCategories', {}),
      get('mailboxChoices', {}),
      get('inboxPersonHistory', {'message_id': widget.id}),
    ]);
    if (!mounted) return;
    // Forme inattendue (serveur plus ancien) : la partie reste cachée.
    List<Map<String, dynamic>> list(Object? v) => v is List ? jsonList(v) : const [];
    final cats = results[2] is Map ? jsonMap(results[2]) : const <String, dynamic>{};
    setState(() {
      _templates = list(results[0]);
      _people = list(results[1]);
      _categoriesReady = cats['ready'] == true;
      _categories = list(cats['items']);
      _boxes = list(results[3]).where((b) => '${b['id']}' != boxId).toList();
      _history = results[4] is List ? list(results[4]) : null;
    });
  }

  void _useTemplate(Map<String, dynamic> tpl) {
    final s = S.of(context);
    final name = '${jsonMap(_d?['message'])['sender_name'] ?? ''}';
    final body = '${tpl['body'] ?? ''}'.replaceAll('{nom}', name);
    setState(() => _body.text = '${s.t('ib_greeting', {'name': name})}\n\n$body');
  }

  Future<void> _transfer() async {
    final s = S.of(context);
    String? to;
    // Champ gardé par l'écran (pas libéré pendant l'animation de fermeture de la fenêtre).
    final note = _trNote..clear();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(s.t('ib_transfer')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                key: const Key('ib-tr-to'),
                initialValue: to,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('ib_transferTo')),
                items: [for (final b in _boxes) DropdownMenuItem(value: '${b['id']}', child: Text('${b['label'] ?? b['address'] ?? ''}'))],
                onChanged: (v) => set(() => to = v),
              ),
              TextField(
                key: const Key('ib-tr-note'),
                controller: note,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(labelText: s.t('ib_transferNote')),
                onChanged: (_) => set(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.t('cancel'))),
            FilledButton(
              key: const Key('ib-tr-send'),
              onPressed: to == null || note.text.trim().length < 3 ? null : () => Navigator.pop(ctx, true),
              child: Text(s.t('ib_transfer')),
            ),
          ],
        ),
      ),
    );
    final text = note.text.trim();
    if (ok != true || to == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('inboxTransfer', {'message_id': widget.id, 'mailbox_id': to, 'note': text});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('ib_transferred'))));
      if (context.canPop()) {
        context.pop();
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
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
              if (features['assign'] == true && _people.isNotEmpty)
                PopupMenuButton<String>(
                  key: const Key('ib-delegate'),
                  tooltip: s.t('ib_delegate'),
                  enabled: !_busy,
                  onSelected: (v) => _run('inboxAssign', {'message_id': widget.id, 'assignee': v.isEmpty ? null : v}, s.t('ib_saved')),
                  itemBuilder: (_) => [
                    for (final p in _people)
                      PopupMenuItem(key: Key('ib-to-${p['id']}'), value: '${p['id']}', child: Text('${p['name'] ?? ''}')),
                    if ('${m['assigned_to'] ?? ''}'.isNotEmpty)
                      PopupMenuItem(key: const Key('ib-release'), value: '', child: Text(s.t('ib_release'))),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.person_add_alt), const SizedBox(width: 6), Text(s.t('ib_delegate'))]),
                  ),
                ),
              if (_boxes.isNotEmpty)
                OutlinedButton.icon(key: const Key('ib-transfer'), onPressed: _busy ? null : _transfer, icon: const Icon(Icons.swap_horiz), label: Text(s.t('ib_transfer'))),
              for (final st in const ['en_cours', 'traite', 'archive'])
                if (status != st)
                  OutlinedButton(
                    key: Key('ib-set-$st'),
                    onPressed: _busy ? null : () => _run('inboxSetStatus', {'id': widget.id, 'status': st}, s.t('ib_saved')),
                    child: Text(s.t('ib_to_$st')),
                  ),
            ],
          ),
          if (_categoriesReady && (_categories.isNotEmpty || '${m['category_id'] ?? ''}'.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DropdownButtonFormField<String>(
                key: const Key('ib-cat'),
                initialValue: '${m['category_id'] ?? ''}',
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('ib_category')),
                items: [
                  DropdownMenuItem(value: '', child: Text(s.t('ib_noCategory'))),
                  for (final c in _categories)
                    if (c['active'] == true || '${c['id']}' == '${m['category_id']}')
                      DropdownMenuItem(value: '${c['id']}', child: Text('${c['label'] ?? ''}')),
                ],
                onChanged: _busy
                    ? null
                    : (v) => _run('inboxSetCategory', {'message_id': widget.id, 'category_id': (v ?? '').isEmpty ? null : v}, s.t('ib_saved')),
              ),
            ),
          if (_history != null) ...[
            SectionTitle(s.t('ib_history')),
            if (_history!.isEmpty)
              Text(s.t('ib_historyNone'), key: const Key('ib-hist-none'))
            else
              ListGroup(
                children: [
                  for (final h in _history!)
                    CompactTile(
                      key: Key('ib-hist-${h['id']}'),
                      icon: Icons.history,
                      title: '${h['subject'] ?? ''}',
                      subtitle: [
                        if ('${h['case_number'] ?? ''}'.isNotEmpty) '${h['case_number']}',
                        dateTime(context, DateTime.tryParse('${h['created_at']}')),
                        s.has('ib_s_${h['status']}') ? s.t('ib_s_${h['status']}') : '${h['status'] ?? ''}',
                      ].where((x) => x.isNotEmpty).join(' · '),
                      onTap: () => context.push('/equipe/boites/message/${h['id']}'),
                    ),
                ],
              ),
          ],
          if (replies.isNotEmpty) ...[
            SectionTitle(s.t('ib_thread')),
            for (final r in replies)
              Card(
                color: r['kind'] == 'note' || r['kind'] == 'transfert' ? Theme.of(context).colorScheme.surfaceContainerHighest : null,
                child: ListTile(
                  leading: Icon(r['kind'] == 'note'
                      ? Icons.sticky_note_2_outlined
                      : r['kind'] == 'transfert'
                          ? Icons.swap_horiz
                          : Icons.reply),
                  title: Text('${r['body'] ?? ''}'),
                  subtitle: Text([
                    s.t(r['kind'] == 'note'
                        ? 'ib_note'
                        : r['kind'] == 'transfert'
                            ? 'ib_transferKind'
                            : 'ib_reply'),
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
          if (_kind == 'reponse' && _templates.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DropdownButtonFormField<String>(
                key: const Key('ib-tpl'),
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('ib_template')),
                items: [for (final tpl in _templates) DropdownMenuItem(value: '${tpl['id']}', child: Text('${tpl['title'] ?? ''}'))],
                onChanged: (v) {
                  final tpl = _templates.where((x) => '${x['id']}' == v).firstOrNull;
                  if (tpl != null) _useTemplate(tpl);
                },
              ),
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
