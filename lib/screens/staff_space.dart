// Espace de l'équipe (administration et responsables), comme l'accueil /admin du site, rôle par
// rôle : « À faire » (dashboardTodo), « Mes tâches » (myTasks) et les chiffres du métier
// (dashboardPulse, 7 jours). Mêmes fonctions du serveur que le site (pont) ; le serveur limite
// chaque chiffre et chaque liste au domaine du rôle. Les écrans de travail détaillés (commandes,
// stock, finances…) arrivent rôle par rôle ; en attendant, chaque ligne ouvre sa page sur le site.
import 'notifications_screen.dart' show NotificationBell;
import 'staff_preparation.dart' show kPreparationRoles;
import 'staff_stock.dart' show kStockRoles;
import 'staff_finance.dart' show kFinanceRoles;
import 'staff_formations.dart' show kFormationRoles;
import 'staff_entry.dart' show kEntryRoles;
import 'staff_studio.dart' show kStudioRoles;
import 'staff_field.dart' show kFieldManagerRoles;
import 'staff_crm.dart' show kCrmRoles;
import 'staff_settings.dart' show kSettingsRoles;
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/my_space.dart' show firstName;
import '../ui/voice_command.dart';
import 'guide_screen.dart' show HelpButton;

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];
int? _int(dynamic v) => v is num ? v.round() : int.tryParse('${v ?? ''}');

/// Rôles qui traitent les commandes (ORDER_READERS du site).
const kOrderRoles = {'admin', 'shop_manager'};

/// Chiffres affichés, dans l'ordre : (domaine, mesure, clé de texte, montant en F CFA).
const kPulseTiles = [
  ('sales', 'revenue', 'pulse_sales_revenue', true),
  ('sales', 'paid_orders', 'pulse_sales_orders', false),
  ('orders', 'to_handle', 'pulse_orders_to_handle', false),
  ('refunds', 'to_review', 'pulse_refunds', false),
  ('delivery', 'active', 'pulse_delivery_active', false),
  ('field', 'open_missions', 'pulse_field_missions', false),
  ('field', 'open_alerts', 'pulse_field_alerts', false),
  ('diagnostics', 'open', 'pulse_diagnostics', false),
  ('beekeepers', 'to_review', 'pulse_beekeepers', false),
  ('training', 'registrations', 'pulse_training', false),
  ('contacts', 'new_contacts', 'pulse_contacts', false),
  ('social', 'published', 'pulse_social', false),
];

/// Ouvre une page du site dans le navigateur de l'appareil (jamais dans l'application).
Future<void> openOnSite(String path) async {
  final safe = path.startsWith('/') && !path.startsWith('//') ? path : '/admin';
  try {
    await launchUrl(
      Uri.parse('$kServer$safe'),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {}
}

/// Lien vers le site réservé à l'administration (propriétaire, 09/12/2026 : « seules les
/// rubriques les plus sensibles ou temporaires ouvrent le site, et seulement pour
/// l'administrateur »). Pour les autres rôles, rien n'est affiché. Le rôle vient du serveur.
class AdminOnly extends StatefulWidget {
  const AdminOnly({super.key, required this.child});
  final Widget child;
  @override
  State<AdminOnly> createState() => _AdminOnlyState();
}

class _AdminOnlyState extends State<AdminOnly> {
  bool _admin = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(() async {
      try {
        final me = await AppScope.of(context).api.me();
        if (mounted && me.role == 'admin') setState(() => _admin = true);
      } catch (_) {}
    }());
  }

  @override
  Widget build(BuildContext context) => _admin ? widget.child : const SizedBox.shrink();
}

class StaffSpace extends StatefulWidget {
  const StaffSpace({super.key});
  @override
  State<StaffSpace> createState() => _StaffSpaceState();
}

class _StaffData {
  _StaffData(this.me, this.todo, this.tasks, this.pulse);
  final Me me;
  final List<Map<String, dynamic>> todo;
  final List<Map<String, dynamic>> tasks;
  final Map<String, dynamic> pulse;
}

class _StaffSpaceState extends State<StaffSpace> {
  Future<_StaffData>? _load;

  Future<_StaffData> _fetch(Api api) async {
    final me = await api.me();
    // Chaque bloc est indépendant : un bloc refusé (rôle sans chiffres, par exemple) n'empêche
    // pas les autres ; un blocage de sécurité (423) remonte pour être expliqué.
    Future<T> soft<T>(Future<T> f, T empty) async {
      try {
        return await f;
      } on ApiError catch (e) {
        if (e.status == 423 || e.status == 401) rethrow;
        return empty;
      }
    }

    final r = await Future.wait([
      soft(api.fn('dashboardTodo'), const []),
      soft(api.fn('myTasks'), const []),
      soft(api.fn('dashboardPulse', {'days': 7}), const {}),
    ]);
    return _StaffData(me, _list(r[0]), _list(r[1]), _map(r[2]));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _fetch(AppScope.of(context).api);
  }

  void _reload() =>
      setState(() => _load = _fetch(AppScope.of(context).api));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('space_equipe')),
        actions: [
          const HelpButton(),
          const NotificationBell(),
          const VoiceButton(),
          IconButton(
            tooltip: s.t('myAccount'),
            icon: const Icon(Icons.person),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _reload();
          await _load!.catchError((_) => _StaffData(Me(id: ''), [], [], {}));
        },
        child: FutureBuilder<_StaffData>(
          future: _load,
          builder: (context, snap) {
            if (snap.hasError) {
              final e = snap.error;
              if (e is ApiError && (e.status == 423 || e.status == 403)) {
                return ListView(
                  children: [_SecurityBlock(onRetry: _reload)],
                );
              }
              return ListView(
                children: [ErrorState(e!, onRetry: _reload)],
              );
            }
            final d = snap.data;
            if (d == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return _StaffBody(data: d);
          },
        ),
      ),
    );
  }
}

