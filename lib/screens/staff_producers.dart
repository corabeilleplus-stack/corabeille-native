// Producteurs côté équipe dans l'application (propriétaire, 10/12/2026 : finir les écrans d'équipe
// encore partiels). Mêmes fonctions et mêmes règles que /admin/producteurs du site :
// producersBoard (dossiers, produits proposés, relevés ; vue sans argent pour les opérations),
// producerReview (valider, refuser, suspendre, rétablir un producteur), producerReviewProduct
// (accepter avec le prix de vente, demander des changements, refuser), producerIssueStatements
// (émettre les relevés dus), producerPayStatement (relevé payé, avec la référence),
// producerCancelStatement (annuler avec motif). Administration, boutique, opérations ; l'argent :
// administration et boutique (le serveur vérifie).
import 'staff_producer_fiscal.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';
import 'staff_producer_dossier.dart';
import 'staff_producer_direct.dart';
import 'staff_producer_messages.dart';
import 'staff_producer_stock.dart';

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
    final field = d['scope'] == 'field';
    final admin = d['is_admin'] == true;
    final tabs = ['dossiers', if (!field) 'produits', 'depots', 'colis', 'messages', 'verifications', if (money) 'releves', if (admin) 'fiscalite', if (admin) 'preuves'];
    final Widget body = switch (_tab) {
      'produits' => _products(context, links.where((l) => l['status'] == 'proposed').toList(), products, names, money),
      'depots' => ProducerDepositsTab(board: d, onChanged: _load),
      'colis' => ProducerPickupsTab(board: d),
      'messages' => ProducerInboxTab(board: d),
      'verifications' => DirectChecksTab(board: d),
      'releves' => _statements(context, statements, names, d['is_admin'] == true),
      // Administrateur seulement (0178, 0179) : le serveur refuse tout autre rôle.
      'fiscalite' when admin => const FiscalAdminTab(),
      'preuves' when admin => ProofAdminTab(profiles: profiles),
      _ => _profiles(context, profiles),
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.t('pa_title'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<String>(
              segments: [for (final t in tabs) ButtonSegment(value: t, label: Text(s.t('pa_tab_$t')))],
              selected: {tabs.contains(_tab) ? _tab : 'dossiers'},
              onSelectionChanged: (v) => setState(() => _tab = v.first),
              ),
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
                  InkWell(
                    key: Key('pa-open-${p['user_id']}'),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProducerDossierScreen(producerId: '${p['user_id']}')));
                      if (mounted) await _load();
                    },
                    child: Row(children: [
                      Expanded(child: Text('${p['display_name'] ?? s.t('pa_unnamed')}', style: Theme.of(context).textTheme.titleSmall)),
                      const Icon(Icons.chevron_right),
                    ]),
                  ),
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
                      TextButton.icon(
                        key: Key('pa-docs-${p['user_id']}'),
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => ProducerDocsStaffSheet(producerId: '${p['user_id']}', name: '${p['display_name'] ?? ''}'),
                        ),
                        icon: const Icon(Icons.folder_open_outlined),
                        label: Text(s.t('pd_title')),
                      ),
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

/// Pièces d'un producteur (équipe) : lecture (photo ou PDF), acceptation ou refus motivé par
/// l'administration ou les opérations (producerDocsStaff, producerDocReview).
class ProducerDocsStaffSheet extends StatefulWidget {
  const ProducerDocsStaffSheet({super.key, required this.producerId, required this.name});
  final String producerId;
  final String name;
  @override
  State<ProducerDocsStaffSheet> createState() => _ProducerDocsStaffSheetState();
}

class _ProducerDocsStaffSheetState extends State<ProducerDocsStaffSheet> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;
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
      final r = jsonMap(await AppScope.of(context).api.fn('producerDocsStaff', {'producer_id': widget.producerId}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _decide(Map<String, dynamic> doc, String decision) async {
    final s = S.of(context);
    String? note;
    if (decision == 'rejected') {
      note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(title: s.t('fl_docReject'), keyPrefix: 'pa-doc'),
      );
      if (note == null || note.isEmpty || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('producerDocReview', {'id': doc['id'], 'decision': decision, 'note': ?note});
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
    final d = _d;
    final docs = jsonList(d?['documents']);
    final review = d?['can_review'] == true;
    final missing = ((jsonMap(d?['compliance'])['missing'] as List?) ?? const []).map((e) => s.has('pd_k_$e') ? s.t('pd_k_$e') : '$e').toList();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: _error != null
            ? Center(child: ErrorState(_error!, onRetry: _load))
            : d == null
                ? const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      Text('${s.t('pd_title')} · ${widget.name}', style: Theme.of(context).textTheme.titleMedium),
                      if (missing.isNotEmpty) Text(s.t('pa_docsMissing', {'list': missing.join(', ')})),
                      if (docs.isEmpty) EmptyState(s.t('fl_noDocs')),
                      for (final doc in docs)
                        Card(
                          key: Key('pa-doc-${doc['id']}'),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.has('pd_k_${doc['kind']}') ? s.t('pd_k_${doc['kind']}') : '${doc['kind']}',
                                    style: Theme.of(context).textTheme.titleSmall),
                                Text([
                                  if ('${doc['label'] ?? ''}'.isNotEmpty) '${doc['label']}',
                                  {'approved': s.t('cd_s_valid'), 'pending': s.t('cd_s_pending'), 'rejected': s.t('cd_s_rejected')}['${doc['status']}'] ??
                                      '${doc['status']}',
                                  if (doc['expires_at'] != null) s.t('cd_until', {'date': '${doc['expires_at']}'}),
                                  if ('${doc['review_note'] ?? ''}'.isNotEmpty) '${doc['review_note']}',
                                ].join(' · ')),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if ('${doc['url'] ?? ''}'.startsWith('https://'))
                                      TextButton.icon(
                                        onPressed: () => openDoc(context, '${doc['url']}'),
                                        icon: const Icon(Icons.visibility_outlined),
                                        label: Text(s.t('fl_docOpen')),
                                      ),
                                    if (review && doc['status'] == 'pending') ...[
                                      FilledButton.tonal(
                                        key: Key('pa-doc-ok-${doc['id']}'),
                                        onPressed: _busy ? null : () => _decide(doc, 'approved'),
                                        child: Text(s.t('fl_docValidate')),
                                      ),
                                      TextButton(
                                        key: Key('pa-doc-no-${doc['id']}'),
                                        onPressed: _busy ? null : () => _decide(doc, 'rejected'),
                                        child: Text(s.t('fl_docReject')),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}
