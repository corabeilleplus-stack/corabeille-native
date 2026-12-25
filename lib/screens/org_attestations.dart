// Lot N6 (25/12/2026) : attestations d'un événement d'organisation (outil « Attestations »), mêmes fonctions
// serveur que le site. Délivrées après la dernière séance aux inscrits confirmés sans paiement en attente
// (orgAttestations, orgAttestationIssue une par une ou à tous) ; retrait avec motif (orgAttestationRevoke).
// Chaque attestation porte un code vérifiable par tous sur corabeille.com/attestation/<code>.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

/// Toutes les séances (non annulées) sont terminées.
bool orgProgramEnded(Map<String, dynamic> program, {DateTime? now}) {
  final sessions = jsonList(program['sessions']).where((x) => x['cancelled_at'] == null).toList();
  final t = now ?? DateTime.now();
  return sessions.isNotEmpty && sessions.every((x) => DateTime.tryParse('${x['ends_at'] ?? ''}')?.isBefore(t) ?? false);
}

class OrgAttestationsTab extends StatefulWidget {
  const OrgAttestationsTab({super.key, required this.program});
  final Map<String, dynamic> program;
  @override
  State<OrgAttestationsTab> createState() => _OrgAttestationsTabState();
}

class _OrgAttestationsTabState extends State<OrgAttestationsTab> {
  List<Map<String, dynamic>>? _list;
  Object? _error;
  bool _busy = false;
  String? _revoking;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (orgProgramEnded(widget.program)) unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgAttestations', {'program_id': widget.program['id']}));
      if (mounted) setState(() => (_list = jsonList(r['participants']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String fn, Map<String, dynamic> data, String Function(Map<String, dynamic> r) done) async {
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fn, data));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done(r))));
      _revoking = null;
      _reason.clear();
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!orgProgramEnded(widget.program)) {
      return ListView(padding: const EdgeInsets.all(16), children: [Text(s.t('oat_afterEnd'), key: const Key('oat-after'))]);
    }
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final list = _list;
    if (list == null) return const Center(child: CircularProgressIndicator());
    final canAll = list.any((p) => p['attestation'] == null && p['pay_status'] != 'due');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.workspace_premium_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(s.t('oat_intro'), style: Theme.of(context).textTheme.bodySmall)),
              ]),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('oat-all'),
                onPressed: canAll && !_busy
                    ? () => _act('orgAttestationIssue', {'program_id': widget.program['id']}, (r) {
                          final n = asIntOrNull(r['issued']) ?? 0;
                          return n == 0 ? s.t('oat_issuedNone') : s.t(n == 1 ? 'oat_issuedOne' : 'oat_issuedMany', {'n': '$n'});
                        })
                    : null,
                child: Text(s.t('oat_issueAll')),
              ),
              if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('oat_none'))),
              for (final p in list) _row(context, p),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _row(BuildContext context, Map<String, dynamic> p) {
    final s = S.of(context);
    final att = p['attestation'] == null ? null : jsonMap(p['attestation']);
    final name = '${p['name'] ?? ''}'.trim();
    final revoking = att != null && _revoking == '${att['id']}';
    return Card(
      key: Key('oat-${p['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(name.isEmpty ? s.t('oat_noName') : name, style: Theme.of(context).textTheme.titleSmall)),
            if (att != null) ...[
              SelectableText('${att['code'] ?? ''}', key: Key('oat-code-${p['id']}')),
              TextButton(
                key: Key('oat-revoke-${p['id']}'),
                onPressed: _busy
                    ? null
                    : () {
                        _reason.clear();
                        setState(() => _revoking = revoking ? null : '${att['id']}');
                      },
                child: Text(s.t('oat_revoke')),
              ),
            ] else if (p['pay_status'] == 'due')
              Chip(key: Key('oat-unpaid-${p['id']}'), label: Text(s.t('oat_unpaid')))
            else
              OutlinedButton(
                key: Key('oat-issue-${p['id']}'),
                onPressed: _busy ? null : () => _act('orgAttestationIssue', {'beneficiary_id': p['id']}, (_) => s.t('oat_issued')),
                child: Text(s.t('oat_issue')),
              ),
          ]),
          if (att != null)
            Text(s.t('oat_check', {'url': 'corabeille.com/attestation/${att['code']}'}), style: Theme.of(context).textTheme.bodySmall),
          if (revoking) ...[
            TextField(
              key: Key('oat-reason-${p['id']}'),
              controller: _reason,
              maxLength: 300,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('oat_reason')),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: Key('oat-revoke-yes-${p['id']}'),
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error, foregroundColor: Theme.of(context).colorScheme.onError),
                onPressed: _reason.text.trim().length < 3 || _busy
                    ? null
                    : () => _act('orgAttestationRevoke', {'id': att['id'], 'reason': _reason.text.trim()}, (_) => s.t('oat_revoked')),
                child: Text(s.t('oat_confirmRevoke')),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
