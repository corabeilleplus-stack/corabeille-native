// Espace membre dans l'application native (parité avec /membre du site, 27/12/2026) : mêmes fonctions du serveur.
//  • MyAddressesScreen : adresses de livraison (10 au plus, une par défaut) — memberAddresses/Save/Delete.
//  • MyFavoritesScreen : produits, formations et événements suivis — memberFavorites/FavoriteSet.
//  • MyLoyaltyScreen   : points, niveau, bons, échange de points — memberLoyalty/LoyaltyRedeem.
//  • MyPaymentsScreen  : paiements, remboursements, reste à payer, factures normalisées — memberPayments.
//  • MySubscriptionsScreen : produits livrés à un rythme choisi, échéance payée à la caisse avec la remise.
//  • MyRequestsScreen / MyRequestScreen : demandes à l'équipe (pièces jointes), fil des réponses, note.
//  • MyReferralScreen  : code et lien de parrainage, filleuls (jamais leur identité), code d'un parrain.
// Réservé au profil membre (le serveur refuse les autres profils : « member_profile_only »).
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../models.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v');
void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Écran qui charge une fonction du serveur et affiche son résultat (rechargement par glissement).
abstract class _Loader extends StatefulWidget {
  const _Loader({super.key});
}

abstract class _LoaderState<T extends _Loader> extends State<T> {
  Map<String, dynamic>? data;
  Object? error;
  bool _started = false;
  String get fnName;
  String get title;
  Widget body(BuildContext context, Map<String, dynamic> d);
  Widget? fab(BuildContext context) => null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(load());
    }
  }

  Future<void> load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fnName, {}));
      if (mounted) setState(() => (data = r, error = null));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<bool> act(String name, Map<String, dynamic> payload, {String? done}) async {
    try {
      await AppScope.of(context).api.fn(name, payload);
      if (mounted && done != null) _snack(context, S.of(context).t(done));
      await load();
      return true;
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).t(title))),
      floatingActionButton: d == null ? null : fab(context),
      body: error != null
          ? Center(child: ErrorState(error!, onRetry: load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: load, child: body(context, d)),
    );
  }
}

// ── Adresses ────────────────────────────────────────────────────────────────────────────────────────────────
class MyAddressesScreen extends _Loader {
  const MyAddressesScreen({super.key});
  @override
  State<MyAddressesScreen> createState() => _MyAddressesState();
}

class _MyAddressesState extends _LoaderState<MyAddressesScreen> {
  @override
  String get fnName => 'memberAddresses';
  @override
  String get title => 'ms_addresses';

  Future<void> _edit(Map<String, dynamic>? a) async {
    final v = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _AddressDialog(initial: a));
    if (v == null) return;
    await act('memberAddressSave', {'id': a?['id'], 'values': v}, done: 'ms_saved');
  }

  @override
  Widget? fab(BuildContext context) {
    final list = jsonList(data?['addresses']);
    if (list.length >= asInt(data?['limit'] ?? 10)) return null;
    return FloatingActionButton.extended(
      key: const Key('ms-addr-add'),
      onPressed: () => _edit(null),
      icon: const Icon(Icons.add_location_alt_outlined),
      label: Text(S.of(context).t('ms_addrAdd')),
    );
  }

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final list = jsonList(d['addresses']);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Text(s.t('ms_addrHint', {'n': '${asInt(d['limit'] ?? 10)}'}), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      if (list.isEmpty) EmptyState(s.t('ms_addrNone'), icon: Icons.location_on_outlined),
      if (list.isNotEmpty)
        ListGroup(children: [
          for (final a in list)
            CompactTile(
              key: Key('ms-addr-${a['id']}'),
              icon: a['is_default'] == true ? Icons.home : Icons.location_on_outlined,
              title: '${a['label']}${a['is_default'] == true ? ' · ${s.t('ms_default')}' : ''}',
              subtitle: [a['recipient_name'], a['district'], a['city'], a['landmark'], a['details']]
                  .where((x) => '${x ?? ''}'.isNotEmpty)
                  .join(' · '),
              trailing: PopupMenuButton<String>(
                key: Key('ms-addr-menu-${a['id']}'),
                onSelected: (v) async {
                  if (v == 'edit') return _edit(a);
                  if (v == 'default') {
                    await act('memberAddressSave', {'id': a['id'], 'values': {..._fields(a), 'is_default': true}}, done: 'ms_saved');
                    return;
                  }
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(s.t('ms_addrDelete')),
                      content: Text('${a['label']}'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.t('ms_delete'))),
                      ],
                    ),
                  );
                  if (ok == true) await act('memberAddressDelete', {'id': a['id']}, done: 'ms_deleted');
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(s.t('ms_edit'))),
                  if (a['is_default'] != true) PopupMenuItem(value: 'default', child: Text(s.t('ms_makeDefault'))),
                  PopupMenuItem(value: 'delete', child: Text(s.t('ms_delete'))),
                ],
              ),
            ),
        ]),
    ]);
  }
}

