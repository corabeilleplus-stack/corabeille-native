// Onglet « Moi » : connexion, puis le compte de la personne (`/api/app/v1/moi`) : compte à
// compléter, puis une carte profil et trois listes groupées (Compte, Préférences, Assistance).
import 'order_producer_reviews.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/device.dart';
import '../core/capabilities.dart';
import '../api.dart' show ApiError;
import '../core/profile.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'chat_thread.dart';
import '../ui/dashboard.dart';
import '../ui/profile_header.dart';
import 'complete_account_screen.dart';
import 'order_delivery.dart' show OrderDeliverySection, ServiceAppointments;
import 'task_offers.dart' show TaskOffers;
import 'member_space.dart' show OrderMemberActions;
import 'emcf_invoices.dart' show OrderInvoicesCard;
import 'login_screen.dart';
import 'miellerie_screen.dart' show MiellerieEntry;
import '../core/live_sync.dart';

class MeScreen extends StatelessWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final auth = AppScope.of(context).auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(auth.signedIn ? s.t('me') : s.t('login'))),
        body: Column(
          children: [
            const MiellerieEntry(),
            Expanded(
              child: auth.signedIn
                  ? _Account(key: ValueKey(auth.userId))
                  : const LoginView(),
            ),
          ],
        ),
      ),
    );
  }
}

class _Account extends StatefulWidget {
  const _Account({super.key});
  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account>
    with SyncRefresh {
  bool _syncStarted = false;
  Future<Me>? _future;
  Me? _last;
  bool? _bioAvailable;
  bool _bio = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncStarted) {
      _syncStarted = true;
      listenSync(() => setState(() => _future = AppScope.of(context).api.me()), scopes: {'profile', 'roles', 'account'});
    }
    if (_future == null) {
      final scope = AppScope.of(context);
      _future = scope.api.me();
      scope.auth.biometricAvailable().then(
        (v) => mounted ? setState(() => _bioAvailable = v) : null,
      );
      scope.auth.biometricEnabled().then(
        (v) => mounted ? setState(() => _bio = v) : null,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return FutureBuilder<Me>(
      future: _future,
      builder: (context, snap) {
        // Relecture (synchronisation, nouvelle photo) : la page reste affichée, sans clignoter.
        if (snap.connectionState == ConnectionState.done && snap.hasData) _last = snap.data;
        if (snap.connectionState != ConnectionState.done && _last != null) {
          return _page(context, _last!);
        }
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorState(
            snap.error!,
            onRetry: () => setState(() => _future = scope.api.me()),
          );
        }
        return _page(context, snap.data!);
      },
    );
  }

