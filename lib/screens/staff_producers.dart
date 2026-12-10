// Producteurs côté équipe dans l'application (propriétaire, 10/12/2026 : finir les écrans d'équipe
// encore partiels). Mêmes fonctions et mêmes règles que /admin/producteurs du site :
// producersBoard (dossiers, produits proposés, relevés ; vue sans argent pour les opérations),
// producerReview (valider, refuser, suspendre, rétablir un producteur), producerReviewProduct
// (accepter avec le prix de vente, demander des changements, refuser), producerIssueStatements
// (émettre les relevés dus), producerPayStatement (relevé payé, avec la référence),
// producerCancelStatement (annuler avec motif). Administration, boutique, opérations ; l'argent :
// administration et boutique (le serveur vérifie).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';

const kProducerStaffRoles = {'admin', 'shop_manager', 'operations_manager'};

class ProducersStaffScreen extends StatefulWidget {
  const ProducersStaffScreen({super.key});
  @override
  State<ProducersStaffScreen> createState() => _ProducersStaffScreenState();
}

class _ProducersStaffScreenState extends State<ProducersStaffScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  String _tab = 'dossiers';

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
      final r = jsonMap(await AppScope.of(context).api.fn('producersBoard', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _run(String fn, Map<String, dynamic> body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (mounted) _say(S.of(context).t('pa_saved'));
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _reason(String title, {bool optional = false}) => showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(title: title, optional: optional, keyPrefix: 'pa'),
      );

  Future<void> _review(Map<String, dynamic> p, String decision) async {
    final s = S.of(context);
    final note = await _reason(s.t('pa_dec_$decision'), optional: decision == 'verified' || decision == 'reinstated');
    if (note == null || !mounted) return;
    await _run('producerReview', {'producer_id': p['user_id'], 'decision': decision, if (note.isNotEmpty) 'note': note});
  }

  Future<void> _approveProduct(Map<String, dynamic> l, String name) async {
    final s = S.of(context);
    final price = TextEditingController(text: '${l['proposed_price_xof'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(name),
        content: TextField(
          key: const Key('pa-price'),
          controller: price,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: s.t('pa_salePrice')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('pa-price-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('pa_approve'))),
        ],
      ),
    );
    final v = int.tryParse(price.text.replaceAll(RegExp(r'\D'), ''));
    // Le champ sert encore pendant la fermeture animée de la fenêtre : libéré après.
    Future<void>.delayed(const Duration(seconds: 1), price.dispose);
    if (ok != true || v == null || v < 1 || !mounted) return;
    await _run('producerReviewProduct', {'product_id': l['product_id'], 'decision': 'approve', 'price_xof': v});
  }

  Future<void> _productOther(Map<String, dynamic> l, String decision) async {
    final s = S.of(context);
    final note = await _reason(s.t('pa_prod_$decision'));
    if (note == null || note.isEmpty || !mounted) return;
    await _run('producerReviewProduct', {'product_id': l['product_id'], 'decision': decision, 'note': note});
  }

  Future<void> _pay(Map<String, dynamic> st) async {
    final s = S.of(context);
    final ref = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('pa_paid'), label: s.t('pa_reference'), okLabel: s.t('pa_paid'), keyPrefix: 'pay'),
    );
    if (ref == null || ref.trim().length < 3 || !mounted) return;
    await _run('producerPayStatement', {'statement_id': st['id'], 'reference': ref.trim()});
  }

  Future<void> _cancelStatement(Map<String, dynamic> st) async {
    final s = S.of(context);
    final note = await _reason(s.t('pa_cancelStatement'));
    if (note == null || note.trim().length < 3 || !mounted) return;
    await _run('producerCancelStatement', {'statement_id': st['id'], 'note': note.trim()});
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('pa_title'))),
        body: Center(child: _error != null ? ErrorState(_error!, onRetry: _load) : const CircularProgressIndicator()),
      );
    }
    final money = d['scope'] == 'full' && (d['statements'] != null);
    final profiles = jsonList(d['profiles']);
    final links = jsonList(d['links']);
    final products = {for (final p in jsonList(d['products'])) '${p['id']}': p};
    final names = {for (final p in profiles) '${p['user_id']}': '${p['display_name'] ?? s.t('pa_unnamed')}'};
    final statements = jsonList(d['statements']);
    final tabs = ['dossiers', 'produits', if (money) 'releves'];
    final Widget body = switch (_tab) {
      'produits' => _products(context, links.where((l) => l['status'] == 'proposed').toList(), products, names, money),
      'releves' => _statements(context, statements, names, d['is_admin'] == true),
      _ => _profiles(context, profiles),
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.t('pa_title'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<String>(
              segments: [for (final t in tabs) ButtonSegment(value: t, label: Text(s.t('pa_tab_$t')))],
              selected: {tabs.contains(_tab) ? _tab : 'dossiers'},
              onSelectionChanged: (v) => setState(() => _tab = v.first),
            ),
          ),
          Expanded(child: RefreshIndicator(onRefresh: _load, child: body)),
        ],
      ),
    );
  }

  Widget _profiles(BuildContext context, List<Map<String, dynamic>> profiles) {
    final s = S.of(context);
    const order = ['submitted', 'visit_planned', 'verified', 'suspended', 'draft', 'rejected'];
    final list = [...profiles]..sort((a, b) => order.indexOf('${a['status']}').compareTo(order.indexOf('${b['status']}')));
    if (list.isEmpty) return ListView(children: [EmptyState(s.t('pa_none'))]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        for (final p in list)
          Card(
            key: Key('pa-prof-${p['user_id']}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${p['display_name'] ?? s.t('pa_unnamed')}', style: Theme.of(context).textTheme.titleSmall),
                  Text([
                    s.has('pa_st_${p['status']}') ? s.t('pa_st_${p['status']}') : '${p['status']}',
                    if ('${p['city'] ?? ''}'.isNotEmpty) '${p['city']}',
                  ].join(' · ')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (['submitted', 'visit_planned'].contains(p['status'])) ...[
                        FilledButton(key: Key('pa-verify-${p['user_id']}'), onPressed: _busy ? null : () => _review(p, 'verified'), child: Text(s.t('pa_dec_verified'))),
                        OutlinedButton(onPressed: _busy ? null : () => _review(p, 'rejected'), child: Text(s.t('pa_dec_rejected'))),
                      ],
                      if (p['status'] == 'verified')
                        OutlinedButton(key: Key('pa-suspend-${p['user_id']}'), onPressed: _busy ? null : () => _review(p, 'suspended'), child: Text(s.t('pa_dec_suspended'))),
                      if (p['status'] == 'suspended')
                        FilledButton(onPressed: _busy ? null : () => _review(p, 'reinstated'), child: Text(s.t('pa_dec_reinstated'))),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _products(BuildContext context, List<Map<String, dynamic>> pending, Map<String, Map<String, dynamic>> products,
      Map<String, String> names, bool money) {
    final s = S.of(context);
    if (pending.isEmpty) return ListView(children: [EmptyState(s.t('pa_noProducts'))]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        for (final l in pending)
          Builder(builder: (context) {
            final p = products['${l['product_id']}'] ?? const <String, dynamic>{};
            final name = '${p['name'] ?? l['product_id']}';
            return Card(
              key: Key('pa-prod-${l['product_id']}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleSmall),
                    Text('${names['${l['producer_id']}'] ?? ''} · ${s.t('pa_proposed', {'price': fcfa(context, (l['proposed_price_xof'] as num?)?.toInt())})}'),
                    const SizedBox(height: 8),
                    if (money)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton(key: Key('pa-approve-${l['product_id']}'), onPressed: _busy ? null : () => _approveProduct(l, name), child: Text(s.t('pa_approve'))),
                          OutlinedButton(onPressed: _busy ? null : () => _productOther(l, 'changes'), child: Text(s.t('pa_prod_changes'))),
                          TextButton(onPressed: _busy ? null : () => _productOther(l, 'reject'), child: Text(s.t('pa_prod_reject'))),
                        ],
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _statements(BuildContext context, List<Map<String, dynamic>> statements, Map<String, String> names, bool admin) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('pa-issue'),
            onPressed: _busy ? null : () => _run('producerIssueStatements', {}),
            icon: const Icon(Icons.receipt_long),
            label: Text(s.t('pa_issue')),
          ),
        ),
        const SizedBox(height: 8),
        if (statements.isEmpty)
          EmptyState(s.t('pa_noStatements'))
        else
          ListGroup(
            children: [
              for (final st in statements)
                CompactTile(
                  key: Key('pa-st-${st['id']}'),
                  icon: st['status'] == 'paid' ? Icons.check_circle_outline : Icons.receipt_outlined,
                  title: '${st['code'] ?? ''} · ${names['${st['producer_id']}'] ?? ''}',
                  subtitle: [
                    fcfa(context, (st['net_xof'] as num?)?.toInt()),
                    s.has('pa_sst_${st['status']}') ? s.t('pa_sst_${st['status']}') : '${st['status']}',
                    if ('${st['payment_ref'] ?? ''}'.isNotEmpty) '${st['payment_ref']}',
                  ].join(' · '),
                  trailing: st['status'] == 'issued'
                      ? PopupMenuButton<String>(
                          key: Key('pa-st-menu-${st['id']}'),
                          onSelected: (v) => v == 'pay' ? _pay(st) : _cancelStatement(st),
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'pay', child: Text(s.t('pa_paid'))),
                            if (admin) PopupMenuItem(value: 'cancel', child: Text(s.t('pa_cancelStatement'))),
                          ],
                        )
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}