const _addrKeys = ['label', 'recipient_name', 'recipient_phone', 'district', 'city', 'landmark', 'details'];

Map<String, dynamic> _fields(Map<String, dynamic> a) => {
  for (final k in _addrKeys)
    if ('${a[k] ?? ''}'.trim().isNotEmpty) k: '${a[k]}'.trim(),
  if (a['lat'] != null && a['lng'] != null) ...{'lat': a['lat'], 'lng': a['lng']},
};

class _AddressDialog extends StatefulWidget {
  const _AddressDialog({this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  late final Map<String, TextEditingController> _c = {
    for (final k in _addrKeys) k: TextEditingController(text: '${widget.initial?[k] ?? ''}'),
  };
  late bool _default = widget.initial?['is_default'] == true;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ok =>
      _c['label']!.text.trim().isNotEmpty &&
      (_c['district']!.text.trim().isNotEmpty || _c['landmark']!.text.trim().isNotEmpty || _c['details']!.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t(widget.initial == null ? 'ms_addrAdd' : 'ms_edit')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final k in _addrKeys)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  key: Key('ms-addr-$k'),
                  controller: _c[k],
                  keyboardType: k == 'recipient_phone' ? TextInputType.phone : null,
                  maxLines: k == 'details' ? 2 : 1,
                  decoration: InputDecoration(labelText: s.t('ms_a_$k')),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _default,
              onChanged: (v) => setState(() => _default = v),
              title: Text(s.t('ms_makeDefault')),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('ms-addr-save'),
          onPressed: _ok
              ? () => Navigator.pop(context, {
                  ..._fields({for (final e in _c.entries) e.key: e.value.text, 'lat': widget.initial?['lat'], 'lng': widget.initial?['lng']}),
                  'is_default': _default,
                })
              : null,
          child: Text(s.t('ms_save')),
        ),
      ],
    );
  }
}

// ── Favoris ─────────────────────────────────────────────────────────────────────────────────────────────────
class MyFavoritesScreen extends _Loader {
  const MyFavoritesScreen({super.key});
  @override
  State<MyFavoritesScreen> createState() => _MyFavoritesState();
}

class _MyFavoritesState extends _LoaderState<MyFavoritesScreen> {
  @override
  String get fnName => 'memberFavorites';
  @override
  String get title => 'ms_favorites';

  String? _route(Map<String, dynamic> f) => switch ('${f['kind']}') {
    'product' => '/fiche/produits/${f['target_id']}',
    'formation' => '/fiche/formations/${f['target_id']}',
    'event' => '/fiche/evenements/${f['target_id']}',
    _ => null,
  };

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final list = jsonList(d['favorites']);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if (list.isEmpty) EmptyState(s.t('ms_favNone'), icon: Icons.favorite_border),
      for (final kind in ['product', 'formation', 'event'])
        if (list.any((f) => f['kind'] == kind)) ...[
          SectionTitle(s.t('ms_fav_$kind')),
          ListGroup(children: [
            for (final f in list.where((f) => f['kind'] == kind))
              CompactTile(
                key: Key('ms-fav-${f['id']}'),
                icon: kind == 'product' ? Icons.shopping_bag_outlined : kind == 'formation' ? Icons.school_outlined : Icons.event_outlined,
                title: '${f['title'] ?? s.t('ms_favGone')}',
                subtitle: [
                  if (f['available'] != true) s.t('ms_unavailable'),
                  if (kind == 'product' && f['available'] == true) s.t(f['in_stock'] == true ? 'ms_inStock' : 'ms_outStock'),
                  if (f['date'] != null) dateTime(context, _date(f['date'])),
                  if ('${f['place'] ?? ''}'.isNotEmpty) '${f['place']}',
                ].join(' · '),
                onTap: f['available'] == true && _route(f) != null ? () => context.push(_route(f)!) : null,
                trailing: IconButton(
                  key: Key('ms-fav-off-${f['id']}'),
                  tooltip: s.t('ms_favRemove'),
                  icon: const Icon(Icons.favorite),
                  onPressed: () => act('memberFavoriteSet', {'kind': kind, 'target_id': '${f['target_id']}', 'on': false}),
                ),
              ),
          ]),
        ],
    ]);
  }
}

