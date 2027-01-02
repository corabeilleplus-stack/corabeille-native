// Espace du producteur partenaire dans l'application (propriétaire, 09/12/2026 : chaque profil
// dans l'application, sans renvoi vers le site). Mêmes fonctions que /producteur du site :
// producerHome (produits, retraits, ventes, relevés, mouvements), producerSetAvailable,
// producerWithdrawProduct, producerMarkReady, producerConfirmCollection (code du livreur à
// 6 chiffres) puis producerPickupHandover (code à donner au livreur), producerThread /
// producerMessagePost (messages avec l'équipe, annonces). Le serveur vérifie que le compte est
// bien celui du producteur. Mise à jour toutes les 30 s et au retour dans l'application.
import 'producer_taxes.dart';
import 'fees.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/chat_files.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../ui/dashboard.dart';
import '../core/live_sync.dart';
import 'notifications_screen.dart' show NotificationBell;
import 'guide_screen.dart' show HelpButton;
import 'producer_docs.dart';
import 'producer_lives.dart';
import 'producer_onboarding.dart';
import 'producer_manager.dart';
import 'producer_product_form.dart';


/// Part du producteur : prix moins la commission de la catégorie (même calcul que le site).
({num pct, int fee, int net}) producerShare(
  num? price,
  String? category,
  Map<String, dynamic> commission,
) {
  final pct = num.tryParse('${commission[category] ?? 0}') ?? 0;
  final p = (price ?? 0).toInt();
  final fee = (p * pct / 100).round();
  return (pct: pct, fee: fee, net: p - fee);
}

class ProducerSpace extends StatefulWidget {
  const ProducerSpace({super.key, this.poll = true});
  final bool poll;
  @override
  State<ProducerSpace> createState() => _ProducerSpaceState();
}

