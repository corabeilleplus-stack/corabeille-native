// Espace de l'équipe (administration et responsables), comme l'accueil /admin du site, rôle par
// rôle : « À faire » (dashboardTodo), « Mes tâches » (myTasks) et les chiffres du métier
// (dashboardPulse, 7 jours). Mêmes fonctions du serveur que le site (pont) ; le serveur limite
// chaque chiffre et chaque liste au domaine du rôle. Organisation (propriétaire, 10/12/2026) :
// chiffres en petites cartes, actions rapides, espaces de travail en tuiles regroupées
// (Commerce, Opérations, Administration), « À traiter aujourd'hui » sans les rubriques à zéro ;
// sur ordinateur, panneau « À traiter » permanent à droite.
import 'notifications_screen.dart' show NotificationBell;
import 'staff_preparation.dart' show kPreparationRoles;
import 'staff_stock.dart' show kStockRoles;
import 'staff_finance.dart' show kFinanceRoles;
import 'staff_stats.dart' show kStatsRoles;
import 'staff_beekeepers.dart' show kBeekeeperReviewRoles;
import 'staff_partners.dart' show kPartnerRoles;
import 'staff_products.dart' show kCatalogRoles;
import 'staff_center.dart' show kCenterRoles;
import 'staff_ai_images.dart' show kAiImageRoles;
import 'staff_exchanges.dart' show kExchangeRoles;
import 'staff_forms.dart' show kFormRoles;
import 'staff_bourse.dart' show kBourseStaffRoles;
import 'staff_personnel.dart' show kPersonnelRoles;
import 'staff_formations.dart' show kFormationRoles;
import 'staff_entry.dart' show kEntryRoles;
import 'staff_studio.dart' show kStudioRoles;
import 'marketing.dart' show kMarketingRoles;
import 'staff_quotes.dart' show kQuoteRoles;
import 'staff_refunds.dart' show kRefundRoles;
import 'staff_emcf.dart' show kEmcfRoles;
import 'staff_cosign.dart' show kCosignRoles;
import 'staff_bee_alerts.dart' show kBeeStaffRoles;
import 'staff_inbox.dart' show kInboxRoles;
import 'staff_producers.dart' show kProducerStaffRoles;
import 'staff_fleet.dart' show kFleetRoles;
import '../core/capabilities.dart';
import 'staff_field.dart' show kFieldManagerRoles;
import 'staff_crm.dart' show kCrmRoles;
import 'staff_settings.dart' show kSettingsRoles;
import 'staff_diagnostics.dart' show kDiagnosticRoles;
import 'staff_articles.dart' show kArticleRoles;
import 'staff_contents.dart' show kContentRoles;
import 'staff_diffusion.dart' show kDiffusionRoles;
import 'staff_events.dart' show kEventRoles;
import 'staff_orgs.dart' show kOrgStaffRoles;
import 'staff_seasons.dart' show kSeasonRoles;
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/my_space.dart' show firstName;
import '../ui/voice_command.dart';
import '../core/json.dart';
import '../core/profile.dart' show kStaffRoles;
import '../core/live_sync.dart';
import 'guide_screen.dart' show HelpButton;
import 'staff_formation_manage.dart' show kTrainerRoles;
import 'staff_interventions.dart' show kInterventionRoles;
import 'staff_production.dart' show kProductionRoles;
import 'staff_security_center.dart' show kSecurityRoles;
import 'staff_offers.dart' show kOpportunityRoles, kServiceRoles;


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

class StaffSpace extends StatefulWidget {
  const StaffSpace({super.key});
  @override
  State<StaffSpace> createState() => _StaffSpaceState();
}

class _StaffData {
  _StaffData(this.me, this.todo, this.tasks, this.pulse, {this.software = false});
  final Me me;
  final List<Map<String, dynamic>> todo;
  final List<Map<String, dynamic>> tasks;
  final Map<String, dynamic> pulse;

  /// Au moins un logiciel ouvert à ce compte : sinon la tuile « Logiciels » n'apparaît pas (serveur 0248).
  final bool software;
}

class _StaffSpaceState extends State<StaffSpace>
    with SyncRefresh {
  bool _syncStarted = false;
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
      soft(api.fn('softwareVisible'), const {}),
    ]);
    return _StaffData(me, jsonList(r[0]), jsonList(r[1]), jsonMap(r[2]), software: jsonMap(r[3])['visible'] == true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncStarted) {
      _syncStarted = true;
      listenSync(() => _reload(), scopes: null);
    }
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