/// Cœur « Ajouter aux favoris » des fiches (produit, formation, événement). Rien pour un visiteur.
class FavoriteButton extends StatefulWidget {
  const FavoriteButton({super.key, required this.kind, required this.targetId});
  final String kind;
  final String targetId;
  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  bool? _on;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final scope = AppScope.of(context);
    if (!scope.auth.signedIn) return;
    unawaited(() async {
      try {
        final r = jsonMap(await scope.api.fn('memberFavorites', {}));
        final on = jsonList(r['favorites']).any((f) => f['kind'] == widget.kind && '${f['target_id']}' == widget.targetId);
        if (mounted) setState(() => _on = on);
      } catch (_) {
        // Profil qui n'est pas membre, ou hors ligne : pas de cœur.
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final on = _on;
    if (on == null) return const SizedBox.shrink();
    final s = S.of(context);
    return IconButton(
      key: const Key('fav-toggle'),
      tooltip: s.t(on ? 'ms_favRemove' : 'ms_favAdd'),
      icon: Icon(on ? Icons.favorite : Icons.favorite_border),
      onPressed: _busy
          ? null
          : () async {
              setState(() => _busy = true);
              try {
                await AppScope.of(context).api.fn('memberFavoriteSet', {'kind': widget.kind, 'target_id': widget.targetId, 'on': !on});
                if (mounted) setState(() => _on = !on);
              } catch (e) {
                if (context.mounted) _snack(context, errorText(context, e));
              } finally {
                if (mounted) setState(() => _busy = false);
              }
            },
    );
  }
}

// ── Fidélité ────────────────────────────────────────────────────────────────────────────────────────────────
class MyLoyaltyScreen extends _Loader {
  const MyLoyaltyScreen({super.key});
  @override
  State<MyLoyaltyScreen> createState() => _MyLoyaltyState();
}

class _MyLoyaltyState extends _LoaderState<MyLoyaltyScreen> {
  @override
  String get fnName => 'memberLoyalty';
  @override
  String get title => 'ms_loyalty';

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final redeem = jsonMap(d['redeem']);
    final balance = asInt(d['balance']);
    final step = asInt(redeem['points']);
    final min = asInt(redeem['min_points']);
    final level = jsonMap(d['level']);
    final next = jsonMap(d['next']);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if (d['enabled'] != true) Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('ms_loyaltyOff')))),
      KpiGrid(items: [
        Kpi(id: 'balance', label: s.t('ms_points'), value: '$balance', icon: Icons.stars_outlined),
        Kpi(id: 'level', label: s.t('ms_level'), value: '${level['name'] is String && '${level['name']}'.isNotEmpty ? level['name'] : level['key'] ?? '—'}', icon: Icons.workspace_premium_outlined),
      ]),
      if (next.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(s.t('ms_nextLevel', {'n': '${asInt(next['min']) - asInt(d['earned'])}'})),
        ),
      if (d['enabled'] == true && step > 0 && balance >= min && balance >= step) ...[
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('ms-redeem'),
          icon: const Icon(Icons.redeem),
          label: Text(s.t('ms_redeem', {'p': '$step', 'a': fcfa(context, asInt(redeem['voucher_xof']))})),
          onPressed: () => act('memberLoyaltyRedeem', {'points': step}, done: 'ms_redeemed'),
        ),
      ],
      SectionTitle(s.t('ms_vouchers')),
      if (jsonList(d['vouchers']).isEmpty) EmptyState(s.t('ms_noVoucher'), icon: Icons.confirmation_number_outlined),
      for (final v in jsonList(d['vouchers']))
        CompactTile(
          icon: Icons.confirmation_number_outlined,
          title: '${v['code']} · ${fcfa(context, asInt(v['remaining_xof']))}',
          subtitle: v['expires_at'] == null ? null : s.t('ms_until', {'d': dateTime(context, _date(v['expires_at']), time: false)}),
        ),
      SectionTitle(s.t('ms_history')),
      for (final h in jsonList(d['history']).take(50))
        CompactTile(
          icon: asInt(h['delta']) >= 0 ? Icons.add_circle_outline : Icons.remove_circle_outline,
          title: '${asInt(h['delta']) >= 0 ? '+' : ''}${h['delta']} · ${s.has('ms_r_${h['reason']}') ? s.t('ms_r_${h['reason']}') : h['reason']}',
          subtitle: dateTime(context, _date(h['at'])),
        ),
    ]);
  }
}

// ── Paiements ───────────────────────────────────────────────────────────────────────────────────────────────
class MyPaymentsScreen extends _Loader {
  const MyPaymentsScreen({super.key});
  @override
  State<MyPaymentsScreen> createState() => _MyPaymentsState();
}

class _MyPaymentsState extends _LoaderState<MyPaymentsScreen> {
  @override
  String get fnName => 'memberPayments';
  @override
  String get title => 'ms_payments';

