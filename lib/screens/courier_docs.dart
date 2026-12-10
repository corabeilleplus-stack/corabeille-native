// Pièces du livreur dans l'application (propriétaire, 10/12/2026 : tout envoi de fichier aussi dans
// l'application). Mêmes fonctions que le site : courierDocsStatus (pièces, échéances, blocage),
// courierUploadUrl (emplacement signé, seau courier-docs), courierDocRead (lecture automatique
// facultative pour préremplir), courierDocSubmit (pièce envoyée pour vérification par l'équipe).
// Photo ou PDF ; 8 Mo au plus.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

const kCourierDocKinds = ['piece_identite', 'permis', 'assurance', 'visite_technique'];

class CourierDocsSection extends StatefulWidget {
  const CourierDocsSection({super.key});
  @override
  State<CourierDocsSection> createState() => _CourierDocsSectionState();
}

class _CourierDocsSectionState extends State<CourierDocsSection> {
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
      final r = jsonMap(await AppScope.of(context).api.fn('courierDocsStatus', {}));
      if (mounted) setState(() => _d = r);
    } catch (_) {}
  }

  Future<void> _add(String kind) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final m = await pickMedia(context,
        allowed: const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'}, maxBytes: 8 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final target = jsonMap(await api.fn('courierUploadUrl', {'kind': kind, 'content_type': m.type}));
      await uploadToSlot(api, {'bucket': 'courier-docs', 'path': target['path'], 'token': target['token']}, m);
      final uri = '${target['uri']}';
      Map<String, dynamic> ai = const {};
      String? sig;
      try {
        final r = jsonMap(await api.fn('courierDocRead', {'kind': kind, 'uri': uri}));
        if (r['available'] == true) {
          ai = jsonMap(r['ai']);
          sig = '${r['ai_sig'] ?? ''}';
        }
      } catch (_) {}
      if (!mounted) return;
      final form = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _DocForm(kind: kind, ai: ai),
      );
      if (form == null) return;
      await api.fn('courierDocSubmit', {
        'kind': kind,
        'uri': uri,
        ...form,
        if (ai.isNotEmpty && (sig ?? '').isNotEmpty) ...{'ai': ai, 'ai_sig': sig},
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('cd_sent'))));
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
    if (d == null || d['ready'] == false) return const SizedBox.shrink();
    final pieces = {for (final p in jsonList(d['pieces'])) '${p['kind']}': p};
    return ListGroup(
      title: s.t('cd_title'),
      footer: d['blocked'] == true ? s.t('cd_blocked') : null,
      children: [
        for (final k in kCourierDocKinds)
          Builder(builder: (context) {
            final p = pieces[k] ?? const <String, dynamic>{};
            final state = '${p['state'] ?? 'missing'}';
            return CompactTile(
              key: Key('cd-$k'),
              icon: state == 'valid' ? Icons.verified_outlined : Icons.description_outlined,
              title: s.t('cd_k_$k'),
              subtitle: [
                s.has('cd_s_$state') ? s.t('cd_s_$state') : state,
                if (p['expires_on'] != null) s.t('cd_until', {'date': '${p['expires_on']}'}),
              ].join(' · '),
              trailing: TextButton(
                key: Key('cd-add-$k'),
                onPressed: _busy ? null : () => _add(k),
                child: Text(s.t(state == 'missing' ? 'cd_add' : 'cd_renew')),
              ),
            );
          }),
      ],
    );
  }
}

class _DocForm extends StatefulWidget {
  const _DocForm({required this.kind, required this.ai});
  final String kind;
  final Map<String, dynamic> ai;
  @override
  State<_DocForm> createState() => _DocFormState();
}

class _DocFormState extends State<_DocForm> {
  late final _number = TextEditingController(text: '${widget.ai['doc_number'] ?? ''}');
  late final _holder = TextEditingController(text: '${widget.ai['holder_name'] ?? ''}');
  late final _expires = TextEditingController(text: '${widget.ai['expires_on'] ?? ''}');
  bool _noExpiry = false;

  @override
  void dispose() {
    _number.dispose();
    _holder.dispose();
    _expires.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(_expires.text.trim());
    return AlertDialog(
      title: Text(s.t('cd_k_${widget.kind}')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(key: const Key('cd-number'), controller: _number, decoration: InputDecoration(labelText: s.t('cd_number'))),
            TextField(key: const Key('cd-holder'), controller: _holder, decoration: InputDecoration(labelText: s.t('cd_holder'))),
            if (!_noExpiry)
              TextField(
                key: const Key('cd-expires'),
                controller: _expires,
                keyboardType: TextInputType.datetime,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: s.t('cd_expires'), hintText: 'AAAA-MM-JJ'),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _noExpiry,
              onChanged: (v) => setState(() => _noExpiry = v == true),
              title: Text(s.t('cd_noExpiry')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('cd-submit'),
          onPressed: _noExpiry || date
              ? () => Navigator.pop(context, {
                    if (_number.text.trim().isNotEmpty) 'doc_number': _number.text.trim(),
                    if (_holder.text.trim().isNotEmpty) 'holder_name': _holder.text.trim(),
                    'expires_on': _noExpiry ? null : _expires.text.trim(),
                    'no_expiry': _noExpiry,
                  })
              : null,
          child: Text(s.t('cd_send')),
        ),
      ],
    );
  }
}