/// Icône de chaque chiffre du tableau de bord (même ordre que [kPulseTiles]).
const _kPulseIcons = {
  'sales-revenue': Icons.payments_outlined,
  'sales-paid_orders': Icons.shopping_bag_outlined,
  'orders-to_handle': Icons.receipt_long,
  'refunds-to_review': Icons.undo,
  'delivery-active': Icons.local_shipping_outlined,
  'field-open_missions': Icons.agriculture,
  'field-open_alerts': Icons.warning_amber_rounded,
  'diagnostics-open': Icons.biotech_outlined,
  'beekeepers-to_review': Icons.hive_outlined,
  'training-registrations': Icons.school_outlined,
  'contacts-new_contacts': Icons.person_add_alt,
  'social-published': Icons.campaign_outlined,
};

/// Icône de chaque rubrique « À traiter ».
const _kTodoIcons = {
  'orders_to_prepare': Icons.inventory_2_outlined,
  'refunds_submitted': Icons.undo,
  'low_stock': Icons.trending_down,
  'diagnostics_new': Icons.biotech_outlined,
  'formations_draft': Icons.school_outlined,
  'blog_drafts': Icons.article_outlined,
  'contacts_new': Icons.person_add_alt,
  'task_requests': Icons.assignment_outlined,
  'invitations_pending': Icons.mail_outline,
  'place_requests': Icons.place_outlined,
  'mandates_ending': Icons.event_busy_outlined,
};

/// Chiffres qui demandent une action quand ils ne sont pas à zéro.
const _kUrgentPulse = {'orders-to_handle', 'refunds-to_review', 'field-open_alerts', 'beekeepers-to_review'};

/// Rubrique « À traiter » → écran de l'application qui la traite (selon le rôle).
String? todoRoute(String key, String role) => switch (key) {
  'orders_to_prepare' when kPreparationRoles.contains(role) => '/equipe/preparation',
  'orders_to_prepare' || 'refunds_submitted' when kOrderRoles.contains(role) => '/equipe/commandes',
  'low_stock' when kStockRoles.contains(role) => '/equipe/stock',
  'contacts_new' when kCrmRoles.contains(role) => '/equipe/clients',
  'formations_draft' when kFormationRoles.contains(role) => '/equipe/formations',
  'diagnostics_new' when kDiagnosticRoles.contains(role) => '/equipe/diagnostics',
  'blog_drafts' when kArticleRoles.contains(role) => '/equipe/articles',
  'task_requests' when role == 'admin' => '/equipe/comptes?onglet=taches',
  'invitations_pending' when role == 'admin' => '/equipe/comptes?onglet=invitations',
  'mandates_ending' when role == 'admin' => '/equipe/comptes?onglet=mandats',
  'place_requests' when role == 'admin' => '/equipe/comptes?onglet=lieux',
  _ => null,
};

/// Un espace de travail n'apparaît que sur un appareil qui a les ressources pour lui
/// (lib/core/capabilities.dart) : pas de contrôle des entrées sans moyen de scan, pas de studio
/// sur une télévision ou une montre.
bool _fits(String id, DeviceCaps caps) => switch (id) {
      'entry' || 'preparation' => caps.canScan,
      'studio' => caps.liveStudio,
      _ => true,
    };

class _Module {
  const _Module(this.id, this.roles, this.icon, this.label, this.route, this.todo);
  final String id;
  final Set<String> roles;
  final IconData icon;
  final String label;
  final String route;

  /// Rubriques « À traiter » comptées dans la pastille de la tuile.
  final List<String> todo;
}

/// Espaces de travail regroupés (Commerce, Opérations, Administration).
/// Carnet de ruchers du réseau (mêmes rôles que /admin/ruchers du site).
const kApiaryStaffRoles = {'admin', 'field_technician'};
const kLoanStaffRoles = {'admin', 'shop_manager'};