  void _open(dynamic url) {
    final u = '${url ?? ''}';
    final m = RegExp(r'^/membre/commandes/(.+)$').firstMatch(u);
    if (m != null) {
      context.push('/commandes/${m.group(1)}');
    } else if (u == '/membre/formations') {
      context.push('/mes-inscriptions');
    }
  }

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final pending = jsonList(d['pending']);
    final payments = jsonList(d['payments']);
    final refunds = jsonList(d['refunds']);
    final invoices = jsonList(d['invoices']);
    String kind(dynamic k) => s.has('ms_k_$k') ? s.t('ms_k_$k') : '$k';
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if (pending.isNotEmpty) ...[
        SectionTitle(s.t('ms_pending')),
        for (final p in pending)
          CompactTile(
            icon: Icons.schedule,
            title: '${kind(p['kind'])} · ${p['label'] ?? ''}',
            subtitle: [fcfa(context, asInt(p['amount_xof'])), if (p['due_at'] != null) s.t('ms_dueAt', {'d': dateTime(context, _date(p['due_at']), time: false)})].join(' · '),
            onTap: () => _open(p['url']),
          ),
      ],
      SectionTitle(s.t('ms_paid')),
      if (payments.isEmpty) EmptyState(s.t('ms_noPayment'), icon: Icons.payments_outlined),
      for (final p in payments)
        CompactTile(
          key: Key('ms-pay-${p['kind']}-${p['at']}'),
          icon: Icons.payments_outlined,
          title: '${kind(p['kind'])} · ${p['label'] ?? ''}${p['number'] != null ? ' (${p['number']})' : ''}',
          subtitle: [fcfa(context, asInt(p['amount_xof'])), dateTime(context, _date(p['at'])), if (p['method'] != null) '${p['method']}'].join(' · '),
          onTap: () => _open(p['url']),
        ),
      if (refunds.isNotEmpty) ...[
        SectionTitle(s.t('ms_refunds')),
        for (final r in refunds)
          CompactTile(
            icon: Icons.undo,
            title: '${r['number'] ?? ''} · ${s.has('ms_rf_${r['state']}') ? s.t('ms_rf_${r['state']}') : r['state']}',
            subtitle: [if (r['amount_xof'] != null) fcfa(context, asInt(r['amount_xof'])), dateTime(context, _date(r['at']))].join(' · '),
            onTap: () => _open(r['url']),
          ),
      ],
      if (invoices.isNotEmpty) ...[
        SectionTitle(s.t('ms_invoices')),
        for (final f in invoices)
          CompactTile(
            icon: Icons.receipt_long_outlined,
            title: '${f['label'] ?? ''} · ${fcfa(context, asInt(f['amount_xof']))}${f['test'] == true ? ' · ${s.t('ms_test')}' : ''}',
            subtitle: [
              s.t(f['status'] == 'confirmed' ? 'ms_invConfirmed' : 'ms_invPending'),
              if (f['code'] != null) '${f['code']}',
              dateTime(context, _date(f['at'])),
            ].join(' · '),
          ),
      ],
    ]);
  }
}

// ── Abonnements ─────────────────────────────────────────────────────────────────────────────────────────────
const _rhythms = ['week', '2weeks', 'month', '2months', '3months'];

class MySubscriptionsScreen extends _Loader {
  const MySubscriptionsScreen({super.key});
  @override
  State<MySubscriptionsScreen> createState() => _MySubscriptionsState();
}

class _MySubscriptionsState extends _LoaderState<MySubscriptionsScreen> {
  @override
  String get fnName => 'memberSubscriptions';
  @override
  String get title => 'ms_subscriptions';

