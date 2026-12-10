// Pièces et contrat du producteur dans l'application (propriétaire, 10/12/2026 : tout envoi de
// fichier aussi dans l'application). Mêmes fonctions que le site : producerDocsMine (conformité,
// pièces, contrat), producerDocUpload (emplacement signé, seau producer-docs), producerDocAdd
// (pièce envoyée pour vérification), producerAcceptContract (nouvelle version du contrat).
// Photo ou PDF ; 10 Mo au plus.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

const kProducerDocKinds = ['ifu', 'identite', 'attestation', 'autre'];

class ProducerDocsSection extends StatefulWidget {
  const ProducerDocsSection({super.key});
  @override
  State<ProducerDocsSection> createState() => _ProducerDocsSectionState();
}

class _ProducerDocsSectionState extends State<ProducerDocsSection> {
  Map<String, dynamic>? _d;
  bool _started = false;
  bool _busy = false;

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
      final r = jsonMap(await AppScope.of(context).api.fn('producerDocsMine', {}));
      if (mounted) setState(() => _d = r);
    } catch (_) {}
  }

  Future<void> _add(String kind) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final m = await pickMedia(context,
        allowed: const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'}, maxBytes: 10 * 1024 * 1024);
    if (m == null || !mounted) return;
    final form = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ProducerDocForm(kind: kind),
    );
    if (form == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('producerDocUpload', {'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, slot, m);
      await api.fn('producerDocAdd', {'kind': kind, 'file': path, ...form});
      messenger.showSnackBar(SnackBar(content: Text(s.t('cd_sent'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept(String version) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final text = '${_d?['contract_text'] ?? ''}';
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('pd_contract', {'v': version})),
        content: SingleChildScrollView(child: SelectableText(text.isEmpty ? s.t('pd_contractHint') : text)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('pd-accept-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('pd_accept'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await api.fn('producerAcceptContract', {'version': version});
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
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final compliance = jsonMap(d['compliance']);
    final missing = ((compliance['missing'] as List?) ?? const []).map((e) => '$e').toSet();
    final docs = jsonList(d['documents']);
    final version = '${d['contract_version'] ?? ''}';
    final latest = <String, Map<String, dynamic>>{};
    for (final x in docs) {
      latest.putIfAbsent('${x['kind']}', () => x);
    }
    return ListGroup(
      title: s.t('pd_title'),
      footer: compliance['ok'] == false ? s.t('pd_incomplete') : null,
      children: [
        if (version.isNotEmpty && compliance['contract_ok'] == false)
          CompactTile(
            key: const Key('pd-contract'),
            icon: Icons.gavel_outlined,
            title: s.t('pd_contract', {'v': version}),
            subtitle: s.t('pd_contractHint'),
            trailing: TextButton(
              key: const Key('pd-accept'),
              onPressed: _busy ? null : () => _accept(version),
              child: Text(s.t('pd_read')),
            ),
          ),
        for (final k in kProducerDocKinds)
          Builder(builder: (context) {
            final p = latest[k];
            final status = p == null ? 'missing' : '${p['status'] ?? 'pending'}';
            final key = {'approved': 'valid', 'pending': 'pending', 'rejected': 'rejected'}[status] ?? 'missing';
            return CompactTile(
              key: Key('pd-$k'),
              icon: status == 'approved' && !missing.contains(k) ? Icons.verified_outlined : Icons.description_outlined,
              title: s.t('pd_k_$k'),
              subtitle: [
                s.t('cd_s_$key'),
                if (p?['expires_at'] != null) s.t('cd_until', {'date': '${p!['expires_at']}'}),
                if (status == 'rejected' && '${p?['review_note'] ?? ''}'.isNotEmpty) '${p!['review_note']}',
              ].join(' · '),
              trailing: TextButton(
                key: Key('pd-add-$k'),
                onPressed: _busy ? null : () => _add(k),
                child: Text(s.t(p == null ? 'cd_add' : 'cd_renew')),
              ),
            );
          }),
      ],
    );
  }
}

class _ProducerDocForm extends StatefulWidget {
  const _ProducerDocForm({required this.kind});
  final String kind;
  @override
  State<_ProducerDocForm> createState() => _ProducerDocFormState();
}

class _ProducerDocFormState extends State<_ProducerDocForm> {
  final _label = TextEditingController();
  final _expires = TextEditingController();

  @override
  void dispose() {
    _label.dispose();
    _expires.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final e = _expires.text.trim();
    final dateOk = e.isEmpty || RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e);
    final l = _label.text.trim();
    final labelOk = l.isEmpty || l.length >= 2;
    return AlertDialog(
      title: Text(s.t('pd_k_${widget.kind}')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('pd-label'),
              controller: _label,
              maxLength: 120,
              decoration: InputDecoration(labelText: s.t('pd_label')),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              key: const Key('pd-expires'),
              controller: _expires,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(labelText: s.t('pd_expires'), hintText: 'AAAA-MM-JJ'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('pd-ok'),
          onPressed: dateOk && labelOk
              ? () => Navigator.pop(context, <String, dynamic>{
                    if (l.isNotEmpty) 'label': l,
                    if (e.isNotEmpty) 'expires_at': e,
                  })
              : null,
          child: Text(s.t('cd_add')),
        ),
      ],
    );
  }
}