final _kGroups = [
  ('grp_commerce', [
    _Module('orders', kOrderRoles, Icons.receipt_long, 'staffOrders', '/equipe/commandes', ['refunds_submitted']),
    _Module('preparation', kPreparationRoles, Icons.inventory_2_outlined, 'prep_title', '/equipe/preparation', ['orders_to_prepare']),
    _Module('production', kProductionRoles, Icons.factory_outlined, 'pdo_title', '/equipe/production', []),
    _Module('interventions', kInterventionRoles, Icons.event_available_outlined, 'iv_title', '/equipe/interventions', []),
    _Module('stock', kStockRoles, Icons.inventory, 'stk_title', '/equipe/stock', ['low_stock']),
    _Module('producers', kProducerStaffRoles, Icons.agriculture, 'pa_title', '/equipe/producteurs', []),
    _Module('crm', kCrmRoles, Icons.contacts, 'crm_title', '/equipe/clients', ['contacts_new']),
    _Module('marketing', kMarketingRoles, Icons.campaign_outlined, 'mk_staffTitle', '/equipe/marketing', []),
    _Module('inbox', kInboxRoles, Icons.inbox_outlined, 'ib_title', '/equipe/boites', []),
    _Module('articles', kArticleRoles, Icons.article_outlined, 'ar_title', '/equipe/articles', ['blog_drafts']),
  ]),
  ('grp_operations', [
    _Module('entry', kEntryRoles, Icons.confirmation_number, 'ent_title', '/equipe/entrees', []),
    _Module('fleet', kFleetRoles, Icons.delivery_dining, 'fl_title', '/equipe/livraisons', []),
    _Module('field', kFieldManagerRoles, Icons.groups, 'fld_title', '/equipe/terrain', []),
    _Module('apiaries', kApiaryStaffRoles, Icons.hive_outlined, 'ap_menuTeam', '/equipe/ruchers', []),
    _Module('fieldwork', kApiaryStaffRoles, Icons.agriculture_outlined, 'fw_menuTeam', '/equipe/travaux', []),
    _Module('hiveboxes', kApiaryStaffRoles, Icons.sensors, 'hbt_menu', '/equipe/boitiers', []),
    _Module('loans', kLoanStaffRoles, Icons.handyman_outlined, 'ln_menuTeam', '/equipe/prets', []),
    _Module('stats', kStatsRoles, Icons.insights_outlined, 'sa_menu', '/equipe/statistiques', []),
    _Module('beekeepers', kBeekeeperReviewRoles, Icons.verified_user_outlined, 'bkr_menu', '/equipe/apiculteurs', []),
    _Module('partners', kPartnerRoles, Icons.handshake_outlined, 'pt_menu', '/equipe/partenaires', []),
    _Module('products', kCatalogRoles, Icons.sell_outlined, 'fp_menu', '/equipe/produits', []),
    _Module('software', kStaffRoles, Icons.install_desktop, 'lgs_title', '/equipe/logiciels', []),
    _Module('center', kCenterRoles, Icons.mark_email_read_outlined, 'ce_menu', '/equipe/documents', []),
    _Module('aiimages', kAiImageRoles, Icons.auto_awesome_outlined, 'aiw_menu', '/equipe/images-ia', []),
    _Module('exchanges', kExchangeRoles, Icons.hub_outlined, 'xc_menu', '/equipe/echanges', []),
    _Module('forms', kFormRoles, Icons.dynamic_form_outlined, 'sf_menu', '/equipe/formulaires', []),
    _Module('bee', kBeeStaffRoles, Icons.emergency_outlined, 'bs_title', '/equipe/urgences', []),
    _Module('studio', kStudioRoles, Icons.sensors, 'std_title', '/equipe/studio', []),
    _Module('events', kEventRoles, Icons.event_outlined, 'ev_title', '/equipe/evenements', []),
    _Module('bourse', kBourseStaffRoles, Icons.show_chart, 'bx_title', '/equipe/bourse', []),
    _Module('organisations', kOrgStaffRoles, Icons.apartment_outlined, 'so_title', '/equipe/organisations', []),
    _Module('trainerlives', kTrainerRoles, Icons.sensors, 'trl_title', '/equipe/mes-directs', []),
    _Module('seasons', kSeasonRoles, Icons.celebration_outlined, 'sn_title', '/equipe/saisons', []),
    _Module('diffusion', kDiffusionRoles, Icons.share_outlined, 'df_title', '/equipe/diffusion', []),
    _Module('services', kServiceRoles, Icons.design_services_outlined, 'off_services', '/equipe/services', []),
    _Module('opportunities', kOpportunityRoles, Icons.work_outline, 'off_opportunities', '/equipe/opportunites', []),
    _Module('contents', kContentRoles, Icons.web_outlined, 'ct_title', '/equipe/contenus', []),
    _Module('diagnostics', kDiagnosticRoles, Icons.biotech_outlined, 'dg_title', '/equipe/diagnostics', ['diagnostics_new']),
  ]),
  ('grp_admin', [
    _Module('finance', kFinanceRoles, Icons.account_balance, 'fin_title', '/equipe/finances', []),
    _Module('personnel', kPersonnelRoles, Icons.badge_outlined, 'hr_personnel', '/equipe/personnel', []),
    _Module('refunds', kRefundRoles, Icons.currency_exchange, 'rf_title', '/equipe/remboursements', []),
    _Module('quotes', kQuoteRoles, Icons.request_quote_outlined, 'qt_title', '/equipe/devis', []),
    _Module('emcf', kEmcfRoles, Icons.receipt_long, 'emcf_title', '/equipe/factures', []),
    _Module('cosign', kCosignRoles, Icons.draw_outlined, 'cos_title', '/equipe/contre-signatures', []),
    _Module('formations', kFormationRoles, Icons.school, 'frm_title', '/equipe/formations', ['formations_draft']),
    _Module('accounts', {'admin'}, Icons.manage_accounts_outlined, 'ta_title', '/equipe/comptes',
        ['invitations_pending', 'place_requests', 'mandates_ending', 'task_requests']),
    _Module('security', kSecurityRoles, Icons.shield_outlined, 'scc_title', '/equipe/securite', []),
    _Module('settings', kSettingsRoles, Icons.settings, 'set_title', '/equipe/reglages', []),
  ]),
];