  Future<void> _edit(Map<String, dynamic>? sub) async {
    final v = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => _SubscriptionForm(data: data!, initial: sub)),
    );
    if (v != null) await act('memberSubscriptionSave', {'id': sub?['id'], ...v}, done: 'ms_saved');
  }

  /// Échéance : produits disponibles mis au panier, puis la caisse avec la remise de l'abonnement.
  Future<void> _pay(Map<String, dynamic> sub) async {
    final s = S.of(context);
    final scope = AppScope.of(context);
    try {
      final c = jsonMap(await scope.api.fn('memberSubscriptionCart', {'id': sub['id']}));
      final ok = jsonList(c['items']).where((i) => i['status'] == 'ok').toList();
      if (!mounted) return;
      if (ok.isEmpty) return _snack(context, s.t('ms_subNothing'));
      if (ok.length < jsonList(c['items']).length) _snack(context, s.t('ms_subSomeMissing'));
      scope.cart.clear();
      for (final i in ok) {
        final p = jsonMap(i['product']);
        scope.cart.add(
          Item(type: ContentType.produits, id: '${p['id']}', title: '${p['name']}', priceXof: asIntOrNull(p['price']), image: (p['images'] is List && (p['images'] as List).isNotEmpty) ? '${(p['images'] as List).first}' : null),
          asInt(i['quantity']),
        );
      }
      if (mounted) unawaited(context.push('/caisse?abonnement=${sub['id']}'));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget? fab(BuildContext context) => data?['enabled'] == true
      ? FloatingActionButton.extended(
          key: const Key('ms-sub-new'),
          onPressed: () => _edit(null),
          icon: const Icon(Icons.autorenew),
          label: Text(S.of(context).t('ms_subNew')),
        )
      : null;

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final subs = jsonList(d['subscriptions']);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      if (d['enabled'] != true) Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('ms_subOff')))),
      if (d['enabled'] == true && asInt(d['discount_pct']) > 0) Text(s.t('ms_subDiscount', {'p': '${d['discount_pct']}'})),
      if (subs.isEmpty) EmptyState(s.t('ms_subNone'), icon: Icons.autorenew),
      for (final sub in subs)
        Card(
          key: Key('ms-sub-${sub['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                '${s.t('ms_rh_${sub['rhythm']}')} · ${s.has('ms_ss_${sub['status']}') ? s.t('ms_ss_${sub['status']}') : sub['status']}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final i in jsonList(sub['items'])) Text('${i['quantity']} × ${i['name'] ?? i['product_id']}${i['available'] == false ? ' (${s.t('ms_unavailable')})' : ''}'),
              if (sub['next_due'] != null) Text(s.t('ms_nextDue', {'d': dateTime(context, _date(sub['next_due']), time: false)})),
              if (sub['paused_until'] != null) Text(s.t('ms_pausedUntil', {'d': dateTime(context, _date(sub['paused_until']), time: false)})),
              if (sub['status'] != 'stopped')
                Wrap(spacing: 8, children: [
                  if (sub['status'] == 'active' && sub['pending_order_id'] == null)
                    FilledButton(key: Key('ms-sub-pay-${sub['id']}'), onPressed: () => _pay(sub), child: Text(s.t('ms_subPay'))),
                  TextButton(onPressed: () => _edit(sub), child: Text(s.t('ms_edit'))),
                  if (sub['status'] == 'active') TextButton(onPressed: () => act('memberSubscriptionAction', {'id': sub['id'], 'action': 'skip'}, done: 'ms_saved'), child: Text(s.t('ms_subSkip'))),
                  if (sub['status'] == 'active') TextButton(onPressed: () => act('memberSubscriptionAction', {'id': sub['id'], 'action': 'pause'}, done: 'ms_saved'), child: Text(s.t('ms_subPause'))),
                  if (sub['status'] == 'paused') TextButton(onPressed: () => act('memberSubscriptionAction', {'id': sub['id'], 'action': 'resume'}, done: 'ms_saved'), child: Text(s.t('ms_subResume'))),
                  TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text(s.t('ms_subStopQ')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.t('ms_subStop'))),
                          ],
                        ),
                      );
                      if (ok == true) await act('memberSubscriptionAction', {'id': sub['id'], 'action': 'stop'}, done: 'ms_saved');
                    },
                    child: Text(s.t('ms_subStop')),
                  ),
                ]),
            ]),
          ),
        ),
    ]);
  }
}

class _SubscriptionForm extends StatefulWidget {
  const _SubscriptionForm({required this.data, this.initial});
  final Map<String, dynamic> data;
  final Map<String, dynamic>? initial;
  @override
  State<_SubscriptionForm> createState() => _SubscriptionFormState();
}

class _SubscriptionFormState extends State<_SubscriptionForm> {
  late String _rhythm = '${widget.initial?['rhythm'] ?? (jsonList(widget.data['rhythms']).isNotEmpty ? widget.data['rhythms'][0] : 'month')}';
  late final Map<String, int> _qty = {
    for (final i in jsonList(widget.initial?['items'])) '${i['product_id']}': asInt(i['quantity']),
  };
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _note.text = '${widget.initial?['note'] ?? ''}';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final allowed = [for (final r in (widget.data['rhythms'] as List? ?? _rhythms)) '$r'];
    final products = jsonList(widget.data['products']);
    final items = [for (final e in _qty.entries) if (e.value > 0) {'product_id': e.key, 'quantity': e.value}];
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.initial == null ? 'ms_subNew' : 'ms_edit'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(s.t('ms_subRhythm'), style: Theme.of(context).textTheme.titleSmall),
        Wrap(spacing: 8, children: [
          for (final r in allowed)
            ChoiceChip(key: Key('ms-rh-$r'), label: Text(s.t('ms_rh_$r')), selected: _rhythm == r, onSelected: (_) => setState(() => _rhythm = r)),
        ]),
        SectionTitle(s.t('ms_subProducts')),
        if (products.isEmpty) EmptyState(s.t('ms_subNoProduct'), icon: Icons.shopping_bag_outlined),
        for (final p in products)
          ListTile(
            key: Key('ms-subp-${p['id']}'),
            title: Text('${p['name']}'),
            subtitle: Text(fcfa(context, asInt(p['price_xof']))),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: s.t('a11y_less'),
                onPressed: (_qty['${p['id']}'] ?? 0) > 0 ? () => setState(() => _qty['${p['id']}'] = (_qty['${p['id']}'] ?? 0) - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Text('${_qty['${p['id']}'] ?? 0}'),
              IconButton(
                tooltip: s.t('a11y_more'),
                key: Key('ms-subp-add-${p['id']}'),
                onPressed: (_qty['${p['id']}'] ?? 0) < 99 && (items.length < 10 || (_qty['${p['id']}'] ?? 0) > 0)
                    ? () => setState(() => _qty['${p['id']}'] = (_qty['${p['id']}'] ?? 0) + 1)
                    : null,
                icon: const Icon(Icons.add),
              ),
            ]),
          ),
        TextField(controller: _note, maxLength: 300, decoration: InputDecoration(labelText: s.t('ms_subNote'))),
        FilledButton(
          key: const Key('ms-sub-save'),
          onPressed: items.isEmpty
              ? null
              : () => Navigator.pop(context, {
                  'rhythm': _rhythm,
                  'items': items,
                  'first_due': null,
                  if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                }),
          child: Text(s.t('ms_save')),
        ),
      ]),
    );
  }
}

