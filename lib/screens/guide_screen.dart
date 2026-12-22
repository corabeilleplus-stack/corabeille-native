// Guide animé et interactif du profil (propriétaire, 10/12/2026). Passe une fois après
// l'inscription ou la connexion, adapté au profil (rôle lu sur le serveur), puis reste dans
// « Moi › Guide et assistante » et derrière le bouton (?) des espaces. Chaque étape montre une
// alvéole de miel animée, ce que fait l'écran, et « Essayer » ouvre le vrai écran. La dernière
// présente l'assistante (l'Abeille), qui répond aux questions.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/brand_video.dart';
import '../ui/hive_art.dart';
import 'staff_crm.dart' show kCrmRoles;
import 'staff_entry.dart' show kEntryRoles;
import 'staff_field.dart' show kFieldManagerRoles;
import 'staff_finance.dart' show kFinanceRoles;
import 'staff_formations.dart' show kFormationRoles;
import 'staff_preparation.dart' show kPreparationRoles;
import 'staff_settings.dart' show kSettingsRoles;
import 'staff_stock.dart' show kStockRoles;
import 'staff_studio.dart' show kStudioRoles;
import 'staff_space.dart' show kOrderRoles;

typedef GuideStep = ({IconData icon, String key, String? route});

const _staffRoles = {
  'admin',
  'shop_manager',
  'operations_manager',
  'academic_manager',
  'commercial_manager',
  'marketing_manager',
  'accountant',
  'trainer',
};

