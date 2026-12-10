// Onglet « Moi » : connexion, puis le compte de la personne (`/api/app/v1/moi`) : compte à
// compléter, espaces selon le rôle, commandes, sécurité (empreinte ou visage), déconnexion.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart' show ApiError;
import '../core/profile.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'complete_account_screen.dart';
import 'login_screen.dart';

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
        body: auth.signedIn
            ? _Account(key: ValueKey(auth.userId))
            : const LoginView(),
      ),
    );
  }
}

class _Account extends StatefulWidget {
  const _Account({super.key});
  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account> {
  Future<Me>? _future;
  bool? _bioAvailable;
  bool _bio = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
    final s = S.of(context);
    final scope = AppScope.of(context);
    return FutureBuilder<Me>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorState(
            snap.error!,
            onRetry: () => setState(() => _future = scope.api.me()),
          );
        }
        final me = snap.data!;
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
        final t = Theme.of(context).textTheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              s.t('hello', {'name': me.fullName ?? ''}).trim(),
              style: t.headlineSmall,
            ),
            if (me.phone != null || me.email != null)
              Text([me.phone, me.email].whereType<String>().join(' · ')),
            if (me.complete == false) ...[
              const SizedBox(height: 12),
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded),
                  title: Text(s.t('accountIncomplete')),
                  subtitle: Text(
                    s.t('accountMissing', {
                      'list': me.missing.map((m) => s.t('m_$m')).join(', '),
                    }),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (me.role == 'member')
              Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.shopping_bag_outlined,
                    color: Brand.gold,
                  ),
                  title: Text(s.t('myOrders')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/commandes'),
                ),
              ),
            if (me.spaces.length > 1) ...[
              const SizedBox(height: 16),
              Text(s.t('spaces'), style: t.titleMedium),
              const SizedBox(height: 8),
              for (final sp in me.spaces.where((x) => x != 'membre'))
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.workspaces_outline,
                      color: Brand.gold,
                    ),
                    title: Text(s.t('space_$sp')),
                    subtitle: sp == 'livreur' ? null : Text(s.t('spaceSoon')),
                    trailing: sp == 'livreur'
                        ? const Icon(Icons.chevron_right)
                        : null,
                    onTap: sp == 'livreur'
                        ? () => context.push('/livreur')
                        : null,
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Text(s.t('security'), style: t.titleMedium),
            ListTile(
              key: const Key('open-account'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.manage_accounts_outlined),
              title: Text(s.t('acc_title')),
              subtitle: Text(s.t('acc_menuHint')),
              onTap: () => context.push('/compte'),
            ),
            if (_bioAvailable == true)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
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
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(s.t('biometricNone'), style: t.bodySmall),
              ),
            ListTile(
              key: const Key('open-notif-settings'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notifications),
              title: Text(s.t('notifSettings')),
              onTap: () => context.push('/reglages-notifications'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.accessibility_new),
              title: Text(s.t('d_title')),
              onTap: () => context.push('/affichage'),
            ),
            ListTile(
              key: const Key('me-guide'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_stories),
              title: Text(s.t('g_menu')),
              subtitle: Text(s.t('g_menuHint')),
              onTap: () => context.push('/guide'),
            ),
            ListTile(
              key: const Key('me-assistant'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.support_agent),
              title: Text(s.t('g_askBee')),
              onTap: () => context.push('/assistant'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline),
              title: Text(s.t('about')),
              onTap: () => context.push('/a-propos'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout),
              title: Text(s.t('signOut')),
              onTap: () => scope.auth.signOut(),
            ),
          ],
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

class _OrdersScreenState extends State<OrdersScreen> {
  Future<(List<OrderSummary>, bool)>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.orders();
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
            ],
          );
        },
      ),
    );
  }
}