class _ProducerSpaceState extends State<ProducerSpace>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _d;
  Object? _error;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_load());
      if (widget.poll) {
        _timer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (appInForeground()) _load();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('producerHome'));
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && _d == null) setState(() => _error = e);
    }
  }

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  /// Action du producteur ; rend la réponse du serveur, ou null en cas d'échec (message affiché).
  Future<dynamic> _act(
    String fn,
    Map<String, dynamic> body, {
    String? done,
  }) async {
    setState(() => _busy = true);
    try {
      final r = await AppScope.of(context).api.fn(fn, body);
      if (mounted) Haptics.success(context);
      if (done != null && mounted) _say(done);
      unawaited(_load());
      return r ?? true;
    } catch (e) {
      if (mounted) _say(errorText(context, e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final toPrepare = jsonList(
      d?['pickups'],
    ).where((p) => p['status'] == 'to_prepare').length;
    // Dossier pas encore vérifié : étapes et formulaire, sans les onglets (comme le site).
    final profileStatus = '${jsonMap(d?['profile'])['status'] ?? 'draft'}';
    if (d != null && jsonMap(d['settings'])['enabled'] == true && profileStatus != 'verified') {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('space_producteur')), actions: const [HelpButton(), NotificationBell()]),
        body: RefreshIndicator(onRefresh: _load, child: ProducerOnboarding(data: d, onChanged: _load)),
      );
    }
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('space_producteur')),
          actions: const [HelpButton(), NotificationBell()],
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: s.t('pr_home')),
              Tab(text: s.t('pr_products')),
              Tab(
                child: toPrepare == 0
                    ? Text(s.t('pr_pickups'))
                    : Badge(
                        label: Text('$toPrepare'),
                        child: Text(s.t('pr_pickups')),
                      ),
              ),
              Tab(text: s.t('pr_money')),
              Tab(text: s.t('pr_messages')),
              Tab(text: s.t('pr_profile')),
              Tab(text: s.t('pmg_tab')),
            ],
          ),
        ),
        body: _error != null
            ? Center(child: ErrorState(_error!, onRetry: _load))
            : d == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _refresh(_home(context, d)),
                  _refresh(_products(context, d)),
                  _refresh(_pickups(context, d)),
                  _refresh(_money(context, d)),
                  const ProducerMessages(),
                  ProducerProfileTab(data: d, onChanged: _load),
                  ProducerGestionTab(products: jsonList(d['products'])),
                ],
              ),
      ),
    );
  }

  Widget _refresh(Widget list) =>
      RefreshIndicator(onRefresh: _load, child: list);

  /// Accueil (10/12/2026, règles de mise en page) : chiffres en petites cartes, actions rapides
  /// vers les onglets, « À traiter » sans les rubriques vides ; sur grand écran, deux colonnes.
  Widget _home(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final products = jsonList(d['products']);
    final pickups = jsonList(d['pickups']);
    final statements = jsonList(d['statements']);
    final enabled = jsonMap(d['settings'])['enabled'] == true;
    final profile = jsonMap(d['profile']);
    final toPay = statements
        .where((x) => x['status'] == 'issued')
        .fold<int>(0, (a, x) => a + ((x['net_xof'] as num?)?.toInt() ?? 0));
    final toPrepare = pickups.where((p) => p['status'] == 'to_prepare').toList();
    final changes = products.where((p) => p['status'] == 'changes_requested').toList();
    final pending = products.where((p) => p['status'] == 'proposed' || p['status'] == 'changes_requested').length;
    void tab(int i) => DefaultTabController.of(context).animateTo(i);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ('${profile['display_name'] ?? profile['name'] ?? ''}'.isNotEmpty)
          Text('${profile['display_name'] ?? profile['name']}', style: t.headlineSmall),
        Text(s.t('role_producer'), style: t.titleSmall?.copyWith(color: goldText(context))),
        if (!enabled) ...[
          const SizedBox(height: 12),
          ListGroup(children: [CompactTile(icon: Icons.info_outline, title: s.t('producerClosed'))]),
        ],
        if (profile.isNotEmpty && profile['status'] != null && profile['status'] != 'verified') ...[
          const SizedBox(height: 12),
          ListGroup(
            children: [
              CompactTile(
                icon: Icons.assignment_outlined,
                title: s.t('pr_dossier', {'status': '${profile['status']}'}),
                subtitle: s.t('pr_dossierHint'),
              ),
            ],
          ),
        ],
      ],
    );
    final kpis = KpiGrid(
      items: [
        Kpi(
          id: 'products',
          label: s.t('producerProducts'),
          value: '${products.where((p) => p['status'] == 'approved').length}',
          icon: Icons.storefront_outlined,
          onTap: () => tab(1),
        ),
        Kpi(id: 'pending', label: s.t('producerPending'), value: '$pending', icon: Icons.hourglass_top, urgent: changes.isNotEmpty, onTap: () => tab(1)),
        Kpi(id: 'pickups', label: s.t('producerPickups'), value: '${toPrepare.length}', icon: Icons.inventory_2_outlined, urgent: toPrepare.isNotEmpty, onTap: () => tab(2)),
        Kpi(id: 'statements', label: s.t('producerStatements'), value: fcfa(context, toPay), icon: Icons.payments_outlined, onTap: () => tab(3)),
      ],
    );
    final actions = ActionGrid(
      actions: [
        QuickAction(id: 'pickups', icon: Icons.inventory_2_outlined, label: s.t('pr_pickups'), onTap: () => tab(2)),
        QuickAction(id: 'products', icon: Icons.storefront_outlined, label: s.t('pr_products'), onTap: () => tab(1)),
        QuickAction(id: 'money', icon: Icons.account_balance_wallet_outlined, label: s.t('pr_money'), onTap: () => tab(3)),
        QuickAction(id: 'messages', icon: Icons.forum_outlined, label: s.t('pr_messages'), onTap: () => tab(4)),
      ],
    );
    final todo = (toPrepare.isEmpty && changes.isEmpty)
        ? ListGroup(children: [CompactTile(key: const Key('pr-todo-empty'), icon: Icons.check_circle_outline, title: s.t('pr_allDone'))])
        : ListGroup(
            children: [
              for (final p in toPrepare.take(5))
                CompactTile(
                  key: Key('pr-todo-pickup-${p['id']}'),
                  icon: Icons.inventory_2_outlined,
                  title: s.t('pr_todoPickup'),
                  subtitle: [
                    for (final it in jsonList(p['items']).take(3)) '${it['qty'] ?? ''} × ${it['name'] ?? ''}',
                  ].join(', '),
                  onTap: () => tab(2),
                ),
              for (final p in changes.take(5))
                CompactTile(
                  icon: Icons.edit_note,
                  title: s.t('pr_todoChanges'),
                  subtitle: '${jsonMap(p['product'])['name'] ?? ''}',
                  onTap: () => tab(1),
                ),
            ],
          );
    return LayoutBuilder(
      builder: (context, c) {
        final left = <Widget>[SectionTitle(s.t('pr_figures')), kpis, SectionTitle(s.t('qa_title')), actions];
        final names = {for (final p in products) '${p['product_id']}': '${jsonMap(p['product'])['name'] ?? ''}'};
        final right = <Widget>[
          SectionTitle(s.t('staffTodayTodo')),
          todo,
          const ProducerDocsSection(),
          const ProducerLivesSection(),
          const ProducerReferralSection(),
          ProducerDirectSection(names: names),
        ];
        if (c.maxWidth >= 900) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              header,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                  const SizedBox(width: 24),
                  Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
                ],
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [header, left[0], left[1], ...right, left[2], left[3]],
        );
      },
    );
  }

  Future<void> _openForm(Map<String, dynamic> d, Map<String, dynamic>? item) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ProducerProductForm(data: d, item: item)));
    if (ok == true) await _load();
  }

  Widget _products(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final items = jsonList(d['products']);
    final commission = jsonMap(jsonMap(d['settings'])['commission']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('pr-propose'),
            onPressed: () => _openForm(d, null),
            icon: const Icon(Icons.add),
            label: Text(s.t('ppf_propose')),
          ),
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          EmptyState(s.t('pr_noProducts'), icon: Icons.spa_outlined),
        for (final p in items)
          _ProductCard(p: p, commission: commission, busy: _busy, act: _act, onEdit: () => _openForm(d, p)),
      ],
    );
  }

  Widget _pickups(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final items = jsonList(
      d['pickups'],
    ).where((p) => p['status'] != 'collected').toList();
    final done = jsonList(
      d['pickups'],
    ).where((p) => p['status'] == 'collected').take(10).toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (items.isEmpty)
          EmptyState(s.t('pr_noPickups'), icon: Icons.inventory_2_outlined),
        for (final p in items) _PickupCard(p: p, busy: _busy, act: _act),
        if (done.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            s.t('pr_pickupsDone'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final p in done)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle_outline),
              title: Text(
                [
                  for (final i in jsonList(p['items']))
                    '${i['name'] ?? ''} × ${i['qty'] ?? 0}',
                ].join(', '),
              ),
              subtitle: Text(
                dateTime(
                  context,
                  DateTime.tryParse(
                    '${p['collected_at'] ?? p['created_at'] ?? ''}',
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _money(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final statements = jsonList(d['statements']);
    final sales = jsonList(d['sales']);
    final every = jsonMap(d['settings'])['statement_days'] ?? 7;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(s.t('pr_every', {'n': '$every'}), style: t.bodySmall),
        const SizedBox(height: 8),
        Text(s.t('pr_statements'), style: t.titleMedium),
        if (statements.isEmpty)
          Text(s.t('pr_noStatements'), style: t.bodySmall),
        for (final x in statements)
          Card(
            child: ListTile(
              key: Key('pr-st-${x['id']}'),
              title: Text(
                '${x['code'] ?? ''} · ${fcfa(context, (x['net_xof'] as num?)?.toInt())}',
              ),
              subtitle: Text(
                [
                  dateTime(
                    context,
                    DateTime.tryParse('${x['issued_at'] ?? ''}'),
                    time: false,
                  ),
                  s.t('pr_lines', {'n': '${x['lines_count'] ?? 0}'}),
                  if (x['status'] == 'paid')
                    s.t('pr_paidOn', {
                      'date': dateTime(
                        context,
                        DateTime.tryParse('${x['paid_at'] ?? ''}'),
                        time: false,
                      ),
                    }),
                  if ('${x['payment_ref'] ?? ''}'.isNotEmpty)
                    '${x['payment_ref']}',
                ].join(' · '),
              ),
              trailing: Text(
                s.has('pr_st_${x['status']}')
                    ? s.t('pr_st_${x['status']}')
                    : '${x['status']}',
                style: TextStyle(
                  color: x['status'] == 'paid' ? Status.success(context) : null,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text(s.t('pr_sales'), style: t.titleMedium),
        if (sales.isEmpty) Text(s.t('pr_noSales'), style: t.bodySmall),
        for (final x in sales.take(50))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              '${_nameOf(d, '${x['product_id']}')} × ${x['qty'] ?? 0}',
            ),
            subtitle: Text(
              dateTime(context, DateTime.tryParse('${x['created_at'] ?? ''}')),
            ),
            trailing: Text(fcfa(context, (x['net_xof'] as num?)?.toInt())),
          ),
        // Frais de CORABEILLE (0180) : retenus sur le prochain versement.
        const ProducerFeesSection(),
        // Mes taxes (0192) : retenues, reversements mensuels et quittances de la DGI.
        const MyTaxesSection(),
      ],
    );
  }

  String _nameOf(Map<String, dynamic> d, String productId) {
    for (final p in jsonList(d['products'])) {
      if ('${p['product_id']}' == productId) {
        return '${jsonMap(p['product'])['name'] ?? ''}';
      }
    }
    return '';
  }
}

typedef _Act =
    Future<dynamic> Function(
      String fn,
      Map<String, dynamic> body, {
      String? done,
    });

class _ProductCard extends StatefulWidget {
  const _ProductCard({
    required this.p,
    required this.commission,
    required this.busy,
    required this.act,
    required this.onEdit,
  });
  final Map<String, dynamic> p;
  final Map<String, dynamic> commission;
  final bool busy;
  final _Act act;
  final VoidCallback onEdit;
  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  late final _qty = TextEditingController(
    text:
        '${jsonMap(widget.p['product'])['stock'] ?? widget.p['declared_qty'] ?? 0}',
  );

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p;
    final prod = jsonMap(p['product']);
    final status = '${p['status']}';
    final price = (prod['price_xof'] ?? p['proposed_price_xof']) as num?;
    final share = producerShare(price, '${p['category']}', widget.commission);
    final images = prod['images'] is List ? prod['images'] as List : const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (images.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.m),
                    child: NetImage('${images.first}', width: 56, height: 56),
                  )
                else
                  const Icon(Icons.spa_outlined, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${prod['name'] ?? s.t('pr_product')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        s.has('pr_ps_$status') ? s.t('pr_ps_$status') : status,
                        style: TextStyle(color: goldText(context)),
                      ),
                      Text(
                        p['stock_location'] == 'depot'
                            ? s.t('pr_atDepot')
                            : s.t('pr_atHome'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              s.t('pr_share', {
                'price': fcfa(context, price?.toInt()),
                'net': fcfa(context, share.net),
                'pct': '${share.pct}',
              }),
            ),
            if (status == 'approved')
              Text(
                s.t('pr_stock', {'n': '${prod['stock'] ?? 0}'}),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if ('${p['review_note'] ?? ''}'.isNotEmpty &&
                ['changes_requested', 'rejected', 'approved'].contains(status))
              Text(s.t('pr_note', {'note': '${p['review_note']}'})),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                if (status == 'proposed' || status == 'changes_requested')
                  OutlinedButton(
                    key: Key('pr-edit-${p['product_id']}'),
                    onPressed: widget.onEdit,
                    child: Text(s.t('ppf_editBtn')),
                  ),
                if (status == 'approved' &&
                    p['stock_location'] == 'producteur') ...[
                  SizedBox(
                    width: 110,
                    child: TextField(
                      key: Key('pr-qty-${p['product_id']}'),
                      controller: _qty,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.t('pr_available'),
                      ),
                    ),
                  ),
                  FilledButton(
                    key: Key('pr-qty-save-${p['product_id']}'),
                    onPressed: widget.busy
                        ? null
                        : () {
                            final q = int.tryParse(_qty.text.trim());
                            if (q == null || q < 0 || q > 1000000) return;
                            widget.act('producerSetAvailable', {
                              'product_id': p['product_id'],
                              'qty': q,
                            }, done: s.t('pr_qtySaved'));
                          },
                    child: Text(s.t('pr_update')),
                  ),
                ],
                if (status != 'withdrawn' && status != 'rejected')
                  TextButton(
                    key: Key('pr-withdraw-${p['product_id']}'),
                    onPressed: widget.busy
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dctx) => AlertDialog(
                                content: Text(s.t('pr_withdrawAsk')),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dctx, false),
                                    child: Text(s.t('cancel')),
                                  ),
                                  FilledButton(
                                    key: const Key('pr-withdraw-ok'),
                                    onPressed: () => Navigator.pop(dctx, true),
                                    child: Text(s.t('pr_withdraw')),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await widget.act('producerWithdrawProduct', {
                                'product_id': p['product_id'],
                              }, done: s.t('pr_withdrawn'));
                            }
                          },
                    child: Text(s.t('pr_withdraw')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PickupCard extends StatefulWidget {
  const _PickupCard({required this.p, required this.busy, required this.act});
  final Map<String, dynamic> p;
  final bool busy;
  final _Act act;
  @override
  State<_PickupCard> createState() => _PickupCardState();
}

class _PickupCardState extends State<_PickupCard> {
  final _code = TextEditingController();
  String? _handover;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final s = S.of(context);
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) return;
    final r = await widget.act('producerConfirmCollection', {
      'pickup_id': widget.p['id'],
      'code': code,
    });
    if (!mounted || r == null) return;
    final m = jsonMap(r);
    if (m['ok'] == true || r == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('pr_handed'))));
      try {
        final h = jsonMap(
          await AppScope.of(
            context,
          ).api.fn('producerPickupHandover', {'pickup_id': widget.p['id']}),
        );
        if (mounted && h['code'] != null) {
          setState(() => _handover = '${h['code']}');
        }
      } catch (_) {}
    } else {
      _code.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('pr_wrongCode', {'n': '${m['attempts_left'] ?? 0}'}),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p;
    final c = jsonMap(p['collector']);
    final status = '${p['status']}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.has('pr_pk_$status') ? s.t('pr_pk_$status') : status,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              s.t('pr_requested', {
                'date': dateTime(
                  context,
                  DateTime.tryParse('${p['created_at'] ?? ''}'),
                ),
              }),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            for (final i in jsonList(p['items']))
              Text('${i['name'] ?? ''} × ${i['qty'] ?? 0}'),
            if (c.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  [
                    s.t('pr_collector', {'name': '${c['name'] ?? ''}'}),
                    if (c['distance_km'] != null) '${c['distance_km']} km',
                    if (c['eta_min'] != null)
                      s.t('pr_eta', {'n': '${c['eta_min']}'}),
                  ].join(' · '),
                ),
              ),
            if (_handover != null)
              Container(
                key: const Key('pr-handover'),
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Brand.gold, width: 2),
                  borderRadius: BorderRadius.circular(Radii.m),
                ),
                child: Column(
                  children: [
                    Text(s.t('pr_giveCode')),
                    Text(
                      _handover!,
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 6,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                if (status == 'to_prepare')
                  OutlinedButton(
                    key: Key('pr-ready-${p['id']}'),
                    onPressed: widget.busy
                        ? null
                        : () => widget.act('producerMarkReady', {
                            'pickup_id': p['id'],
                          }, done: s.t('pr_readySaved')),
                    child: Text(s.t('pr_ready')),
                  ),
                SizedBox(
                  width: 130,
                  child: TextField(
                    key: Key('pr-code-${p['id']}'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: InputDecoration(
                      labelText: s.t('pr_code'),
                      counterText: '',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                FilledButton(
                  key: Key('pr-handover-${p['id']}'),
                  onPressed: widget.busy || _code.text.trim().length != 6
                      ? null
                      : _confirm,
                  child: Text(s.t('pr_handOver')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Fil producteur ↔ équipe. Sans [producerId] : le producteur connecté ; avec : l'équipe dans le
/// fil de ce producteur (le serveur vérifie le rôle).
class ProducerMessages extends StatefulWidget {
  const ProducerMessages({super.key, this.producerId});
  final String? producerId;
  @override
  State<ProducerMessages> createState() => _ProducerMessagesState();
}

class _ProducerMessagesState extends State<ProducerMessages> {
  Map<String, dynamic> get _who => {'producer_id': ?widget.producerId};
  Map<String, dynamic>? _d;
  final _c = TextEditingController();
  bool _sending = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('producerThread', _who));
      if (mounted) setState(() => _d = d);
    } catch (_) {
      if (mounted) setState(() => _d = const {'messages': []});
    }
  }

  Future<void> _send({List<String> files = const []}) async {
    final text = _c.text.trim();
    if ((text.isEmpty && files.isEmpty) || _sending) return;
    setState(() => _sending = true);
    try {
      await AppScope.of(context).api.fn('producerMessagePost', {..._who, 'body': text, 'files': files});
      _c.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final msgs = jsonList(d['messages']);
    final ann = jsonList(d['announcements']);
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final a in ann.take(3))
                  Card(
                    color: Brand.gold.withValues(alpha: 0.12),
                    child: ListTile(
                      leading: const Icon(Icons.campaign_outlined),
                      title: Text('${a['title'] ?? ''}'),
                      subtitle: Text('${a['body'] ?? ''}'),
                    ),
                  ),
                if (msgs.isEmpty)
                  EmptyState(
                    s.t('pr_noMessages'),
                    icon: Icons.chat_bubble_outline,
                  ),
                for (final m in msgs)
                  Align(
                    alignment: m['mine'] == true
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Card(
                      color: m['mine'] == true
                          ? Brand.gold.withValues(alpha: 0.2)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ('${m['body'] ?? ''}'.isNotEmpty)
                              Text('${m['body']}'),
                            for (final f in jsonList(m['files']))
                              if (f['url'] != null && f['pdf'] != true)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: NetImage(
                                    '${f['url']}',
                                    width: 180,
                                    height: 140,
                                  ),
                                ),
                            Text(
                              dateTime(
                                context,
                                DateTime.tryParse('${m['created_at'] ?? ''}'),
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              children: [
                IconButton(
                  key: const Key('pr-attach'),
                  tooltip: s.t('up_addPhoto'),
                  onPressed: _sending
                      ? null
                      : () async {
                          final api = AppScope.of(context).api;
                          try {
                            final path = await attachChatPhoto(context, api, 'producerChatUpload', _who);
                            if (path != null) await _send(files: [path]);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
                            }
                          }
                        },
                  icon: const Icon(Icons.add_a_photo_outlined),
                ),
                Expanded(
                  child: TextField(
                    key: const Key('pr-msg-input'),
                    controller: _c,
                    maxLength: 2000,
                    decoration: InputDecoration(
                      hintText: s.t('pr_write'),
                      counterText: '',
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                IconButton(
                  key: const Key('pr-msg-send'),
                  tooltip: S.of(context).t('ms_send'),
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