/// Étapes du guide pour un profil (mêmes écrans que l'application de ce profil).
List<GuideStep> guideSteps(String role) {
  if (role == 'courier') {
    return const [
      (icon: Icons.delivery_dining, key: 'g_courier1', route: '/livreur'),
      (icon: Icons.near_me, key: 'g_courier2', route: '/livreur'),
      (icon: Icons.pin, key: 'g_courier3', route: '/livreur'),
      (icon: Icons.account_balance_wallet_outlined, key: 'g_courier4', route: '/livreur'),
    ];
  }
  if (role == 'producer') {
    return const [
      (icon: Icons.spa, key: 'g_prod1', route: '/producteur'),
      (icon: Icons.inventory_2, key: 'g_prod2', route: '/producteur'),
      (icon: Icons.payments, key: 'g_prod3', route: '/producteur'),
      (icon: Icons.account_balance_wallet_outlined, key: 'g_wallet', route: '/compte/portefeuille'),
    ];
  }
  if (role == 'field_technician') {
    return const [
      (icon: Icons.warning_rounded, key: 'g_field1', route: '/terrain'),
      (icon: Icons.location_on, key: 'g_field2', route: '/terrain'),
      (icon: Icons.assignment_turned_in, key: 'g_field3', route: '/terrain'),
    ];
  }
  if (_staffRoles.contains(role)) {
    return [
      (icon: Icons.dashboard_customize, key: 'g_staff1', route: '/equipe'),
      (icon: Icons.task_alt, key: 'g_staffTasks', route: '/equipe/taches'),
      if (kOrderRoles.contains(role))
        (
          icon: Icons.receipt_long,
          key: 'g_staffOrders',
          route: '/equipe/commandes',
        ),
      if (kPreparationRoles.contains(role))
        (
          icon: Icons.inventory,
          key: 'g_staffPrep',
          route: '/equipe/preparation',
        ),
      if (kStockRoles.contains(role))
        (icon: Icons.warehouse, key: 'g_staffStock', route: '/equipe/stock'),
      if (kFinanceRoles.contains(role))
        (
          icon: Icons.account_balance,
          key: 'g_staffFinance',
          route: '/equipe/finances',
        ),
      if (kFormationRoles.contains(role))
        (
          icon: Icons.school,
          key: 'g_staffFormations',
          route: '/equipe/formations',
        ),
      if (kEntryRoles.contains(role))
        (
          icon: Icons.qr_code_scanner,
          key: 'g_staffEntry',
          route: '/equipe/entrees',
        ),
      if (kStudioRoles.contains(role))
        (icon: Icons.sensors, key: 'g_staffStudio', route: '/equipe/studio'),
      if (kFieldManagerRoles.contains(role))
        (icon: Icons.groups, key: 'g_staffField', route: '/equipe/terrain'),
      if (kCrmRoles.contains(role))
        (icon: Icons.contacts, key: 'g_staffCrm', route: '/equipe/clients'),
      if (kSettingsRoles.contains(role))
        (
          icon: Icons.fingerprint,
          key: 'g_staffSettings',
          route: '/equipe/reglages',
        ),
    ];
  }
  return const [
    (icon: Icons.dynamic_feed, key: 'g_member1', route: '/fil'),
    (icon: Icons.shopping_bag, key: 'g_member2', route: '/boutique'),
    (icon: Icons.local_shipping, key: 'g_member3', route: '/commandes'),
    (icon: Icons.sensors, key: 'g_member4', route: '/directs'),
    (icon: Icons.emergency, key: 'g_member5', route: '/urgence'),
    (icon: Icons.account_balance_wallet_outlined, key: 'g_wallet', route: '/compte/portefeuille'),
  ];
}

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});
  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  final _pages = PageController();
  String? _role;
  int _i = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(() async {
      try {
        final me = await AppScope.of(context).api.me();
        if (mounted) setState(() => _role = me.role);
      } catch (_) {
        if (mounted) setState(() => _role = 'member');
      }
    }());
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) {
    Haptics.tap(context);
    _pages.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final role = _role;
    final theme = buildTheme(Brightness.dark);
    if (role == null) {
      return const Scaffold(
        backgroundColor: Brand.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final steps = guideSteps(role);
    final count = steps.length + 1;
    final last = _i == count - 1;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: Brand.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(s.t('g_title', {'role': s.t('role_$role')})),
          actions: [
            if (!last)
              TextButton(
                key: const Key('guide-skip'),
                onPressed: () => context.pop(),
                child: Text(s.t('skip')),
              ),
          ],
        ),
        extendBodyBehindAppBar: true,
        body: Stack(
          children: [
            const Positioned.fill(child: BrandVideoBackground(film: BrandFilm.savanna, veil: 0.66)),
            SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 980 : 560),
              child: Column(
                children: [
                  // Progression : une alvéole par étape.
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        for (var k = 0; k < count; k++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              height: 4,
                              decoration: BoxDecoration(
                                color: k <= _i
                                    ? Brand.gold
                                    : Brand.gold.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      onPageChanged: (i) => setState(() => _i = i),
                      children: [
                        for (final st in steps)
                          _Step(
                            icon: st.icon,
                            title: s.t('${st.key}T'),
                            text: s.t(st.key),
                            wide: wide,
                            action: st.route == null
                                ? null
                                : FilledButton.icon(
                                    key: Key('guide-try-${st.key}'),
                                    onPressed: () {
                                      Haptics.tap(context);
                                      context.pop();
                                      context.push(st.route!);
                                    },
                                    icon: const Icon(Icons.touch_app),
                                    label: Text(s.t('g_try')),
                                  ),
                          ),
                        _Step(
                          icon: Icons.support_agent,
                          title: s.t('g_assistantT'),
                          text: s.t('g_assistant'),
                          wide: wide,
                          action: FilledButton.icon(
                            key: const Key('guide-assistant'),
                            onPressed: () {
                              context.pop();
                              context.push('/assistant');
                            },
                            icon: const Icon(Icons.chat_bubble),
                            label: Text(s.t('g_askBee')),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Row(
                      children: [
                        if (_i > 0) ...[
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 54),
                            ),
                            onPressed: () => _go(_i - 1),
                            icon: const Icon(Icons.chevron_left),
                            label: Text(s.t('back')),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: FilledButton(
                            key: const Key('guide-next'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                            ),
                            onPressed: last
                                ? () => context.pop()
                                : () => _go(_i + 1),
                            child: Text(s.t(last ? 'g_done' : 'next')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.icon,
    required this.title,
    required this.text,
    required this.wide,
    this.action,
  });
  final IconData icon;
  final String title;
  final String text;
  final bool wide;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          title,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: t.headlineSmall?.copyWith(color: Brand.wax),
        ),
        const SizedBox(height: 16),
        Container(
          width: 48,
          height: 1,
          color: Brand.gold.withValues(alpha: 0.7),
        ),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: t.bodyLarge?.copyWith(
            color: Brand.wax.withValues(alpha: 0.82),
            height: 1.5,
          ),
        ),
        if (action != null) ...[const SizedBox(height: 24), action!],
      ],
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Row(
          children: [
            Expanded(
              child: Center(child: HoneyCell(icon: icon, size: 240)),
            ),
            const SizedBox(width: 32),
            Expanded(child: words),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      child: Column(
        children: [
          HoneyCell(icon: icon, size: 200),
          const SizedBox(height: 24),
          words,
        ],
      ),
    );
  }
}

/// Bouton (?) des espaces : guide du profil et assistante.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return PopupMenuButton<String>(
      key: const Key('help-button'),
      tooltip: s.t('g_help'),
      icon: const Icon(Icons.help_outline),
      onSelected: (v) => context.push(v),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: '/guide',
          child: ListTile(
            leading: const Icon(Icons.auto_stories),
            title: Text(s.t('g_openGuide')),
          ),
        ),
        PopupMenuItem(
          value: '/assistant',
          child: ListTile(
            leading: const Icon(Icons.support_agent),
            title: Text(s.t('g_askBee')),
          ),
        ),
      ],
    );
  }
}