// ── Aide et demandes ────────────────────────────────────────────────────────────────────────────────────────
const _claimReasons = ['damaged', 'wrong_item', 'delivery', 'payment', 'formation', 'account', 'other'];
const _attachTypes = {'application/pdf', 'image/jpeg', 'image/png'};

class MyRequestsScreen extends _Loader {
  const MyRequestsScreen({super.key});
  @override
  State<MyRequestsScreen> createState() => _MyRequestsState();
}

class _MyRequestsState extends _LoaderState<MyRequestsScreen> {
  @override
  String get fnName => 'memberRequests';
  @override
  String get title => 'ms_help';

  @override
  Widget? fab(BuildContext context) => FloatingActionButton.extended(
    key: const Key('ms-claim-new'),
    onPressed: () async {
      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const _ClaimForm()));
      if (ok == true) await load();
    },
    icon: const Icon(Icons.add_comment_outlined),
    label: Text(S.of(context).t('ms_claimNew')),
  );

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final list = jsonList(d['requests']);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      OutlinedButton.icon(icon: const Icon(Icons.smart_toy_outlined), label: Text(s.t('ms_assistant')), onPressed: () => context.push('/assistant')),
      SectionTitle(s.t('ms_myRequests')),
      if (list.isEmpty) EmptyState(s.t('ms_noRequest'), icon: Icons.support_agent),
      if (list.isNotEmpty)
        ListGroup(children: [
          for (final r in list)
            CompactTile(
              key: Key('ms-req-${r['id']}'),
              icon: Icons.support_agent,
              title: '${r['reference'] ?? ''} · ${r['subject'] ?? ''}',
              subtitle: [s.has('ms_rs_${r['status']}') ? s.t('ms_rs_${r['status']}') : '${r['status']}', dateTime(context, _date(r['updated_at'] ?? r['created_at']))].join(' · '),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MyRequestScreen(id: '${r['id']}')));
                await load();
              },
            ),
        ]),
    ]);
  }
}

class MyRequestScreen extends StatefulWidget {
  const MyRequestScreen({super.key, required this.id});
  final String id;
  @override
  State<MyRequestScreen> createState() => _MyRequestScreenState();
}

class _MyRequestScreenState extends State<MyRequestScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  final _reply = TextEditingController();
  int _score = 0;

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
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('memberRequest', {'id': widget.id}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _send(String name, Map<String, dynamic> payload) async {
    try {
      await AppScope.of(context).api.fn(name, payload);
      _reply.clear();
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final rating = jsonMap(d?['rating']);
    return Scaffold(
      appBar: AppBar(title: Text('${d?['reference'] ?? s.t('ms_help')}')),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
              Text('${d['subject'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
              Text(s.has('ms_rs_${d['status']}') ? s.t('ms_rs_${d['status']}') : '${d['status']}'),
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('${d['body'] ?? ''}'))),
              for (final m in jsonList(d['thread']))
                Align(
                  alignment: m['from'] == 'me' ? Alignment.centerRight : Alignment.centerLeft,
                  child: Card(
                    color: m['from'] == 'me' ? Theme.of(context).colorScheme.primaryContainer : null,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.t(m['from'] == 'me' ? 'ms_fromMe' : 'ms_fromTeam'), style: Theme.of(context).textTheme.labelSmall),
                        Text('${m['body'] ?? ''}'),
                        Text(dateTime(context, _date(m['at'])), style: Theme.of(context).textTheme.bodySmall),
                      ]),
                    ),
                  ),
                ),
              if (d['can_reply'] == true) ...[
                TextField(key: const Key('ms-req-reply'), controller: _reply, maxLines: 4, maxLength: 4000, decoration: InputDecoration(labelText: s.t('ms_reply'))),
                FilledButton(
                  key: const Key('ms-req-send'),
                  onPressed: () => _reply.text.trim().isEmpty ? null : _send('memberRequestReply', {'id': widget.id, 'body': _reply.text.trim()}),
                  child: Text(s.t('ms_send')),
                ),
              ],
              if (rating['allowed'] == true) ...[
                SectionTitle(s.t('ms_rate')),
                Row(children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(key: Key('ms-star-$i'), tooltip: '$i / 5', isSelected: i <= _score, icon: Icon(i <= _score ? Icons.star : Icons.star_border), onPressed: () => setState(() => _score = i)),
                ]),
                FilledButton(onPressed: _score == 0 ? null : () => _send('memberRequestRate', {'id': widget.id, 'score': _score}), child: Text(s.t('ms_send'))),
              ],
              if (rating['done'] == true) Text(s.t('ms_rated', {'n': '${rating['score']}'})),
            ]),
    );
  }
}