class _StaffBody extends StatelessWidget {
  const _StaffBody({required this.data});
  final _StaffData data;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final role = data.me.role;
    final name = firstName(data.me.fullName);
    final todo = {for (final x in data.todo) '${x['key']}': asIntOrNull(x['count']) ?? 0};
    int pulse(String scope, String metric) => asIntOrNull(jsonMap(jsonMap(data.pulse[scope])[metric])['value']) ?? 0;

    // 1. Chiffres (seulement ceux que le serveur donne pour ce rôle).
    final kpis = <Kpi>[];
    for (final (scope, metric, key, money) in kPulseTiles) {
      final v = asIntOrNull(jsonMap(jsonMap(data.pulse[scope])[metric])['value']);
      if (v == null) continue;
      final id = '$scope-$metric';
      kpis.add(
        Kpi(
          id: id,
          label: s.t(key),
          value: money ? fcfa(context, v) : '$v',
          icon: _kPulseIcons[id] ?? Icons.insights,
          urgent: _kUrgentPulse.contains(id) && v > 0,
        ),
      );
    }

    // 2. Actions rapides réelles, selon le rôle et l'appareil (au plus 4).
    final caps = DeviceCaps.of(context);
    final actions = <QuickAction>[
      if (kPreparationRoles.contains(role) && caps.canScan)
        QuickAction(id: 'prepare', icon: Icons.inventory_2_outlined, label: s.t('qa_prepare'), onTap: () => context.push('/equipe/preparation')),
      if (kEntryRoles.contains(role) && caps.canScan)
        QuickAction(id: 'entry', icon: Icons.qr_code_scanner, label: s.t('qa_entry'), onTap: () => context.push('/equipe/entrees')),
      if (caps.canScan)
        QuickAction(id: 'scan', icon: Icons.qr_code_scanner, label: s.t('qa_scan'), onTap: () => context.push('/scanner')),
      if (kCrmRoles.contains(role))
        QuickAction(id: 'contact', icon: Icons.person_add_alt, label: s.t('qa_contact'), onTap: () => context.push('/equipe/clients?nouveau=1')),
      if (kFieldManagerRoles.contains(role))
        QuickAction(id: 'mission', icon: Icons.add_task, label: s.t('qa_mission'), onTap: () => context.push('/equipe/terrain?nouveau=1')),
      QuickAction(id: 'tasks', icon: Icons.task_alt, label: s.t('staffTasks'), onTap: () => context.push('/equipe/taches')),
      QuickAction(id: 'work', icon: Icons.schedule, label: s.t('hr_myWork'), onTap: () => context.push('/equipe/mon-travail')),
    ].take(4).toList();

