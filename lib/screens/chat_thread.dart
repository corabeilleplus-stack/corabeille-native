// Discussions d'une commande et de sa livraison dans l'application : mêmes fonctions que le site.
// Commande : orderChat{Member,Staff}{Read,Post,Upload} ({id}) — photos et PDF, ouverte après le
// paiement vérifié, fermée à la livraison. Livraison : deliveryChat{Member,Staff}{…} ({id} =
// commande) et deliveryChatCourier{…} ({delivery_id}) — photos. Le serveur vérifie qui écrit.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/chat_files.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';

/// Quelle discussion, vue par qui.
class ChatKind {
  const ChatKind._(this.prefix, this.types, this.titleKey, {this.idKey = 'id'});
  final String prefix;
  final Set<String> types;
  final String titleKey;
  final String idKey;

  static const _orderTypes = {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'};
  static const orderMember = ChatKind._('orderChatMember', _orderTypes, 'ch_order');
  static const orderStaff = ChatKind._('orderChatStaff', _orderTypes, 'ch_order');
  static const deliveryMember = ChatKind._('deliveryChatMember', kChatImageTypes, 'ch_delivery');
  static const deliveryStaff = ChatKind._('deliveryChatStaff', kChatImageTypes, 'ch_delivery');
  static const courierStaff = ChatKind._('staffCourier', kChatImageTypes, 'ch_courier', idKey: 'courier_id');
  static const deliveryCourier = ChatKind._('deliveryChatCourier', kChatImageTypes, 'ch_delivery', idKey: 'delivery_id');
}

class ChatThreadScreen extends StatefulWidget {
  const ChatThreadScreen({super.key, required this.kind, required this.id, this.label, this.poll = true});
  final ChatKind kind;
  final String id;
  final String? label;
  final bool poll;
  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  final _text = TextEditingController();
  Map<String, dynamic>? _d;
  Object? _error;
  bool _sending = false;
  bool _started = false;
  Timer? _timer;

  Map<String, dynamic> get _key => {widget.kind.idKey: widget.id};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      if (widget.poll) _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('${widget.kind.prefix}Read', _key));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted && _d == null) setState(() => _error = e);
    }
  }

  Future<void> _send({List<String> files = const []}) async {
    final body = _text.text.trim();
    if ((body.isEmpty && files.isEmpty) || _sending) return;
    setState(() => _sending = true);
    try {
      await AppScope.of(context).api.fn('${widget.kind.prefix}Post', {..._key, 'body': body, 'files': files});
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final m = await pickMedia(context, allowed: widget.kind.types, maxBytes: 10 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _sending = true);
    String? path;
    try {
      final slot = jsonMap(await api.fn('${widget.kind.prefix}Upload', {..._key, 'type': m.type, 'size': m.bytes.length}));
      path = await uploadToSlot(api, slot, m);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    if (path != null && mounted) await _send(files: [path]);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final msgs = jsonList(d?['messages']);
    final open = d?['open'] != false;
    return Scaffold(
      appBar: AppBar(title: Text([s.t(widget.kind.titleKey), if ((widget.label ?? '').isNotEmpty) widget.label!].join(' · '))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            if (msgs.isEmpty) EmptyState(s.t('ch_empty'), icon: Icons.chat_bubble_outline),
                            for (final m in msgs)
                              Align(
                                alignment: m['mine'] == true ? Alignment.centerRight : Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 520),
                                  child: Card(
                                    key: Key('ch-msg-${m['id']}'),
                                    color: m['mine'] == true ? Brand.gold.withValues(alpha: 0.2) : null,
                                    child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (m['mine'] != true && '${m['author'] ?? ''}'.isNotEmpty)
                                            Text('${m['author']}', style: Theme.of(context).textTheme.labelMedium),
                                          if ('${m['body'] ?? ''}'.isNotEmpty) Text('${m['body']}'),
                                          ChatFiles(jsonList(m['files']).where((f) => f['pdf'] != true).toList()),
                                          for (final f in jsonList(m['files']).where((f) => f['pdf'] == true))
                                            TextButton.icon(
                                              onPressed: () => openDoc(context, '${f['url'] ?? ''}'),
                                              icon: const Icon(Icons.picture_as_pdf_outlined),
                                              label: Text(s.t('fl_docOpen')),
                                            ),
                                          Text(dateTime(context, DateTime.tryParse('${m['created_at'] ?? ''}')),
                                              style: Theme.of(context).textTheme.bodySmall),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (!open)
                      SafeArea(
                        top: false,
                        child: Padding(padding: const EdgeInsets.all(12), child: Text(s.t('ch_closed'))),
                      )
                    else
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                          child: Row(
                            children: [
                              IconButton(
                                key: const Key('ch-attach'),
                                tooltip: s.t('up_addPhoto'),
                                onPressed: _sending ? null : _attach,
                                icon: const Icon(Icons.attach_file),
                              ),
                              Expanded(
                                child: TextField(
                                  key: const Key('ch-input'),
                                  controller: _text,
                                  minLines: 1,
                                  maxLines: 4,
                                  maxLength: 2000,
                                  decoration: InputDecoration(hintText: s.t('ch_write'), counterText: ''),
                                ),
                              ),
                              IconButton(
                                key: const Key('ch-send'),
                                tooltip: s.t('ch_send'),
                                onPressed: _sending ? null : _send,
                                icon: const Icon(Icons.send),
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
