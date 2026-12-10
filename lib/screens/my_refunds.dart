// Mes remboursements (client) dans l'application : mêmes fonctions que le site. myRefunds liste
// les commandes concernées (payées puis annulées, en retard) et le dernier dossier ;
// refundProofUpload donne un emplacement signé dans le stockage privé de la personne ;
// refundSubmit dépose le dossier (motif + au moins une preuve). Jamais de remboursement
// automatique : la boutique étudie et décide, le montant est calculé par la base.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

class MyRefundsScreen extends StatefulWidget {
  const MyRefundsScreen({super.key});
  @override
  State<MyRefundsScreen> createState() => _MyRefundsScreenState();
}

class _MyRefundsScreenState extends State<MyRefundsScreen> {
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
      final r = jsonMap(await AppScope.of(context).api.fn('myRefunds', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _request(Map<String, dynamic> o) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _RefundForm(orderId: '${o['id']}', number: '${o['order_number'] ?? ''}'),
    );
    if (done == true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t('mr_sent'))));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final orders = jsonList(d?['orders']);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mr_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      Text(s.t('mr_hint'), style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      if (orders.isEmpty) EmptyState(s.t('mr_none'), icon: Icons.receipt_long_outlined),
                      if (orders.isNotEmpty)
                        ListGroup(
                          children: [
                            for (final o in orders)
                              Builder(builder: (context) {
                                final c = jsonMap(o['claim']);
                                final st = o['refunded'] == true ? 'refunded' : '${c['status'] ?? 'none'}';
                                return CompactTile(
                                  key: Key('mr-${o['id']}'),
                                  icon: o['refunded'] == true ? Icons.check_circle_outline : Icons.receipt_long_outlined,
                                  title: '${o['order_number'] ?? ''} · ${fcfa(context, (o['total_xof'] as num?)?.toInt() ?? 0)}',
                                  subtitle: [
                                    s.has('mr_s_$st') ? s.t('mr_s_$st') : st,
                                    if (c['refund_amount_xof'] != null)
                                      s.t('mr_amount', {'a': fcfa(context, (c['refund_amount_xof'] as num).toInt())}),
                                    if (st == 'rejected' && '${c['review_note'] ?? ''}'.isNotEmpty) '${c['review_note']}',
                                  ].join(' · '),
                                  trailing: o['can_request'] == true
                                      ? TextButton(
                                          key: Key('mr-ask-${o['id']}'),
                                          onPressed: () => _request(o),
                                          child: Text(s.t('mr_ask')),
                                        )
                                      : null,
                                );
                              }),
                          ],
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _RefundForm extends StatefulWidget {
  const _RefundForm({required this.orderId, required this.number});
  final String orderId;
  final String number;
  @override
  State<_RefundForm> createState() => _RefundFormState();
}

class _RefundFormState extends State<_RefundForm> {
  final _reason = TextEditingController();
  final _proofs = <String>[];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _addProof() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context,
        allowed: const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'}, maxBytes: 10 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => (_busy = true, _error = null));
    try {
      final t = jsonMap(await api.fn('refundProofUpload', {'content_type': m.type}));
      await uploadToSlot(api, {'bucket': 'refund-proofs', 'path': t['path'], 'token': t['token']}, m);
      if (mounted) setState(() => _proofs.add('${t['uri']}'));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final api = AppScope.of(context).api;
    final nav = Navigator.of(context);
    setState(() => (_busy = true, _error = null));
    try {
      await api.fn('refundSubmit', {'order_id': widget.orderId, 'reason': _reason.text.trim(), 'proofs': _proofs});
      nav.pop(true);
    } catch (e) {
      if (mounted) setState(() => (_busy = false, _error = errorText(context, e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ready = _reason.text.trim().length >= 10 && _proofs.isNotEmpty && !_busy;
    return AlertDialog(
      title: Text(s.t('mr_formTitle', {'n': widget.number})),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('mr-reason'),
              controller: _reason,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              decoration: InputDecoration(labelText: s.t('mr_reason')),
              onChanged: (_) => setState(() {}),
            ),
            OutlinedButton.icon(
              key: const Key('mr-proof'),
              onPressed: _busy || _proofs.length >= 10 ? null : _addProof,
              icon: const Icon(Icons.attach_file),
              label: Text(s.t('mr_addProof')),
            ),
            if (_proofs.isNotEmpty) Text(s.t('b_mediaCount', {'n': '${_proofs.length}'})),
            if (_error != null)
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('mr-submit'), onPressed: ready ? _submit : null, child: Text(s.t('mr_send'))),
      ],
    );
  }
}