    // 3. Espaces de travail, regroupés.
    final groups = <Widget>[];
    for (final (gKey, modules) in _kGroups) {
      final mine = [for (final m in modules) if (m.roles.contains(role) && _fits(m.id, caps) && (m.id != 'software' || data.software)) m];
      if (mine.isEmpty) continue;
      groups.add(SectionTitle(s.t(gKey)));
      groups.add(
        LayoutBuilder(
          builder: (context, c) => SimpleGrid(
            columns: columnsFor(c.maxWidth, phone: 2, tablet: 3, desktop: 3),
            children: [
              for (final m in mine)
                ModuleTile(
                  key: Key('work-${m.id}'),
                  icon: m.icon,
                  label: s.t(m.label),
                  badge: m.todo.fold(0, (a, k) => a + (todo[k] ?? 0)),
                  status: switch (m.id) {
                    'orders' when data.pulse.containsKey('orders') =>
                      s.t('st_toHandle', {'n': '${pulse('orders', 'to_handle')}'}),
                    'field' when data.pulse.containsKey('field') =>
                      s.t('st_missions', {'n': '${pulse('field', 'open_missions')}', 'a': '${pulse('field', 'open_alerts')}'}),
                    _ => null,
                  },
                  onTap: () => context.push(m.route),
                ),
            ],
          ),
        ),
      );
    }

    // 4. À traiter aujourd'hui : seulement ce qui n'est pas à zéro.
    final pending = [for (final x in data.todo) if ((asIntOrNull(x['count']) ?? 0) > 0) x];
    final todoCard = pending.isEmpty
        ? ListGroup(
            children: [
              CompactTile(
                key: const Key('todo-empty'),
                icon: Icons.check_circle_outline,
                title: s.t('staffTodoEmpty'),
              ),
            ],
          )
        : ListGroup(
            children: [
              for (final x in pending)
                CompactTile(
                  key: Key('todo-${x['key']}'),
                  icon: _kTodoIcons['${x['key']}'] ?? Icons.label_important_outline,
                  title: s.t('todo_${x['key']}'),
                  trailing: CountBadge(asIntOrNull(x['count']) ?? 0),
                  onTap: todoRoute('${x['key']}', role) == null
                      ? null
                      : () => context.push(todoRoute('${x['key']}', role)!),
                ),
            ],
          );

    final tasksCard = data.tasks.isEmpty
        ? ListGroup(
            children: [
              CompactTile(key: const Key('tasks-empty'), icon: Icons.task_alt, title: s.t('staffTasksEmpty')),
            ],
          )
        : ListGroup(
            children: [
              for (final x in data.tasks.take(5))
                CompactTile(
                  key: Key('task-${x['id']}'),
                  icon: x['priority'] == 'high' || x['priority'] == 'urgent' ? Icons.priority_high : Icons.task_alt,
                  title: '${x['title'] ?? ''}',
                  subtitle: x['due_date'] == null
                      ? null
                      : s.t('dueOn', {'date': dateTime(context, DateTime.tryParse('${x['due_date']}'), time: false)}),
                  onTap: () => context.push('/equipe/taches'),
                ),
            ],
          );

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name.isEmpty ? s.t('hello') : s.t('helloName', {'name': name}), style: t.headlineSmall),
        const SizedBox(height: 2),
        Text(s.t('role_$role'), key: const Key('staff-role'), style: t.titleSmall?.copyWith(color: goldText(context))),
      ],
    );
    final main = <Widget>[
      if (kpis.isNotEmpty) ...[SectionTitle(s.t('staffFigures')), KpiGrid(items: kpis)],
      SectionTitle(s.t('qa_title')),
      ActionGrid(actions: actions),
      ...groups,
    ];
    final side = <Widget>[
      SectionTitle(s.t('staffTodayTodo')),
      todoCard,
      SectionTitle(s.t('staffTasks')),
      tasksCard,
    ];

    return LayoutBuilder(
      builder: (context, c) {
        // Ordinateur : contenu principal + panneau « À traiter » permanent à droite.
        if (c.maxWidth >= 1000) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              header,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: main)),
                  const SizedBox(width: 24),
                  Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: side)),
                ],
              ),
            ],
          );
        }
        // Téléphone et tablette : chiffres, à traiter, actions, espaces, tâches.
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            header,
            if (kpis.isNotEmpty) ...[SectionTitle(s.t('staffFigures')), KpiGrid(items: kpis)],
            SectionTitle(s.t('staffTodayTodo')),
            todoCard,
            SectionTitle(s.t('qa_title')),
            ActionGrid(actions: actions),
            ...groups,
            ...side.skip(2),
          ],
        );
      },
    );
  }
}