  Widget _page(BuildContext context, Me me) {
    final s = S.of(context);
    final scope = AppScope.of(context);
        // Compte incomplet : l'espace se limite aux étapes obligatoires (comme le site).
        if (me.complete == false) {
          return Column(
            children: [
              Expanded(
                child: CompleteAccount(
                  me: me,
                  onDone: () => setState(() => _future = scope.api.me()),
                ),
              ),
              TextButton.icon(
                onPressed: () => scope.auth.signOut(),
                icon: const Icon(Icons.logout),
                label: Text(s.t('signOut')),
              ),
            ],
          );
        }
        // Organisation (propriétaire, 10/12/2026) : une carte profil, puis trois listes groupées
        // compactes : Compte, Préférences, Assistance. Sur grand écran, deux colonnes.
        const spaceRoutes = {
          'equipe': '/equipe',
          'livreur': '/livreur',
          'producteur': '/producteur',
          'terrain': '/terrain',
        };
        final profile = ProfileHeader(
          me: me,
          onChanged: () => setState(() => _future = scope.api.me()),
        );
        final offers = TaskOffers(onAccepted: () => setState(() => _future = scope.api.me()));
        final account = ListGroup(
          title: s.t('me_grpAccount'),
          children: [
            CompactTile(
              key: const Key('open-account'),
              icon: Icons.manage_accounts_outlined,
              title: s.t('acc_title'),
              subtitle: s.t('acc_menuHint'),
              onTap: () => context.push('/compte'),
            ),
            if (me.isMember)
              CompactTile(
                icon: Icons.shopping_bag_outlined,
                title: s.t('myOrders'),
                onTap: () => context.push('/commandes'),
              ),
            // Mes documents (0186) : tous les comptes (factures, reçus, relevés, fiches de paie).
            CompactTile(
              key: const Key('open-documents'),
              icon: Icons.description_outlined,
              title: s.t('doc_title'),
              subtitle: s.t('doc_menuHint'),
              onTap: () => context.push('/mes-documents'),
            ),
            // Tampons et signatures scannés (0246) : tous les comptes.
            CompactTile(
              key: const Key('open-stamps'),
              icon: Icons.approval_outlined,
              title: s.t('stp_title'),
              subtitle: s.t('stp_menuHint'),
              onTap: () => context.push('/mes-tampons'),
            ),
            // Assistance par chat (Chatwoot, 0243) : tous les comptes.
            CompactTile(
              key: const Key('open-support'),
              icon: Icons.support_agent_outlined,
              title: s.t('sup_title'),
              subtitle: s.t('sup_menuHint'),
              onTap: () => context.push('/assistance'),
            ),
            // Vérification d'identité par API (Didit, 0239) : tous les comptes.
            CompactTile(
              key: const Key('open-identity'),
              icon: Icons.verified_user_outlined,
              title: s.t('idc_title'),
              subtitle: s.t('idc_menuHint'),
              onTap: () => context.push('/verification-identite'),
            ),
            // Nouvelles de CORABEILLE (0194) : inscription avec double confirmation.
            CompactTile(
              key: const Key('open-news'),
              icon: Icons.mark_email_unread_outlined,
              title: s.t('mk_title'),
              subtitle: s.t('mk_menuHint'),
              onTap: () => context.push('/nouvelles'),
            ),
            // Urgence Abeille (0199) : ruches connectées de quarantaine du détenteur.
            CompactTile(
              key: const Key('open-quarantine'),
              icon: Icons.hive_outlined,
              title: s.t('p2_my_title'),
              onTap: () => context.push('/urgences/ruches'),
            ),
            CompactTile(
              key: const Key('open-wallet'),
              icon: Icons.account_balance_wallet_outlined,
              title: s.t('wl_title'),
              onTap: () => context.push('/compte/portefeuille'),
            ),
            CompactTile(
              key: const Key('open-pay-methods'),
              icon: Icons.smartphone,
              title: s.t('pay_mine'),
              onTap: () => context.push('/compte/numeros'),
            ),
            CompactTile(
              key: const Key('open-tickets'),
              icon: Icons.confirmation_number_outlined,
              title: s.t('tk_mine'),
              onTap: () => context.push('/mes-billets'),
            ),
            CompactTile(
              key: const Key('open-formations'),
              icon: Icons.school_outlined,
              title: s.t('fm_mine'),
              subtitle: s.t('fm_menuHint'),
              onTap: () => context.push('/mes-formations'),
            ),
            // Événements d'organisation et attestations (lot N4, 25/12/2026).
            CompactTile(
              key: const Key('open-org-registrations'),
              icon: Icons.event_available_outlined,
              title: s.t('or_title'),
              subtitle: s.t('or_menuHint'),
              onTap: () => context.push('/mes-inscriptions'),
            ),
            CompactTile(
              key: const Key('open-organisation'),
              icon: Icons.apartment_outlined,
              title: s.t('os_title'),
              subtitle: s.t('os_menuHint'),
              onTap: () => context.push('/organisation'),
            ),
            CompactTile(
              key: const Key('open-attestations'),
              icon: Icons.workspace_premium_outlined,
              title: s.t('oa_title'),
              onTap: () => context.push('/mes-attestations'),
            ),
            if (me.isMember) ...[
              CompactTile(key: const Key('open-addresses'), icon: Icons.location_on_outlined, title: s.t('ms_addresses'), onTap: () => context.push('/mes-adresses')),
              CompactTile(key: const Key('open-favorites'), icon: Icons.favorite_border, title: s.t('ms_favorites'), onTap: () => context.push('/mes-favoris')),
              CompactTile(key: const Key('open-loyalty'), icon: Icons.stars_outlined, title: s.t('ms_loyalty'), onTap: () => context.push('/ma-fidelite')),
              CompactTile(key: const Key('open-payments'), icon: Icons.payments_outlined, title: s.t('ms_payments'), onTap: () => context.push('/mes-paiements')),
              CompactTile(key: const Key('open-subscriptions'), icon: Icons.autorenew, title: s.t('ms_subscriptions'), onTap: () => context.push('/mes-abonnements')),
              CompactTile(key: const Key('open-referral'), icon: Icons.card_giftcard, title: s.t('ms_referral'), onTap: () => context.push('/parrainage')),
              CompactTile(key: const Key('open-help'), icon: Icons.support_agent, title: s.t('ms_help'), onTap: () => context.push('/aide')),
            ],
            CompactTile(
              key: const Key('open-bourse'),
              icon: Icons.show_chart,
              title: s.t('bo_mine'),
              onTap: () => context.push('/ma-bourse'),
            ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-refunds'),
                icon: Icons.currency_exchange,
                title: s.t('mr_title'),
                onTap: () => context.push('/remboursements'),
              ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-diagnostics'),
                icon: Icons.hive_outlined,
                title: s.t('md_title'),
                onTap: () => context.push('/mes-diagnostics'),
              ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-beekeeper'),
                icon: Icons.emoji_nature_outlined,
                title: s.t('bk_title'),
                onTap: () => context.push('/mon-rucher'),
              ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-apiaries'),
                icon: Icons.hive_outlined,
                title: s.t('ap_menu'),
                onTap: () => context.push('/mes-ruchers'),
              ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-fieldwork'),
                icon: Icons.agriculture_outlined,
                title: s.t('fw_menu'),
                onTap: () => context.push('/travaux'),
              ),
            CompactTile(
              key: const Key('open-loans'),
              icon: Icons.handyman_outlined,
              title: s.t('ln_menu'),
              onTap: () => context.push('/mes-prets'),
            ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-hive-boxes'),
                icon: Icons.sensors,
                title: s.t('hb_menu'),
                onTap: () => context.push('/mes-boitiers'),
              ),
            if (me.isMember)
              CompactTile(
                key: const Key('open-field-worker'),
                icon: Icons.directions_walk,
                title: s.t('fw_menuWorker'),
                onTap: () => context.push('/mes-missions'),
              ),
            for (final sp in me.spaces.where((x) => x != 'membre'))
              CompactTile(
                key: Key('me-space-$sp'),
                icon: Icons.workspaces_outline,
                title: s.t('space_$sp'),
                subtitle: spaceRoutes[sp] == null ? s.t('spaceSoon') : null,
                onTap: spaceRoutes[sp] == null ? null : () => context.push(spaceRoutes[sp]!),
              ),
            if (_bioAvailable == true)
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                secondary: Icon(Icons.fingerprint, color: goldText(context)),
                value: _bio,
                title: Text(s.t('biometric')),
                onChanged: (v) async {
                  // Activer demande d'abord l'empreinte ou le visage : on ne verrouille jamais par erreur.
                  if (v && !await scope.auth.unlock(s.t('biometricReason'))) {
                    return;
                  }
                  await scope.auth.setBiometric(v);
                  if (mounted) setState(() => _bio = v);
                },
              ),
            if (_bioAvailable == false)
              CompactTile(icon: Icons.fingerprint, title: s.t('security'), subtitle: s.t('biometricNone')),
          ],
        );
        final prefs = ListGroup(
          title: s.t('me_grpPrefs'),
          children: [
            CompactTile(
              key: const Key('open-notif-settings'),
              icon: Icons.notifications_outlined,
              title: s.t('notifSettings'),
              onTap: () => context.push('/reglages-notifications'),
            ),
            CompactTile(
              key: const Key('me-accessibility'),
              icon: Icons.accessibility_new,
              title: s.t('me_accessibility'),
              onTap: () => context.push('/affichage'),
            ),
            CompactTile(
              key: const Key('me-appearance'),
              icon: Icons.palette_outlined,
              title: s.t('me_appearance'),
              onTap: () => context.push('/affichage?section=appearance'),
            ),
            CompactTile(
              key: const Key('me-language'),
              icon: Icons.translate,
              title: s.t('d_language'),
              onTap: () => context.push('/affichage?section=language'),
            ),
            if (DeviceCaps.of(context).form != DeviceForm.tv) ...[
              CompactTile(
                key: const Key('me-tv-connect'),
                icon: Icons.connected_tv,
                title: s.t('tvl_connectTv'),
                onTap: () => context.push('/tv-connecter'),
              ),
              CompactTile(
                key: const Key('me-tv-install'),
                icon: Icons.tv,
                title: s.t('tvl_install'),
                onTap: () => context.push('/tv-installer'),
              ),
            ],
          ],
        );
        final help = ListGroup(
          title: s.t('me_grpHelp'),
          children: [
            CompactTile(
              key: const Key('me-guide'),
              icon: Icons.auto_stories,
              title: s.t('g_menu'),
              subtitle: s.t('g_menuHint'),
              onTap: () => context.push('/guide'),
            ),
            CompactTile(
              key: const Key('me-assistant'),
              icon: Icons.support_agent,
              title: s.t('g_askBee'),
              onTap: () => context.push('/assistant'),
            ),
            // Pages publiques du site (parité du 28/12/2026).
            CompactTile(
              key: const Key('me-services'),
              icon: Icons.handyman_outlined,
              title: s.t('pp_services'),
              onTap: () => context.push('/services'),
            ),
            CompactTile(
              key: const Key('me-opportunities'),
              icon: Icons.work_outline,
              title: s.t('pp_opportunities'),
              onTap: () => context.push('/opportunites'),
            ),
            CompactTile(
              key: const Key('me-contact'),
              icon: Icons.mail_outline,
              title: s.t('pp_contact'),
              onTap: () => context.push('/contact'),
            ),
            CompactTile(
              icon: Icons.info_outline,
              title: s.t('about'),
              onTap: () => context.push('/a-propos'),
            ),
          ],
        );
        final signOut = Padding(
          padding: const EdgeInsets.only(top: 20),
          child: OutlinedButton.icon(
            key: const Key('me-signout'),
            onPressed: () => scope.auth.signOut(),
            icon: const Icon(Icons.logout),
            label: Text(s.t('signOut')),
          ),
        );
        return LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth >= 900) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [profile, offers, account, signOut],
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [prefs, help],
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [profile, offers, account, prefs, help, signOut],
            );
          },
        );
  }
}