class _StaffBody extends StatelessWidget {
  const _StaffBody({required this.data});
  final _StaffData data;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final name = firstName(data.me.fullName);
    final tiles = <Widget>[];
    for (final (scope, metric, key, money) in kPulseTiles) {
      final v = _int(_map(_map(data.pulse[scope])[metric])['value']);
      if (v == null) continue;
      tiles.add(
        _Tile(
          key: Key('pulse-$scope-$metric'),
          label: s.t(key),
          value: money ? fcfa(context, v) : '$v',
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(
          name.isEmpty ? s.t('hello') : s.t('helloName', {'name': name}),
          style: t.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(
          s.t('role_${data.me.role}'),
          key: const Key('staff-role'),
          style: t.titleSmall?.copyWith(color: goldText(context)),
        ),
        const SizedBox(height: 20),
        // Écrans de travail déjà dans l'application, selon le rôle (comme le menu du site).
        if (kOrderRoles.contains(data.me.role) ||
            kPreparationRoles.contains(data.me.role) ||
            kStockRoles.contains(data.me.role) ||
            kFinanceRoles.contains(data.me.role) ||
            kFormationRoles.contains(data.me.role) ||
            kEntryRoles.contains(data.me.role) ||
            kStudioRoles.contains(data.me.role) ||
            kFieldManagerRoles.contains(data.me.role) ||
            kCrmRoles.contains(data.me.role) ||
            kSettingsRoles.contains(data.me.role)) ...[
          Text(s.t('workAreas'), style: t.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                if (kOrderRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-orders'),
                    leading: const Icon(Icons.receipt_long, color: Brand.gold),
                    title: Text(s.t('staffOrders')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/commandes'),
                  ),
                if (kPreparationRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-preparation'),
                    leading: const Icon(Icons.inventory_2_outlined, color: Brand.gold),
                    title: Text(s.t('prep_title')),
                    subtitle: Text(s.t('prep_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/preparation'),
                  ),
                if (kStockRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-stock'),
                    leading: const Icon(Icons.inventory, color: Brand.gold),
                    title: Text(s.t('stk_title')),
                    subtitle: Text(s.t('stk_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/stock'),
                  ),
                if (kFinanceRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-finance'),
                    leading: const Icon(Icons.account_balance, color: Brand.gold),
                    title: Text(s.t('fin_title')),
                    subtitle: Text(s.t('fin_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/finances'),
                  ),
                if (kFormationRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-formations'),
                    leading: const Icon(Icons.school, color: Brand.gold),
                    title: Text(s.t('frm_title')),
                    subtitle: Text(s.t('frm_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/formations'),
                  ),
                if (kEntryRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-entry'),
                    leading: const Icon(Icons.confirmation_number, color: Brand.gold),
                    title: Text(s.t('ent_title')),
                    subtitle: Text(s.t('ent_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/entrees'),
                  ),
                if (kStudioRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-studio'),
                    leading: const Icon(Icons.sensors, color: Brand.gold),
                    title: Text(s.t('std_title')),
                    subtitle: Text(s.t('std_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/studio'),
                  ),
                if (kFieldManagerRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-field'),
                    leading: const Icon(Icons.groups, color: Brand.gold),
                    title: Text(s.t('fld_title')),
                    subtitle: Text(s.t('fld_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/terrain'),
                  ),
                if (kCrmRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-crm'),
                    leading: const Icon(Icons.contacts, color: Brand.gold),
                    title: Text(s.t('crm_title')),
                    subtitle: Text(s.t('crm_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/clients'),
                  ),
                if (kSettingsRoles.contains(data.me.role))
                  ListTile(
                    key: const Key('work-settings'),
                    leading: const Icon(Icons.settings, color: Brand.gold),
                    title: Text(s.t('set_title')),
                    subtitle: Text(s.t('set_hint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/equipe/reglages'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        Text(s.t('staffTodo'), style: t.titleMedium),
        const SizedBox(height: 8),
        if (data.todo.isEmpty)
          Text(s.t('staffTodoEmpty'), key: const Key('todo-empty'))
        else
          Card(
            child: Column(
              children: [
                for (final x in data.todo)
                  ListTile(
                    key: Key('todo-${x['key']}'),
                    title: Text(s.t('todo_${x['key']}')),
                    trailing: _Count(_int(x['count']) ?? 0),
                    onTap: () => x['key'] == 'orders_to_prepare' &&
                            kPreparationRoles.contains(data.me.role)
                        ? context.push('/equipe/preparation')
                        : x['key'] == 'orders_to_prepare' && kOrderRoles.contains(data.me.role)
                        ? context.push('/equipe/commandes')
                        : data.me.role == 'admin'
                        ? openOnSite('${x['path'] ?? '/admin'}')
                        : null,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        Text(s.t('staffTasks'), style: t.titleMedium),
        const SizedBox(height: 8),
        if (data.tasks.isEmpty)
          Text(s.t('staffTasksEmpty'), key: const Key('tasks-empty'))
        else
          Card(
            child: Column(
              children: [
                for (final x in data.tasks)
                  ListTile(
                    key: Key('task-${x['id']}'),
                    leading: Icon(
                      x['priority'] == 'high' || x['priority'] == 'urgent'
                          ? Icons.priority_high
                          : Icons.task_alt,
                    ),
                    title: Text('${x['title'] ?? ''}'),
                    subtitle: x['due_date'] == null
                        ? null
                        : Text(
                            s.t('dueOn', {
                              'date': dateTime(
                                context,
                                DateTime.tryParse('${x['due_date']}'),
                                time: false,
                              ),
                            }),
                          ),
                    onTap: () => context.push('/equipe/taches'),
                  ),
              ],
            ),
          ),
        if (tiles.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(s.t('staffFigures'), style: t.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: tiles),
        ],
        const SizedBox(height: 24),
        if (data.me.role == 'admin')
          OutlinedButton.icon(
            key: const Key('open-backoffice'),
            icon: const Icon(Icons.open_in_new),
            label: Text(s.t('openBackOffice')),
            onPressed: () => openOnSite('/admin'),
          ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: n > 0 ? Brand.gold : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text('$n', style: const TextStyle(fontWeight: FontWeight.bold)),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: t.titleLarge),
              const SizedBox(height: 4),
              Text(label, style: t.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Équipe bloquée par la sécurité de son rôle (connexion sécurisée ou lieu de travail) :
/// la vérification se fait sur le site, comme pour le navigateur.
class _SecurityBlock extends StatelessWidget {
  const _SecurityBlock({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        key: const Key('staff-security'),
        children: [
          const Icon(Icons.verified_user, size: 48, color: Brand.gold),
          const SizedBox(height: 12),
          Text(s.t('staffSecurityTitle'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(s.t('staffSecurityText'), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.open_in_new),
            label: Text(s.t('staffSecurityGo')),
            onPressed: () => openOnSite('/admin'),
          ),
          TextButton(onPressed: onRetry, child: Text(s.t('retry'))),
        ],
      ),
    );
  }
}