/// Équipe bloquée par la sécurité de son rôle (10/12/2026 : vérification dans l'application).
/// Lieu de travail : position du téléphone (staffPlaceCheck), demande d'autorisation à
/// l'administration (staffPlaceRequest) ou code de secours (staffPlaceRecovery). Le serveur
/// décide ; l'application relit l'état (staffSecStatus) puis rouvre l'espace.
class _SecurityBlock extends StatefulWidget {
  const _SecurityBlock({required this.onRetry});
  final VoidCallback onRetry;
  @override
  State<_SecurityBlock> createState() => _SecurityBlockState();
}

class _SecurityBlockState extends State<_SecurityBlock> {
  Map<String, dynamic>? _st;
  String? _msg;
  bool _busy = false;
  final _code = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_st == null) unawaited(_status());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _status() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('staffSecStatus'));
      if (!mounted) return;
      setState(() => _st = r);
      if (r['blocked'] == false) widget.onRetry();
    } catch (_) {
      if (mounted) setState(() => _st = const {});
    }
  }

  Future<void> _run(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final m = await f();
      if (mounted) setState(() => _msg = m);
      await _status();
    } catch (e) {
      if (mounted) setState(() => _msg = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _checkPlace() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    if (!await Geolocator.isLocationServiceEnabled()) return s.t('sec_gpsOff');
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return s.t('sec_gpsDenied');
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 30)),
    );
    final r = jsonMap(await api.fn('staffPlaceCheck', {
      'lat': pos.latitude,
      'lng': pos.longitude,
      'accuracy': pos.accuracy.clamp(0, 100000).toDouble(),
    }));
    if (r['ok'] == true) return s.t('sec_placeOk', {'place': '${r['place'] ?? ''}'});
    return s.t('sec_place_${r['reason'] ?? 'outside'}');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final st = _st ?? const {};
    final needPlace = st['require_place'] == true && st['place_ok'] != true;
    final needSecure = st['require_secure'] == true && st['enrolled'] != true;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        key: const Key('staff-security'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.verified_user, size: 48, color: Brand.gold),
          const SizedBox(height: 12),
          Text(s.t('staffSecurityTitle'), style: t.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(s.t('sec_intro'), textAlign: TextAlign.center),
          if (_st == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (needPlace) ...[
            SectionTitle(s.t('sec_placeTitle')),
            Text(s.t('sec_placeHelp'), style: t.bodySmall),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('sec-place-check'),
              onPressed: _busy ? null : () => _run(_checkPlace),
              icon: const Icon(Icons.my_location),
              label: Text(s.t('sec_placeCheck')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('sec-place-request'),
              onPressed: _busy || st['request_pending'] == true
                  ? null
                  : () => _run(() async {
                      await AppScope.of(context).api.fn('staffPlaceRequest');
                      return s.t('sec_requested');
                    }),
              icon: const Icon(Icons.send_outlined),
              label: Text(st['request_pending'] == true ? s.t('sec_requestPending') : s.t('sec_request')),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('sec-code'),
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(labelText: s.t('sec_code'), hintText: 'ABCD-EFGH'),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  key: const Key('sec-code-go'),
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          await AppScope.of(context).api.fn('staffPlaceRecovery', {'code': _code.text.trim()});
                          return s.t('sec_codeOk');
                        }),
                  child: Text(s.t('confirm')),
                ),
              ],
            ),
          ],
          if (needSecure) ...[
            SectionTitle(s.t('sec_secureTitle')),
            Text(
              st['due_at'] == null
                  ? s.t('sec_secureHelp')
                  : s.t('sec_secureDue', {'date': dateTime(context, DateTime.tryParse('${st['due_at']}'), time: false)}),
              style: t.bodySmall,
            ),
          ],
          if (_msg != null) ...[
            const SizedBox(height: 12),
            Text(_msg!, key: const Key('sec-msg'), textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: goldText(context))),
          ],
          const SizedBox(height: 12),
          TextButton(onPressed: widget.onRetry, child: Text(s.t('retry'))),
        ],
      ),
    );
  }
}
