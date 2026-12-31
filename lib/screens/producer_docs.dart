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
import 'certified_signature.dart';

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
    // Signature électronique Didit, si l'administrateur l'exige (0245).
    if (!await ensureCertifiedSignature(context, 'producer_contract', version) || !mounted) return;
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

/// Vente directe (produits gardés chez le producteur) : à chaque mise en vente, photos du produit
/// et de l'étiquette du lot (directUpload, seau producer-proofs, puis directProofAdd) ; analyses
/// (rapport en PDF ou photo, directAnalysisAdd). L'équipe vérifie ; le producteur voit l'état.
class ProducerDirectSection extends StatefulWidget {
  const ProducerDirectSection({super.key, required this.names});

  /// Nom de chaque produit (identifiant → nom), lu dans l'espace du producteur.
  final Map<String, String> names;
  @override
  State<ProducerDirectSection> createState() => _ProducerDirectSectionState();
}

class _ProducerDirectSectionState extends State<ProducerDirectSection> {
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
      final r = jsonMap(await AppScope.of(context).api.fn('directMine', {}));
      if (mounted) setState(() => _d = r);
    } catch (_) {}
  }

  Future<String?> _upload(Set<String> allowed) async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: allowed, maxBytes: 10 * 1024 * 1024);
    if (m == null) return null;
    final slot = jsonMap(await api.fn('directUpload', {'type': m.type, 'size': m.bytes.length}));
    return uploadToSlot(api, slot, m);
  }

  Future<void> _guard(Future<void> Function() body) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await body();
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _proof(String productId) => _guard(() async {
        final s = S.of(context);
        final messenger = ScaffoldMessenger.of(context);
        messenger.showSnackBar(SnackBar(content: Text(s.t('dp_stepPhoto'))));
        final photo = await _upload(const {'image/jpeg', 'image/png', 'image/webp'});
        if (photo == null || !mounted) return;
        messenger.showSnackBar(SnackBar(content: Text(s.t('dp_stepLabel'))));
        final label = await _upload(const {'image/jpeg', 'image/png', 'image/webp'});
        if (label == null || !mounted) return;
        await AppScope.of(context).api.fn('directProofAdd', {'product_id': productId, 'photos': [photo], 'lot_label': label});
        messenger.showSnackBar(SnackBar(content: Text(s.t('cd_sent'))));
      });

  Future<void> _analysis() async {
    final s = S.of(context);
    final form = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _AnalysisForm(names: widget.names));
    if (form == null || !mounted) return;
    await _guard(() async {
      final file = await _upload(const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'});
      if (file == null || !mounted) return;
      await AppScope.of(context).api.fn('directAnalysisAdd', {...form, 'file': file});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('cd_sent'))));
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final products = jsonList(d['products']);
    final proofs = jsonList(d['proofs']);
    final analyses = jsonList(d['analyses']);
    if (products.isEmpty && analyses.isEmpty) return const SizedBox.shrink();
    String status(String? st) =>
        {'approved': s.t('cd_s_valid'), 'pending': s.t('cd_s_pending'), 'rejected': s.t('cd_s_rejected')}[st] ?? s.t('cd_s_missing');
    return ListGroup(
      title: s.t('dp_title'),
      children: [
        for (final p in products)
          Builder(builder: (context) {
            final id = '${p['product_id']}';
            final last = proofs.where((x) => '${x['product_id']}' == id).firstOrNull;
            return CompactTile(
              key: Key('dp-$id'),
              icon: last?['status'] == 'approved' ? Icons.verified_outlined : Icons.photo_camera_outlined,
              title: widget.names[id]?.isNotEmpty == true ? widget.names[id]! : id,
              subtitle: [
                status(last?['status'] as String?),
                if ('${last?['review_note'] ?? ''}'.isNotEmpty) '${last!['review_note']}',
              ].join(' · '),
              trailing: TextButton(
                key: Key('dp-proof-$id'),
                onPressed: _busy ? null : () => _proof(id),
                child: Text(s.t('dp_proof')),
              ),
            );
          }),
        CompactTile(
          key: const Key('dp-analysis'),
          icon: Icons.science_outlined,
          title: s.t('dp_analyses'),
          subtitle: analyses.isEmpty
              ? s.t('dp_noAnalysis')
              : '${analyses.first['analysed_at'] ?? ''} · ${s.t('dp_r_${analyses.first['result']}')} · ${status(analyses.first['status'] as String?)}',
          trailing: TextButton(
            key: const Key('dp-analysis-add'),
            onPressed: _busy ? null : _analysis,
            child: Text(s.t('cd_add')),
          ),
        ),
      ],
    );
  }
}

class _AnalysisForm extends StatefulWidget {
  const _AnalysisForm({required this.names});
  final Map<String, String> names;
  @override
  State<_AnalysisForm> createState() => _AnalysisFormState();
}

class _AnalysisFormState extends State<_AnalysisForm> {
  final _date = TextEditingController();
  String _result = 'conforme';
  String? _product;

  @override
  void dispose() {
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(_date.text.trim());
    return AlertDialog(
      title: Text(s.t('dp_analyses')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.names.isNotEmpty)
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _product,
                decoration: InputDecoration(labelText: s.t('dp_product')),
                items: [
                  DropdownMenuItem(value: null, child: Text(s.t('dp_allProducts'))),
                  for (final e in widget.names.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => _product = v),
              ),
            TextField(
              key: const Key('dp-date'),
              controller: _date,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(labelText: s.t('dp_date'), hintText: 'AAAA-MM-JJ'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'conforme', label: Text(s.t('dp_r_conforme'))),
                ButtonSegment(value: 'non_conforme', label: Text(s.t('dp_r_non_conforme'))),
              ],
              selected: {_result},
              onSelectionChanged: (v) => setState(() => _result = v.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('dp-analysis-ok'),
          onPressed: ok
              ? () => Navigator.pop(context, <String, dynamic>{
                    'product_id': ?_product,
                    'analysed_at': _date.text.trim(),
                    'result': _result,
                  })
              : null,
          child: Text(s.t('dp_chooseFile')),
        ),
      ],
    );
  }
}
