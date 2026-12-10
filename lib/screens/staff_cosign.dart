// Contre-signature des sorties d'argent dans l'application (propriétaire, 10/12/2026). Mêmes
// fonctions et règles que la file du site (0118) : cosignQueue (demandes en attente et dernières
// décisions), cosignDecide (signer ou refuser avec motif). Au-delà du seuil réglé, un virement
// pawaPay ne part qu'après la signature d'une AUTRE personne : on ne signe jamais sa propre
// demande ; un administrateur qui signe à la place du comptable donne un motif. Administration et
// comptable ; toutes les règles sont dans les fonctions SQL.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/reason_dialog.dart';

const kCosignRoles = {'admin', 'accountant'};

class CosignScreen extends StatefulWidget {
  const CosignScreen({super.key});
  @override
  State<CosignScreen> createState() => _CosignScreenState();
}

class _CosignScreenState extends State<CosignScreen> {
  Map<String, dynamic>? _d;
  String? _role;
  Object? _error;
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
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('cosignQueue', {}));
      String? role;
      try {
        role = (await api.me()).role;
      } catch (_) {}
      if (mounted) setState(() => (_d = r, _role = role, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String _err(Object e) {
    final s = S.of(context);
    final raw = errorText(context, e);
    for (final k in const ['same_person', 'self_review', 'reason_required', 'cosign_decided', 'amount_changed', 'not_ready', 'forbidden']) {
      if (raw.contains(k)) return s.t('cos_err_$k');
    }
    return raw;
  }

  Future<void> _decide(Map<String, dynamic> c, bool approve) async {
    final s = S.of(context);
    final accountant = _role == 'accountant';
    // Refus : motif obligatoire. Signature par un administrateur à la place du comptable : motif aussi.
    final needNote = !approve || !accountant;
    String? note;
    if (needNote || approve) {
      note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(
          title: s.t(approve ? 'cos_approve' : 'cos_reject'),
          label: s.t(approve ? (accountant ? 'cos_noteOptional' : 'cos_noteAdmin') : 'cos_rejectReason'),
          okLabel: s.t(approve ? 'cos_approve' : 'cos_reject'),
          optional: !needNote,
          keyPrefix: 'cos',
        ),
      );
      if (note == null) return;
      if (needNote && note.trim().length < 3) return;
    }
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('cosignDecide', {
        'id': c['id'],
        'approve': approve,
        if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('cos_decided'))));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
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
      final items = jsonList(d['items']);
      final me = '${d['me'] ?? ''}';
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: Text(s.t(_role == 'accountant' ? 'cos_helpAccountant' : 'cos_helpAdmin'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
            if (items.isEmpty)
              EmptyState(s.t('cos_none'))
            else
              for (final c in items)
                Card(
                  key: Key('cos-${c['id']}'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.has('cos_src_${c['source']}') ? s.t('cos_src_${c['source']}') : c['source']} · ${c['label'] ?? c['source_ref'] ?? ''}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text('${fcfa(context, (c['amount_xof'] as num?)?.toInt())} · ${s.has('cos_st_${c['status']}') ? s.t('cos_st_${c['status']}') : c['status']}'),
                        if ('${c['request_note'] ?? ''}'.isNotEmpty)
                          Text('« ${c['request_note']} »', style: Theme.of(context).textTheme.bodySmall),
                        if ('${c['decision_note'] ?? ''}'.isNotEmpty)
                          Text('${c['decision_note']}', style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 12),
                        if (c['status'] == 'pending' && c['requested_by'] != me)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton(
                                key: Key('cos-approve-${c['id']}'),
                                onPressed: _busy ? null : () => _decide(c, true),
                                child: Text(s.t('cos_approve')),
                              ),
                              OutlinedButton(
                                key: Key('cos-reject-${c['id']}'),
                                onPressed: _busy ? null : () => _decide(c, false),
                                child: Text(s.t('cos_reject')),
                              ),
                            ],
                          )
                        else if (c['status'] == 'pending')
                          Text(s.t('cos_yours'), style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('cos_title'))), body: body);
  }
}