class _ClaimForm extends StatefulWidget {
  const _ClaimForm();
  @override
  State<_ClaimForm> createState() => _ClaimFormState();
}

class _ClaimFormState extends State<_ClaimForm> {
  String _reason = 'other';
  final _body = TextEditingController();
  final _files = <Map<String, dynamic>>[];
  bool _busy = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _attach() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _attachTypes, maxBytes: 5 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final name = m.name.length > 120 ? m.name.substring(m.name.length - 120) : m.name;
      final slot = jsonMap(await api.fn('requestUploadSlot', {'name': name, 'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, {'bucket': 'inbox-attachments', 'path': slot['path'], 'token': slot['token']}, m);
      if (mounted) setState(() => _files.add({'path': path, 'name': name, 'type': m.type, 'size': m.bytes.length}));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('memberClaimOpen', {
        'reason': _reason,
        'body': _body.text.trim(),
        if (_files.isNotEmpty) 'attachments': _files,
      }));
      if (!mounted) return;
      _snack(context, s.t('ms_claimSent', {'r': '${r['reference'] ?? ''}'}));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ms_claimNew'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const Key('ms-claim-reason'),
          initialValue: _reason,
          decoration: InputDecoration(labelText: s.t('ms_claimReason')),
          items: [for (final r in _claimReasons) DropdownMenuItem(value: r, child: Text(s.t('ms_cr_$r')))],
          onChanged: (v) => setState(() => _reason = v ?? 'other'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('ms-claim-body'),
          controller: _body,
          maxLines: 6,
          maxLength: 4000,
          decoration: InputDecoration(labelText: s.t('ms_claimBody'), border: const OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        for (final f in _files) CompactTile(icon: Icons.attach_file, title: '${f['name']}', trailing: IconButton(tooltip: s.t('remove'), icon: const Icon(Icons.close), onPressed: () => setState(() => _files.remove(f)))),
        if (_files.length < 3) TextButton.icon(onPressed: _busy ? null : _attach, icon: const Icon(Icons.attach_file), label: Text(s.t('ms_attach'))),
        FilledButton(
          key: const Key('ms-claim-send'),
          onPressed: _busy || _body.text.trim().length < 10 ? null : _send,
          child: Text(s.t('ms_send')),
        ),
      ]),
    );
  }
}

// ── Parrainage ──────────────────────────────────────────────────────────────────────────────────────────────
class MyReferralScreen extends _Loader {
  const MyReferralScreen({super.key});
  @override
  State<MyReferralScreen> createState() => _MyReferralState();
}

class _MyReferralState extends _LoaderState<MyReferralScreen> {
  final _code = TextEditingController();
  @override
  String get fnName => 'referralSummary';
  @override
  String get title => 'ms_referral';

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final link = d['code'] == null ? null : 'https://corabeille.com/?ref=${d['code']}';
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if (d['enabled'] != true) Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('ms_refOff')))),
      if (d['enabled'] == true && link != null) ...[
        Card(
          child: ListTile(
            key: const Key('ms-ref-code'),
            leading: const Icon(Icons.card_giftcard),
            title: Text('${d['code']}', style: Theme.of(context).textTheme.titleLarge),
            subtitle: Text(s.t('ms_refHint')),
            trailing: IconButton(
              tooltip: s.t('share'),
              icon: const Icon(Icons.share_outlined),
              onPressed: () => SharePlus.instance.share(ShareParams(text: s.t('ms_refShare', {'l': link}))),
            ),
          ),
        ),
        KpiGrid(items: [
          Kpi(id: 'referees', label: s.t('ms_referees'), value: '${asInt(d['referees'])}', icon: Icons.group_add_outlined),
          Kpi(id: 'points', label: s.t('ms_points'), value: '${asInt(d['points'])}', icon: Icons.stars_outlined),
        ]),
      ],
      if (d['can_claim'] == true) ...[
        SectionTitle(s.t('ms_refClaim')),
        TextField(key: const Key('ms-ref-input'), controller: _code, textCapitalization: TextCapitalization.characters, maxLength: 8, decoration: InputDecoration(labelText: s.t('ms_refCodeLabel'))),
        FilledButton(
          key: const Key('ms-ref-send'),
          onPressed: () => act('referralClaim', {'code': _code.text.trim(), 'source': 'code'}, done: 'ms_refDone'),
          child: Text(s.t('ms_send')),
        ),
      ],
    ]);
  }
}

