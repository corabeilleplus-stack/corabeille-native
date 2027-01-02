// Remboursements dans l'application (propriétaire, 10/12/2026 : paiements et finances natifs en
// premier). Mêmes fonctions et mêmes règles que la file des remboursements du site :
// refundClaimsList (dossiers par état, calcul des deux montants possibles fait par la base,
// commandes à rembourser sans dossier — dont les paiements au mauvais montant signalés par le
// rappel pawaPay), refundReview (valider avec la faute, ou refuser avec un motif ; jamais son
// propre dossier), refundOpenFor (ouvrir un dossier pour le client), refundProofUrl (preuve lue
// par lien court), orderRefundDone (remboursement effectué, avec sa référence). Administration
// et responsable boutique ; le serveur refait chaque contrôle.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';
import '../ui/cosign_box.dart';

const kRefundRoles = {'admin', 'shop_manager'};

class RefundsScreen extends StatefulWidget {
  const RefundsScreen({super.key});
  @override
  State<RefundsScreen> createState() => _RefundsScreenState();
}

class _RefundsScreenState extends State<RefundsScreen> {
  String _status = 'submitted';
  Map<String, dynamic>? _d;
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
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('refundClaimsList', {'status': _status}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _run(String fn, Map<String, dynamic> body, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _say(done);
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _validate(Map<String, dynamic> c) async {
    final s = S.of(context);
    final preview = jsonMap(c['preview']);
    final fault = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(s.t('rf_whoseFault'), style: Theme.of(sheet).textTheme.titleMedium)),
            for (final f in const ['corabeille', 'client'])
              ListTile(
                key: Key('rf-fault-$f'),
                leading: Icon(f == 'client' ? Icons.person_outline : Icons.store_outlined),
                title: Text(s.t('rf_fault_$f')),
                subtitle: Text(s.t('rf_refundOf', {'amount': fcfa(sheet, asIntOrNull(jsonMap(preview[f])['refund']))})),
                onTap: () => Navigator.pop(sheet, f),
              ),
          ],
        ),
      ),
    );
    if (fault == null || !mounted) return;
    await _run('refundReview', {'claim_id': c['id'], 'decision': 'validated', 'fault': fault}, s.t('rf_validated'));
  }

  Future<void> _reject(Map<String, dynamic> c) async {
    final s = S.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('rf_reject'), label: s.t('rf_rejectReason'), okLabel: s.t('rf_reject'), keyPrefix: 'rf'),
    );
    if (note == null || note.isEmpty || !mounted) return;
    await _run('refundReview', {'claim_id': c['id'], 'decision': 'rejected', 'note': note}, s.t('rf_rejected'));
  }

  Future<void> _done(String orderId) async {
    final s = S.of(context);
    final ref = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('rf_markDone'), label: s.t('rf_reference'), okLabel: s.t('rf_markDone'), keyPrefix: 'rfd'),
    );
    if (ref == null || ref.isEmpty || !mounted) return;
    await _run('orderRefundDone', {'id': orderId, 'reference': ref}, s.t('rf_doneSaved'));
  }

  Future<void> _open(Map<String, dynamic> o) async {
    final s = S.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('rf_open'), label: s.t('rf_openReason'), okLabel: s.t('rf_open'), keyPrefix: 'rfo'),
    );
    if (reason == null || reason.trim().length < 10 || !mounted) {
      if (reason != null && mounted) _say(s.t('rf_reasonShort'));
      return;
    }
    await _run('refundOpenFor', {'order_id': o['id'], 'reason': reason.trim()}, s.t('rf_opened'));
  }

  Future<void> _proof(Map<String, dynamic> c, String uri) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('refundProofUrl', {'claim_id': c['id'], 'uri': uri}));
      final url = '${r['url'] ?? ''}';
      if (!url.startsWith('https://') || !mounted) return;
      if (RegExp(r'\.(jpe?g|png|webp)(\?|$)', caseSensitive: false).hasMatch(url)) {
        await showDialog<void>(
          context: context,
          builder: (d) => Dialog(child: InteractiveViewer(child: Image.network(url, fit: BoxFit.contain))),
        );
      } else {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Widget _claim(BuildContext context, Map<String, dynamic> c) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final o = jsonMap(c['order']);
    final proofs = jsonList(c['proofs']).map((e) => '$e').toList();
    final status = '${c['status']}';
    return Card(
      key: Key('rf-claim-${c['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${o['order_number'] ?? ''} · ${o['customer_name'] ?? ''}', style: t.titleSmall),
            const SizedBox(height: 4),
            Text(s.t('rf_paid', {'amount': fcfa(context, asIntOrNull(c['amount_paid_xof']))}), style: t.bodySmall),
            if (status == 'validated')
              Text(s.t('rf_toRefund', {'amount': fcfa(context, asIntOrNull(c['refund_amount_xof']))}),
                  style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
            if ('${c['reason'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('${c['reason']}'),
            ],
            if ('${c['review_note'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(s.t('rf_note', {'note': '${c['review_note']}'}), style: t.bodySmall),
            ],
            if (proofs.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < proofs.length; i++)
                    ActionChip(
                      avatar: const Icon(Icons.attach_file, size: 18),
                      label: Text(s.t('rf_proof', {'n': '${i + 1}'})),
                      onPressed: () => _proof(c, proofs[i]),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            if (status == 'submitted' && c['own'] != true)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(key: Key('rf-validate-${c['id']}'), onPressed: _busy ? null : () => _validate(c), child: Text(s.t('rf_validate'))),
                  OutlinedButton(key: Key('rf-reject-${c['id']}'), onPressed: _busy ? null : () => _reject(c), child: Text(s.t('rf_reject'))),
                ],
              )
            else if (status == 'submitted')
              Text(s.t('rf_ownClaim'), style: t.bodySmall)
            else if (status == 'validated' && o['refund_done_at'] == null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // Remboursement sur le paiement Mobile Money d'origine (administrateur ; au-delà du
                  // seuil, la contre-signature d'une autre personne est exigée par le serveur).
                  FilledButton.icon(
                    key: Key('rf-send-${c['id']}'),
                    onPressed: _busy
                        ? null
                        : () => _run('pawapaySend', {'source': 'refund', 'ref': '${c['order_id']}'}, s.t('rf_sent')),
                    icon: const Icon(Icons.send_to_mobile),
                    label: Text(s.t('rf_sendMomo')),
                  ),
                  OutlinedButton.icon(
                    key: Key('rf-done-${c['id']}'),
                    onPressed: _busy ? null : () => _done('${c['order_id']}'),
                    icon: const Icon(Icons.check),
                    label: Text(s.t('rf_markDone')),
                  ),
                  CosignBox(source: 'refund', refId: '${c['order_id']}'),
                ],
              )
            else if (o['refund_done_at'] != null)
              Text(s.t('rf_doneRef', {'ref': '${o['refund_reference'] ?? ''}'}), style: t.bodySmall),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final counts = jsonMap(d?['counts']);
    final Widget body;
    if (_error != null && d == null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d['ready'] == false) {
      body = Center(child: EmptyState(s.t('rf_notReady')));
    } else {
      final claims = jsonList(d['claims']);
      final without = jsonList(d['without_claim']);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            if (_status == 'submitted' && without.isNotEmpty)
              ListGroup(
                title: s.t('rf_withoutClaim'),
                children: [
                  for (final o in without)
                    CompactTile(
                      key: Key('rf-order-${o['id']}'),
                      icon: Icons.report_gmailerrorred,
                      title: '${o['order_number'] ?? ''} · ${o['customer_name'] ?? ''}',
                      subtitle: s.has('rf_issue_${o['payment_issue']}') ? s.t('rf_issue_${o['payment_issue']}') : '${o['payment_issue']}',
                      trailing: TextButton(onPressed: _busy ? null : () => _open(o), child: Text(s.t('rf_open'))),
                    ),
                ],
              ),
            if (claims.isEmpty)
              EmptyState(s.t('rf_empty'))
            else
              for (final c in claims) _claim(context, c),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.t('rf_title'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<String>(
              segments: [
                for (final st in const ['submitted', 'validated', 'rejected'])
                  ButtonSegment(
                    value: st,
                    label: Text('${s.t('rf_tab_$st')}${counts[st] != null ? ' (${counts[st]})' : ''}'),
                  ),
              ],
              selected: {_status},
              onSelectionChanged: (v) {
                setState(() => (_status = v.first, _d = null));
                unawaited(_load());
              },
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

int? asIntOrNull(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
