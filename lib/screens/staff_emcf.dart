// Factures normalisées e-MCF dans l'application (propriétaire, 10/12/2026 : paiements et
// finances natifs). Mêmes fonctions et règles que le suivi e-MCF du site : emcfBoard (factures,
// mode test/production, IFU, jetons configurés — jamais leur valeur), emcfRetry (relancer une
// facture en échec), emcfRunNow (envoyer maintenant les factures prêtes), emcfCheck (état du
// service de la DGI). Lecture : administration et responsable boutique ; actions :
// administration (le serveur vérifie).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'emcf_invoices.dart' show EmcfSelfTestScreen;

const kEmcfRoles = {'admin', 'shop_manager'};
const kEmcfStatuses = ['all', 'pending', 'sending', 'confirmed', 'failed', 'cancelled'];

class EmcfScreen extends StatefulWidget {
  const EmcfScreen({super.key});
  @override
  State<EmcfScreen> createState() => _EmcfScreenState();
}

class _EmcfScreenState extends State<EmcfScreen> {
  String _status = 'all';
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
      final r = jsonMap(await AppScope.of(context).api.fn('emcfBoard', {'status': _status}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  String _err(Object e) {
    final s = S.of(context);
    final raw = errorText(context, e);
    for (final k in const ['not_failed', 'aib_rate_unsupported', 'regime_undefined', 'invoice_not_found', 'not_ready', 'forbidden']) {
      if (raw.contains(k)) return s.t('emcf_err_$k');
    }
    return raw;
  }

  Future<void> _act(String fn, Map<String, dynamic> body, String Function(Map<String, dynamic>) done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fn, body));
      if (mounted) _say(done(r));
      await _load();
    } catch (e) {
      if (mounted) _say(_err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final admin = d?['is_admin'] == true;
    final Widget body;
    if (_error != null && d == null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d['ready'] == false) {
      body = Center(child: EmptyState(s.t('emcf_notReady')));
    } else {
      final rows = jsonList(d['rows']);
      final mode = '${d['mode'] ?? 'off'}';
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            ListGroup(
              title: s.t('emcf_setup'),
              children: [
                CompactTile(icon: Icons.tune, title: s.t('emcf_mode'), subtitle: s.t('emcf_mode_$mode')),
                CompactTile(
                  icon: d['company_ifu_set'] == true ? Icons.check_circle_outline : Icons.error_outline,
                  title: s.t('emcf_ifu'),
                  subtitle: s.t(d['company_ifu_set'] == true ? 'emcf_set' : 'emcf_missing'),
                ),
              ],
            ),
            if (admin)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('emcf-run'),
                      onPressed: _busy ? null : () => _act('emcfRunNow', {}, (r) => s.t('emcf_ran')),
                      icon: const Icon(Icons.send),
                      label: Text(s.t('emcf_runNow')),
                    ),
                    OutlinedButton.icon(
                      key: const Key('emcf-check'),
                      onPressed: _busy
                          ? null
                          : () => _act('emcfCheck', {}, (r) => r['ok'] == true ? s.t('emcf_dgiOk') : s.t('emcf_dgiKo')),
                      icon: const Icon(Icons.verified_outlined),
                      label: Text(s.t('emcf_check')),
                    ),
                    // Essai des 20 factures de l'auto-déclaration (serveur de test de la DGI, 30/12/2026).
                    OutlinedButton.icon(
                      key: const Key('emcf-self-test'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const EmcfSelfTestScreen()),
                      ),
                      icon: const Icon(Icons.science_outlined),
                      label: Text(s.t('est_open')),
                    ),
                  ],
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final st in kEmcfStatuses)
                  ChoiceChip(
                    key: Key('emcf-st-$st'),
                    label: Text(s.t('emcf_st_$st')),
                    selected: _status == st,
                    onSelected: (_) {
                      setState(() => (_status = st, _d = null));
                      unawaited(_load());
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              EmptyState(s.t('emcf_empty'))
            else
              ListGroup(
                children: [
                  for (final r in rows)
                    CompactTile(
                      key: Key('emcf-${r['id']}'),
                      icon: switch ('${r['status']}') {
                        'confirmed' => Icons.verified,
                        'failed' => Icons.error_outline,
                        'cancelled' => Icons.block,
                        _ => Icons.schedule,
                      },
                      title: '${r['order_number'] ?? s.t('emcf_otherSale')} · ${fcfa(context, (r['amount_xof'] as num?)?.toInt())}',
                      subtitle: [
                        s.t('emcf_st_${r['status']}'),
                        if ('${r['code_mecef'] ?? ''}'.isNotEmpty) '${r['code_mecef']}',
                        if ('${r['last_error'] ?? ''}'.isNotEmpty && r['status'] != 'confirmed') '${r['last_error']}',
                      ].join(' · '),
                      trailing: admin && r['status'] == 'failed'
                          ? TextButton(
                              key: Key('emcf-retry-${r['id']}'),
                              onPressed: _busy ? null : () => _act('emcfRetry', {'id': r['id']}, (_) => s.t('emcf_retried')),
                              child: Text(s.t('emcf_retry')),
                            )
                          : null,
                    ),
                ],
              ),
          ],
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('emcf_title'))), body: body);
  }
}