// ── Actions d'une commande (parité avec la page commande du site) ───────────────────────────────────────────
/// Annuler (si le serveur le permet), recommander (panier rempli des produits encore disponibles), payer le reste.
class OrderMemberActions extends StatefulWidget {
  const OrderMemberActions({super.key, required this.orderId, required this.canCancel, this.onChanged});
  final String orderId;
  final bool canCancel;
  final VoidCallback? onChanged;
  @override
  State<OrderMemberActions> createState() => _OrderMemberActionsState();
}

class _OrderMemberActionsState extends State<OrderMemberActions> {
  int? _balance;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final api = AppScope.of(context).api;
    unawaited(() async {
      try {
        final p = jsonMap(await api.fn('memberPayments', {}));
        final due = jsonList(p['pending']).where((x) => x['kind'] == 'balance' && '${x['url']}'.endsWith('/${widget.orderId}')).firstOrNull;
        if (mounted && due != null) setState(() => _balance = asInt(due['amount_xof']));
      } catch (_) {}
    }());
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final s = S.of(context);
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('mo_cancelQ')),
        content: TextField(controller: reason, maxLength: 300, decoration: InputDecoration(labelText: s.t('mo_reason'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('mo-cancel-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('mo_cancel'))),
        ],
      ),
    );
    final why = reason.text.trim();
    reason.dispose();
    if (ok != true || !mounted) return;
    await _run(() async {
      await AppScope.of(context).api.fn('memberOrderCancel', {'id': widget.orderId, if (why.isNotEmpty) 'reason': why});
      if (mounted) _snack(context, s.t('mo_cancelled'));
      widget.onChanged?.call();
    });
  }

  Future<void> _reorder() async {
    final s = S.of(context);
    final scope = AppScope.of(context);
    await _run(() async {
      final r = jsonMap(await scope.api.fn('memberReorder', {'id': widget.orderId}));
      final ok = jsonList(r['items']).where((i) => i['status'] != 'unavailable' && asInt(i['quantity']) > 0).toList();
      if (!mounted) return;
      if (ok.isEmpty) return _snack(context, s.t('mo_nothing'));
      for (final i in ok) {
        final p = jsonMap(i['product']);
        scope.cart.add(
          Item(type: ContentType.produits, id: '${p['id']}', title: '${p['name']}', priceXof: asIntOrNull(p['price']), image: (p['images'] is List && (p['images'] as List).isNotEmpty) ? '${(p['images'] as List).first}' : null),
          asInt(i['quantity']),
        );
      }
      if (ok.length < jsonList(r['items']).length || ok.any((i) => i['status'] == 'reduced')) _snack(context, s.t('mo_partial'));
      if (mounted) unawaited(context.push('/panier'));
    });
  }

  Future<void> _payBalance() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    await _run(() async {
      final p = jsonMap(await api.fn('orderBalancePrepare', {'order_id': widget.orderId}));
      if (!mounted) return;
      final ok = await payWithMobileMoney(
        context,
        amount: asInt(p['amount']),
        partnerId: '${p['partnerId']}',
        description: s.t('mo_balanceFor', {'n': '${p['order_number'] ?? ''}'}),
        confirm: (deposit) async {
          await api.fn('orderBalanceConfirm', {'order_id': widget.orderId, 'transaction_id': deposit});
        },
      );
      if (ok == true && mounted) {
        setState(() => _balance = null);
        widget.onChanged?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      if (_balance != null && _balance! > 0)
        FilledButton.icon(
          key: const Key('mo-balance'),
          onPressed: _busy ? null : _payBalance,
          icon: const Icon(Icons.payments_outlined),
          label: Text(s.t('mo_payBalance', {'a': fcfa(context, _balance)})),
        ),
      OutlinedButton.icon(key: const Key('mo-reorder'), onPressed: _busy ? null : _reorder, icon: const Icon(Icons.replay), label: Text(s.t('mo_reorder'))),
      if (widget.canCancel)
        TextButton.icon(key: const Key('mo-cancel'), onPressed: _busy ? null : _cancel, icon: const Icon(Icons.cancel_outlined), label: Text(s.t('mo_cancel'))),
    ]);
  }
}