/// Mes commandes (mêmes règles que le site).
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen>
    with SyncRefresh {
  /// Commandes passées sans compte avec le même e-mail vérifié : rattachées une fois par ouverture.
  Future<(List<OrderSummary>, bool)> _first() async {
    final api = AppScope.of(context).api;
    try {
      await api.fn('claimGuestOrders');
    } catch (_) {}
    return api.orders();
  }

  bool _syncStarted = false;
  Future<(List<OrderSummary>, bool)>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncStarted) {
      _syncStarted = true;
      listenSync(() => setState(() => _future = AppScope.of(context).api.orders()), scopes: {'orders'});
    }
    _future ??= _first();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('myOrders'))),
      body: FutureBuilder<(List<OrderSummary>, bool)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            final e = snap.error;
            // Compte de l'équipe, livreur, producteur… : pas d'achats sur ce compte.
            if (e is ApiError && e.status == 403) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.badge_outlined, size: 48, color: Brand.gold),
                      const SizedBox(height: 12),
                      Text(
                        s.t('ordersMemberOnly'),
                        key: const Key('orders-member-only'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () async {
                          final api = AppScope.of(context).api;
                          final router = GoRouter.of(context);
                          try {
                            router.pushReplacement(homeRouteFor(await api.me()));
                          } catch (_) {
                            router.go('/fil');
                          }
                        },
                        child: Text(s.t('goToMySpace')),
                      ),
                    ],
                  ),
                ),
              );
            }
            return ErrorState(
              e!,
              onRetry: () =>
                  setState(() => _future = AppScope.of(context).api.orders()),
            );
          }
          final (list, _) = snap.data!;
          if (list.isEmpty) return Center(child: EmptyState(s.t('noOrders')));
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final o = list[i];
              return Card(
                child: ListTile(
                  title: Text(s.t('order', {'n': o.number})),
                  subtitle: Text(
                    [
                      dateTime(context, o.createdAt, time: false),
                      s.t('st_${o.status}'),
                      o.paid ? s.t('paid') : s.t('unpaid'),
                    ].where((x) => x.isNotEmpty).join(' · '),
                  ),
                  trailing: Text(fcfa(context, o.totalXof)),
                  onTap: () => context.push(
                    '/commandes/${Uri.encodeComponent(o.id)}',
                    extra: o,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.id, this.summary});
  final String id;
  final OrderSummary? summary;
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  Future<OrderDetail>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.order(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('order', {'n': widget.summary?.number ?? ''}).trim()),
      ),
      body: FutureBuilder<OrderDetail>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorState(
              snap.error!,
              onRetry: () => setState(
                () => _future = AppScope.of(context).api.order(widget.id),
              ),
            );
          }
          final d = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (k, kind) in const [('order', ChatKind.orderMember), ('delivery', ChatKind.deliveryMember)])
                    OutlinedButton.icon(
                      key: Key('my-order-chat-$k'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => ChatThreadScreen(kind: kind, id: widget.id, label: widget.summary?.number),
                      )),
                      icon: Icon(k == 'order' ? Icons.forum_outlined : Icons.delivery_dining_outlined),
                      label: Text(s.t('ch_$k')),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              // Annuler, recommander, payer le reste (parité avec le site, 27/12/2026).
              OrderMemberActions(
                orderId: widget.id,
                canCancel: d.canCancel,
                onChanged: () => setState(() => _future = AppScope.of(context).api.order(widget.id)),
              ),
              const SizedBox(height: 12),
              // Factures normalisées e-MCF de la commande (parité avec le site, 30/12/2026).
              OrderInvoicesCard(orderId: widget.id),
              OrderDeliverySection(orderId: widget.id),
              ServiceAppointments(orderId: widget.id),
              Text(s.t('items'), style: t.titleMedium),
              for (final l in d.lines)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${l.quantity} × ${l.name}'),
                  trailing: Text(fcfa(context, l.totalXof)),
                ),
              const SizedBox(height: 16),
              Text(s.t('steps'), style: t.titleMedium),
              for (final (status, at) in d.steps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.check_circle_outline,
                    color: Brand.gold,
                  ),
                  title: Text(s.t('st_$status')),
                  subtitle: Text(dateTime(context, at)),
                ),
              // Commande livrée : avis sur les producteurs (le serveur dit s'il y en a et si c'est ouvert).
              if (widget.summary?.status == 'delivered' || d.steps.any((x) => x.$1 == 'delivered'))
                OrderProducerReviews(orderId: widget.id),
            ],
          );
        },
      ),
    );
  }
}
