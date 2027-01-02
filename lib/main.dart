// Application native CORABEILLE (com.corabeille.app) — Android, iPhone, Windows, Mac, Linux.
// Interface native ; aucune page web du site n'est affichée ; seules les API du serveur sont
// appelées (lib/api.dart). Même fonctionnement que l'application web installée, profil par
// profil : onglets Fil, Boutique, Directs, Panier, Moi (comme appTabsFor du site).
import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart' show FirebaseMessaging;
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'core/capabilities.dart';
import 'core/device.dart';
import 'core/live_sync.dart';
import 'ui/legal.dart';
import 'core/auth.dart';
import 'core/cart.dart';
import 'core/display.dart';
import 'core/messages.dart';
import 'core/profile.dart';
import 'core/calls.dart';
import 'core/phone_bubble.dart';
import 'core/push.dart';
import 'core/share_in.dart';
import 'core/shortcuts.dart';
import 'core/updates.dart';
import 'core/welcome.dart';
import 'models.dart';
import 'screens/identity_check.dart' show IdentityScreen;
import 'screens/support_chat.dart' show SupportChatScreen;
import 'screens/my_stamps.dart' show MyStampsScreen;
import 'screens/live_stage_screen.dart';
import 'screens/bee_invoice.dart';
import 'screens/org_registrations.dart';
import 'screens/org_events.dart';
import 'screens/org_space.dart';
import 'screens/bee_phase2.dart';
import 'screens/staff_accounts.dart';
import 'screens/staff_articles.dart';
import 'screens/staff_diagnostics.dart';
import 'screens/about_screen.dart';
import 'screens/bee_alert_screen.dart';
import 'screens/marketing.dart';
import 'screens/my_documents.dart';
import 'screens/staff_quotes.dart';
import 'screens/my_refunds.dart';
import 'screens/bourse.dart';
import 'screens/member_space.dart';
import 'screens/public_pages.dart';
import 'screens/apiaries.dart';
import 'screens/fieldwork.dart';
import 'screens/hive_boxes.dart';
import 'screens/loans.dart';
import 'screens/staff_stats.dart';
import 'screens/staff_beekeepers.dart';
import 'screens/staff_partners.dart';
import 'screens/staff_products.dart';
import 'screens/staff_center.dart';
import 'screens/staff_ai_images.dart';
import 'screens/staff_exchanges.dart';
import 'screens/staff_forms.dart';
import 'screens/staff_bourse.dart';
import 'screens/event_tickets.dart';
import 'screens/staff_contents.dart';
import 'screens/staff_diffusion.dart';
import 'screens/staff_orgs.dart';
import 'screens/staff_seasons.dart';
import 'screens/staff_events.dart';
import 'screens/my_diagnostics.dart';
import 'screens/beekeeper_request.dart';
import 'screens/cart_screen.dart';
import 'screens/catalogue_screen.dart';
import 'screens/checkout_screen.dart';
import 'screens/courier_space.dart';
import 'screens/detail_screen.dart';
import 'screens/display_screen.dart';
import 'screens/feed_screen.dart';
import 'screens/lives_screen.dart';
import 'screens/account_screen.dart';
import 'screens/staff_preparation.dart';
import 'screens/staff_stock.dart';
import 'screens/my_work.dart';
import 'screens/software.dart';
import 'screens/staff_personnel.dart';
import 'core/hr_ping.dart';
import 'core/tv_presence.dart';
import 'screens/staff_finance.dart';
import 'screens/staff_formations.dart';
import 'screens/staff_entry.dart';
import 'screens/staff_studio.dart';
import 'screens/tv_login.dart';
import 'screens/staff_refunds.dart';
import 'screens/staff_emcf.dart';
import 'screens/staff_cosign.dart';
import 'screens/staff_bee_alerts.dart';
import 'screens/staff_inbox.dart';
import 'screens/staff_producers.dart';
import 'screens/staff_fleet.dart';
import 'screens/staff_field.dart';
import 'screens/staff_crm.dart';
import 'screens/staff_settings.dart';
import 'screens/my_tasks.dart';
import 'screens/producer_space.dart';
import 'screens/field_space.dart';
import 'screens/guide_screen.dart';
import 'screens/assistant_screen.dart';
import 'core/guide_store.dart';
import 'ui/frame.dart';
import 'screens/notifications_screen.dart';
import 'core/notif_count.dart';
import 'screens/scanner_screen.dart';
import 'screens/verify_screen.dart';
import 'core/scan_target.dart' show isValidSerial, normalizeSerial;
import 'screens/me_screen.dart';
import 'screens/miellerie_screen.dart';
import 'screens/notifications_settings_screen.dart';
import 'screens/call_screen.dart';
import 'screens/staff_orders.dart';
import 'screens/staff_space.dart';
import 'screens/welcome_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'ui/common.dart';
import 'ui/bee_bubble.dart';
import 'ui/phone_bubble_overlay.dart';
import 'screens/pay_methods_screen.dart';
import 'screens/courier_rhythm.dart' show CourierHistoryScreen, CourierRatingsScreen, CourierRhythmScreen, CourierStatsScreen;
import 'screens/task_offers.dart' show CharterGate;
import 'screens/formation_registration.dart' show FormationRegisterScreen, MyFormationsScreen;
import 'screens/wallet_screen.dart';
import 'ui/share_sheet.dart';
import 'ui/update_banner.dart';
import 'ui/voice_command.dart';
import 'ui/season.dart' show SeasonLogo;
import 'screens/staff_formation_manage.dart';
import 'screens/staff_interventions.dart';
import 'screens/staff_producer_taxes.dart';
import 'screens/staff_production.dart';
import 'screens/staff_security_center.dart';
import 'screens/staff_social_inbox.dart';
import 'screens/staff_offers.dart';
import 'screens/staff_payout_queue.dart';

/// Moteur de la bulle abeille par-dessus les autres applications (flutter_overlay_window).
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PhoneBubbleApp());
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await detectTelevision();
  final auth = await SupabaseAuthService.open();
  final api = Api(token: auth.token);
  final updates = Updates(api)..start();
  if (pushSupported) {
    // Notifications « Nouvelle version » avec bouton, même application fermée.
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
  }
  runApp(
    CorabeilleApp(
      api: api,
      auth: auth,
      updates: updates,
      welcome: defaultWelcomeStore(),
      display: DisplayPrefs(defaultDisplayStore())..load(),
      shortcuts: true,
      notifications: true,
    ),
  );
}

class CorabeilleApp extends StatefulWidget {
  const CorabeilleApp({
    super.key,
    required this.api,
    required this.auth,
    this.updates,
    this.welcome,
    this.shortcuts = false,
    this.notifications = false,
    this.display,
  });

  /// Notifications du téléphone (Firebase ; Android seulement pour l'instant).
  final bool notifications;

  /// Affichage et accessibilité (absent : réglages par défaut, pour les tests).
  final DisplayPrefs? display;

  /// Raccourcis hors de l'application (icône, volet, widget, barre des tâches).
  final bool shortcuts;
  final Api api;
  final AuthService auth;

  /// Vérification des mises à jour (absente dans certains tests).
  final Updates? updates;

  /// Guide de bienvenue vu ou non (absent : pas de guide, pour les tests).
  final WelcomeStore? welcome;
  @override
  State<CorabeilleApp> createState() => _CorabeilleAppState();
}

class _CorabeilleAppState extends State<CorabeilleApp> {
  final _cart = Cart();
  final _messages = ServerMessages();
  late final GoRouter _router = buildRouter(widget.api);
  late final DisplayPrefs _display = widget.display ?? DisplayPrefs();
  AppShortcuts? _shortcuts;
  PushService? _push;
  PhoneBubble? _phoneBubble;
  ShareIn? _shareIn;
  CallEvents? _calls;

  void _openRoute(String route) {
    // Ouverture par un raccourci, un lien ou une notification : elle passe avant l'accueil du profil.
    _openedFromOutside = true;
    if (route == '/maj') {
      // Bouton « Mettre à jour » d'une notification : vérification puis téléchargement aussitôt.
      final u = widget.updates;
      if (u != null) {
        unawaited(() async {
          await u.check().catchError((_) => false);
          if (u.available != null) await u.install();
        }());
      }
      return;
    }
    if (route == '/voix') {
      // Commande vocale demandée de l'extérieur : écoute dès que l'écran est prêt.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _router.routerDelegate.navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) unawaited(runVoiceCommand(ctx));
      });
      return;
    }
    const tabs = {'/fil', '/boutique', '/directs', '/panier', '/moi'};
    tabs.contains(route) ? _router.go(route) : _router.push(route);
  }

  bool _openedFromOutside = false;

  /// Accueil selon le profil (comme homeFor du site) : à l'ouverture de l'application et à chaque
  /// connexion, la personne arrive dans son espace (équipe, livreur, producteur, terrain) ;
  /// un membre reste sur le Fil. Jamais au milieu d'un achat, ni par-dessus une page ouverte
  /// par un raccourci ou une notification.
  Future<void> _landOnProfileHome({required bool atStart}) async {
    try {
      final me = await widget.api.me();
      final home = homeRouteFor(me);
      // Guide du profil : une fois par compte et par profil, après inscription ou connexion.
      if (mounted &&
          !(atStart && _openedFromOutside) &&
          me.id.isNotEmpty &&
          !await guideStore.seen(me.id, me.role)) {
        await guideStore.setSeen(me.id, me.role);
        if (mounted) {
          if (home != '/fil') _router.push(home);
          _router.push('/guide');
        }
        return;
      }
      if (home == '/fil' || !mounted) return;
      final at = _router.routerDelegate.currentConfiguration.uri.path;
      if (at == home) return;
      if (atStart ? _openedFromOutside : !kLandingFrom.contains(at)) return;
      _router.push(home);
    } catch (_) {
      // Pas de réseau ou compte de l'équipe en attente de vérification : on reste sur place.
    }
  }

  /// À la connexion, un livreur arrive directement dans son espace (comme sur le site).
  bool _wasSignedIn = false;
  StreamSubscription<String>? _liveSub;
  Future<void> _onAuth() async {
    final now = widget.auth.signedIn;
    final justIn = now && !_wasSignedIn;
    _wasSignedIn = now;
    if (!justIn) return;
    unawaited(_syncDisplay());
    await _landOnProfileHome(atStart: false);
    await _checkLegal();
  }

  /// Règles à accepter (nouveau compte, nouveau rôle, nouvelle version) : le serveur décide.
  Future<void> _checkLegal() async {
    final ctx = _router.routerDelegate.navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted || !widget.auth.signedIn) return;
    await checkLegal(ctx, widget.api);
  }

  /// Réglages d'affichage : le plus récent entre l'appareil et le compte gagne ; ensuite chaque
  /// changement fait ici est renvoyé au compte (mêmes réglages que sur le site).
  ///
  /// [pushIfNewer] : seulement à la connexion ou à l'ouverture, et seulement si les réglages de
  /// l'appareil sont STRICTEMENT plus récents que ceux du compte (jamais s'ils sont identiques).
  Future<void> _syncDisplay({bool pushIfNewer = true}) async {
    try {
      final me = await widget.api.me();
      final merged = _display.mergeAccount(me.displayPrefs);
      if (displayPushNeeded(
        fromSignal: !pushIfNewer,
        merged: merged,
        local: _display.updatedAt,
        account: me.displayPrefs,
      )) {
        await _pushDisplay(_display);
      }
    } catch (_) {}
  }

  Future<void> _pushDisplay(DisplayPrefs p) async {
    if (!widget.auth.signedIn) return;
    try {
      await widget.api.fn('profileUpdate', {'display_prefs': p.toAccount()});
    } catch (_) {}
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuth);
    unawaited(_liveSub?.cancel());
    _shortcuts?.dispose();
    _push?.dispose();
    _phoneBubble?.dispose();
    _calls?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _wasSignedIn = widget.auth.signedIn;
    widget.auth.addListener(_onAuth);
    if (isTelevision) unawaited(TvPresence.instance.start(widget.api, widget.auth.signOut));
    // Temps actif (0183) : sans effet tant que la personne n'a pas pointé sur cet appareil.
    unawaited(HrPing.instance.start(widget.api, () => _router.routerDelegate.currentConfiguration.uri.path));
    _display.onUserChange = (p) => unawaited(_pushDisplay(p));
    // Changement fait sur un autre appareil ou sur le site : affichage et espace suivent tout
    // de suite (core/live_sync.dart).
    _liveSub = LiveSync.instance.signals.listen((scope) {
      if (!widget.auth.signedIn) return;
      // Lecture seule : un signal ne provoque JAMAIS d'écriture (sinon : boucle, incident 0.56).
      if (scope == 'profile' || scope == 'display' || scope == 'reconnected') {
        unawaited(_syncDisplay(pushIfNewer: false));
      }
      if (scope == 'roles') {
        unawaited(_landOnProfileHome(atStart: false).then((_) => _checkLegal()));
      }
    });
    if (_wasSignedIn) {
      unawaited(_syncDisplay());
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _landOnProfileHome(atStart: true);
        await _checkLegal();
      });
    }
    if (widget.shortcuts) {
      _shortcuts = AppShortcuts(_openRoute, fr: deviceIsFrench())..start();
    }
    if (widget.shortcuts) {
      _shareIn = ShareIn((text) {
        _openedFromOutside = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final ctx = _router.routerDelegate.navigatorKey.currentContext;
          if (ctx == null || !ctx.mounted) return;
          final role = await currentRole(ctx);
          if (ctx.mounted) await showShareSheet(ctx, text, role: role);
        });
      });
      unawaited(_shareIn!.start());
    }
    if (widget.notifications && callsSupported) {
      _calls = CallEvents(widget.api, _openRoute);
      unawaited(_calls!.start());
    }
    if (widget.notifications && phoneBubbleSupported) {
      _phoneBubble = PhoneBubble(_display)..start();
    }
    if (widget.notifications) {
      // Nombre de notifications non lues (cloche, onglet Moi).
      NotificationCount.instance.attach(widget.api, widget.auth);
    }
    if (widget.notifications && pushSupported) {
      _push = PushService(api: widget.api, auth: widget.auth, open: _openRoute);
      unawaited(_push!.start());
      // Nouvelle version publiée : notification du téléphone (une fois par version).
      final s = S(deviceIsFrench() ? 'fr' : 'en');
      widget.updates?.onNewVersion = (v) => unawaited(
        _push!.showNotice(
          s.t('updateNoticeTitle'),
          s.t('updateNoticeBody', {'v': v}),
        ),
      );
    }
    // Messages du serveur en anglais pour un appareil réglé en anglais (même table que le site).
    final lang = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    if (lang == 'en') {
      widget.api.serverMessages('en').then(_messages.use).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      api: widget.api,
      auth: widget.auth,
      cart: _cart,
      messages: _messages,
      child: _withUpdates(
        DisplayScope(
          prefs: _display,
          child: ListenableBuilder(
            listenable: _display,
            builder: (context, _) {
              final d = _display;
              return MaterialApp.router(
                title: 'CORABEILLE',
                debugShowCheckedModeBanner: false,
                theme: buildTheme(
                  Brightness.light,
                  highContrast: d.highContrast,
                  underline: d.underlineLinks,
                  font: d.font,
                  wideSpacing: d.textSpacing,
                  density: d.density,
                  bigTargets: d.bigTargets,
                  strongFocus: d.strongFocus,
                ),
                darkTheme: buildTheme(
                  Brightness.dark,
                  highContrast: d.highContrast,
                  underline: d.underlineLinks,
                  font: d.font,
                  wideSpacing: d.textSpacing,
                  density: d.density,
                  bigTargets: d.bigTargets,
                  strongFocus: d.strongFocus,
                ),
                themeMode: switch (d.theme) {
                  ThemePref.light => ThemeMode.light,
                  ThemePref.dark => ThemeMode.dark,
                  ThemePref.system => ThemeMode.system,
                },
                locale: d.language == null ? null : Locale(d.language!),
                supportedLocales: const [Locale('fr'), Locale('en')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                routerConfig: _router,
                builder: (context, child) {
                  final app = Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) => HrPing.instance.touch(),
                    child: child ?? const SizedBox.shrink(),
                  );
                  final store = widget.welcome;
                  // Taille du texte et mouvement : réglage de l'application EN PLUS de celui
                  // de l'appareil (on ne peut que renforcer).
                  final mq = MediaQuery.of(context);
                  return MediaQuery(
                    data: mq.copyWith(
                      textScaler: TextScaler.linear(
                        mq.textScaler.scale(1) *
                            (fontFactors[d.fontScale] ?? 1),
                      ),
                      disableAnimations:
                          mq.disableAnimations || d.reducedMotion,
                      highContrast: mq.highContrast || d.highContrast,
                      boldText: mq.boldText || d.boldText,
                      // Télécommande : chaque champ se quitte avec les flèches.
                      navigationMode: isTelevision ? NavigationMode.directional : mq.navigationMode,
                    ),
                    child: _grayscale(
                      d.grayscale,
                      BiometricGate(
                        child: store == null
                            ? app
                            : WelcomeGate(store: store, child: app),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// Niveaux de gris (réglage d'accessibilité : daltonisme, fatigue visuelle).
  static Widget _grayscale(bool on, Widget child) => on
      ? ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0, //
            0, 0, 0, 1, 0,
          ]),
          child: child,
        )
      : child;

  Widget _withUpdates(Widget child) {
    final u = widget.updates;
    return u == null ? child : UpdateScope(updates: u, child: child);
  }
}

/// Guide du profil vu ou non (remplacé dans les essais).
GuideStore guideStore = defaultGuideStore();

GoRouter buildRouter(Api api) => GoRouter(
  initialLocation: '/fil',
  // Lien de l'application arrivé jusqu'au routeur (ancienne version, autre système) : page
  // correspondante, sinon le Fil — jamais « Page Not Found ».
  redirect: (_, state) {
    final u = state.uri;
    if (u.scheme == 'com.corabeille.app') {
      final r = routeForLink(u);
      return r == null || r == '/voix' ? '/fil' : r;
    }
    return null;
  },
  errorBuilder: (_, _) => const _UnknownPage(),
  routes: _framed([
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/fil', builder: (_, _) => const FeedScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/boutique',
              builder: (_, st) =>
                  ShopScreen(query: st.uri.queryParameters['q']),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/directs', builder: (_, _) => const LivesScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/panier', builder: (_, _) => const CartScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/moi', builder: (_, _) => const MeScreen())],
        ),
      ],
    ),
    GoRoute(
      path: '/fiche/:type/:id',
      builder: (_, state) => DetailScreen(
        type: ContentType.values.firstWhere(
          (t) => t.name == state.pathParameters['type'],
          orElse: () => ContentType.produits,
        ),
        id: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/affichage',
      builder: (_, st) => DisplayScreen(section: st.uri.queryParameters['section']),
    ),
    GoRoute(
      path: '/reglages-notifications',
      builder: (_, _) => const NotificationsSettingsScreen(),
    ),
    GoRoute(path: '/livreur', builder: (_, _) => const CourierSpace()),
    GoRoute(path: '/livreur/rythme', builder: (_, _) => const CourierRhythmScreen()),
    GoRoute(path: '/livreur/historique', builder: (_, _) => const CourierHistoryScreen()),
    GoRoute(path: '/livreur/statistiques', builder: (_, _) => const CourierStatsScreen()),
    GoRoute(path: '/livreur/notes', builder: (_, _) => const CourierRatingsScreen()),
    GoRoute(path: '/equipe', builder: (_, _) => const StaffSpace()),
    GoRoute(
      path: '/appel/:id',
      builder: (_, st) => CallScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(
      path: '/equipe/commandes',
      builder: (_, st) => StaffOrdersScreen(query: st.uri.queryParameters['q']),
    ),
    GoRoute(path: '/producteur', builder: (_, _) => const ProducerSpace()),
    GoRoute(path: '/terrain', builder: (_, _) => const FieldSpace()),
    GoRoute(
      path: '/urgence',
      builder: (_, st) =>
          BeeAlertScreen(description: st.uri.queryParameters['texte']),
    ),
    GoRoute(path: '/guide', builder: (_, _) => const GuideScreen()),
    GoRoute(path: '/assistant', builder: (_, _) => const AssistantScreen()),
    GoRoute(path: '/equipe/taches', builder: (_, _) => const MyTasksScreen()),
    GoRoute(path: '/equipe/diagnostics', builder: (_, _) => const DiagnosticsScreen()),
    GoRoute(path: '/equipe/articles', builder: (_, _) => const ArticlesScreen()),
    GoRoute(
      path: '/equipe/comptes',
      builder: (_, st) => TeamAccountsScreen(tab: st.uri.queryParameters['onglet']),
    ),
    GoRoute(
      path: '/equipe/diagnostics/:id',
      builder: (_, st) => DiagnosticDetailScreen(
        id: st.pathParameters['id']!,
        initial: st.extra is Map ? Map<String, dynamic>.from(st.extra! as Map) : null,
      ),
    ),
    GoRoute(path: '/equipe/reglages', builder: (_, _) => const SettingsCenterScreen()),
    GoRoute(
      path: '/equipe/reglages/:key',
      builder: (_, st) => SettingsSectionScreen(sectionKey: st.pathParameters['key']!),
    ),
    GoRoute(
      path: '/equipe/clients',
      builder: (_, st) => CrmScreen(startNew: st.uri.queryParameters['nouveau'] == '1'),
    ),
    GoRoute(
      path: '/equipe/clients/:id',
      builder: (_, st) => CrmContactScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(
      path: '/equipe/terrain',
      builder: (_, st) => FieldBoardScreen(startNew: st.uri.queryParameters['nouveau'] == '1'),
    ),
    GoRoute(path: '/equipe/studio', builder: (_, _) => const StudioScreen()),
    GoRoute(
      path: '/equipe/studio/:id',
      redirect: (_, st) =>
          RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/studio',
      builder: (_, st) => StudioStreamScreen(
        streamId: st.pathParameters['id']!,
        stream: st.extra is Map ? Map<String, dynamic>.from(st.extra! as Map) : null,
      ),
    ),
    GoRoute(path: '/equipe/entrees', builder: (_, _) => const EntryEventsScreen()),
    GoRoute(
      path: '/equipe/entrees/:id',
      redirect: (_, st) =>
          RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/entrees',
      builder: (_, st) => EntryControlScreen(
        eventId: st.pathParameters['id']!,
        title: st.extra is String ? st.extra! as String : null,
      ),
    ),
    GoRoute(path: '/equipe/formations', builder: (_, _) => const FormationsStaffScreen()),
    GoRoute(
      path: '/equipe/formations/:id',
      redirect: (_, st) {
        final id = st.pathParameters['id'] ?? '';
        return id.isNotEmpty && id.length <= 100 ? null : '/equipe/formations';
      },
      builder: (_, st) => FormationBoardScreen(
        formationId: st.pathParameters['id']!,
        title: st.extra is String ? st.extra! as String : null,
      ),
    ),
    GoRoute(path: '/equipe/finances', builder: (_, _) => const FinanceScreen()),
    GoRoute(path: '/equipe/personnel', builder: (_, _) => const PersonnelScreen()),
    GoRoute(path: '/equipe/logiciels', builder: (_, st) => SoftwareScreen(code: st.uri.queryParameters['code'] ?? '')),
    GoRoute(path: '/equipe/services', builder: (_, _) => const OffersScreen(services: true)),
    GoRoute(path: '/equipe/opportunites', builder: (_, _) => const OffersScreen(services: false)),
    GoRoute(path: '/equipe/production', builder: (_, _) => const ProductionOrdersScreen()),
    GoRoute(path: '/equipe/interventions', builder: (_, _) => const InterventionsScreen()),
    GoRoute(path: '/equipe/mes-directs', builder: (_, _) => const TrainerLivesScreen()),
    GoRoute(path: '/equipe/securite', builder: (_, _) => const AccountSecurityScreen()),
    GoRoute(path: '/equipe/televisions', builder: (_, _) => const TvRegistryScreen()),
    GoRoute(path: '/equipe/finances/sorties', builder: (_, _) => const PayoutQueueScreen()),
    GoRoute(path: '/equipe/finances/taxes-producteurs', builder: (_, _) => const ProducerTaxesBoardScreen()),
    GoRoute(path: '/equipe/boites/reseaux', builder: (_, _) => const SocialInboxScreen()),
    GoRoute(
      path: '/equipe/formations/:id/attestations',
      builder: (_, st) => AttestationsScreen(formationId: st.pathParameters['id']!),
    ),
    GoRoute(
      path: '/equipe/comptes/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/comptes',
      builder: (_, st) => UserHistoryScreen(userId: st.pathParameters['id']!, name: st.uri.queryParameters['nom'] ?? ''),
    ),
    GoRoute(path: '/equipe/mon-travail', builder: (_, _) => const MyWorkScreen()),
    GoRoute(path: '/equipe/remboursements', builder: (_, _) => const RefundsScreen()),
    GoRoute(path: '/equipe/devis', builder: (_, _) => const QuotesScreen()),
    GoRoute(path: '/equipe/factures', builder: (_, _) => const EmcfScreen()),
    GoRoute(path: '/equipe/contre-signatures', builder: (_, _) => const CosignScreen()),
    GoRoute(path: '/equipe/urgences', builder: (_, _) => const BeeAlertsStaffScreen()),
    GoRoute(path: '/equipe/boites', builder: (_, _) => const InboxScreen()),
    GoRoute(path: '/equipe/producteurs', builder: (_, _) => const ProducersStaffScreen()),
    GoRoute(path: '/equipe/livraisons', builder: (_, _) => const FleetStaffScreen()),
    GoRoute(path: '/equipe/evenements', builder: (_, _) => const StaffEventsScreen()),
    // Organisations côté équipe (lot N7, 26/12/2026).
    GoRoute(path: '/equipe/organisations', builder: (_, _) => const StaffOrgsScreen()),
    // Saisons et fêtes côté équipe (lot N7d, 26/12/2026).
    GoRoute(path: '/equipe/saisons', builder: (_, _) => const StaffSeasonsScreen()),
    GoRoute(path: '/equipe/diffusion', builder: (_, _) => const DiffusionScreen()),
    GoRoute(path: '/equipe/contenus', builder: (_, _) => const ContentsScreen()),
    GoRoute(path: '/mes-billets', builder: (_, _) => const MyTicketsScreen()),
    // Événements d'organisation (lot N4, 25/12/2026) : mes inscriptions, une inscription, mes attestations.
    GoRoute(path: '/mes-formations', builder: (_, _) => const MyFormationsScreen()),
    GoRoute(
      path: '/formations/:id/inscription',
      builder: (_, st) => FormationRegisterScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(path: '/mes-inscriptions', builder: (_, _) => const MyOrgRegistrationsScreen()),
    GoRoute(
      path: '/mon-inscription/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(st.pathParameters['id'] ?? '')
          ? null
          : '/mes-inscriptions',
      builder: (_, st) => OrgRegistrationScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(path: '/mes-attestations', builder: (_, _) => const MyAttestationsScreen()),
    // Mon organisation (lots N2 et N3, 25/12/2026) : fiche, inscription, invitation, en direct.
    GoRoute(path: '/organisation', builder: (_, _) => const OrgSpaceScreen()),
    GoRoute(
      path: '/organisation/invitation/:jeton',
      redirect: (_, st) => RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(st.pathParameters['jeton'] ?? '') ? null : '/organisation',
      builder: (_, st) => OrgInvitationScreen(token: st.pathParameters['jeton']!),
    ),
    GoRoute(
      path: '/e/:slug',
      redirect: (_, st) => RegExp(r'^[a-z0-9-]{3,80}$').hasMatch(st.pathParameters['slug'] ?? '') ? null : '/directs',
      builder: (_, st) => OrgEventScreen(slug: st.pathParameters['slug']!),
    ),
    GoRoute(
      path: '/places-offertes/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(st.pathParameters['id'] ?? '')
          ? null
          : '/directs',
      builder: (_, st) => SponsoredPlaceScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(
      path: '/billet/:ref',
      redirect: (_, st) => RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(st.pathParameters['ref'] ?? '') ? null : '/mes-billets',
      builder: (_, st) => TicketScreen(ref: st.pathParameters['ref']!),
    ),
    GoRoute(
      path: '/entree/:event',
      redirect: (_, st) => RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(st.pathParameters['event'] ?? '') &&
              RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(st.uri.queryParameters['k'] ?? '')
          ? null
          : '/mes-billets',
      builder: (_, st) => EntrySelfScreen(eventId: st.pathParameters['event']!, k: st.uri.queryParameters['k']!),
    ),
    // Urgence Abeille phase 2 (0199) : ruches de quarantaine du détenteur (lien des QR des ruches).
    GoRoute(
      path: '/urgences/ruches',
      builder: (_, st) => QuarantineHivesScreen(qr: st.uri.queryParameters['qr']),
    ),
    GoRoute(path: '/equipe/urgences/ruches', builder: (_, _) => const StaffQuarantineScreen()),
    // Chaîne de paiement (0200) : numéros Mobile Money retenus du compte.
    GoRoute(path: '/compte/numeros', builder: (_, _) => const PayMethodsScreen()),
    // Portefeuille (0203) : ce qui est dû par activité et le rythme de versement.
    GoRoute(path: '/compte/portefeuille', builder: (_, _) => const WalletScreen()),
    GoRoute(
      path: '/urgences/facture/:token',
      redirect: (_, st) => RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(st.pathParameters['token'] ?? '') ? null : '/fil',
      builder: (_, st) => BeeInvoiceScreen(token: st.pathParameters['token']!),
    ),
    GoRoute(
      path: '/invitation-evenement/:token',
      redirect: (_, st) => RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(st.pathParameters['token'] ?? '') ? null : '/fil',
      builder: (_, st) => EventInviteScreen(token: st.pathParameters['token']!),
    ),
    GoRoute(
      path: '/equipe/boites/message/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/boites',
      builder: (_, st) => InboxMessageScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(
      path: '/equipe/boites/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/boites',
      builder: (_, st) => InboxBoxScreen(boxId: st.pathParameters['id']!, title: st.uri.queryParameters['nom'] ?? ''),
    ),
    GoRoute(
      path: '/equipe/urgences/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/urgences',
      builder: (_, st) => BeeAlertStaffDetail(id: st.pathParameters['id']!),
    ),
    GoRoute(path: '/equipe/stock', builder: (_, _) => const StockListScreen()),
    GoRoute(
      path: '/equipe/stock/:id',
      redirect: (_, st) =>
          RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/stock',
      builder: (_, st) => StockDetailScreen(
        productId: st.pathParameters['id']!,
        product: st.extra is Map ? Map<String, dynamic>.from(st.extra! as Map) : null,
      ),
    ),
    GoRoute(
      path: '/equipe/lot/:id',
      redirect: (_, st) =>
          RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/stock',
      builder: (_, st) => LotScreen(lotId: st.pathParameters['id']!),
    ),
    GoRoute(path: '/equipe/preparation', builder: (_, _) => const PreparationListScreen()),
    GoRoute(
      path: '/equipe/preparation/:id',
      redirect: (_, st) =>
          RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/equipe/preparation',
      builder: (_, st) => PreparationScreen(orderId: st.pathParameters['id']!),
    ),
    GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
    GoRoute(path: '/compte', builder: (_, _) => const AccountScreen()),
    // Atelier de la miellerie, relié au poste local (01/01/2027).
    GoRoute(path: '/miellerie', builder: (_, st) => MiellerieScreen(invitation: st.uri.queryParameters['poste'])),
    GoRoute(path: '/scanner', builder: (_, _) => const ScannerScreen()),
    GoRoute(
      path: '/tv-connecter',
      builder: (_, st) => TvApproveScreen(code: st.uri.queryParameters['code'] ?? ''),
    ),
    GoRoute(path: '/tv-installer', builder: (_, _) => const TvInstallScreen()),
    GoRoute(
      path: '/verifier/:code',
      redirect: (_, st) => isValidSerial(st.pathParameters['code'] ?? '') ? null : '/scanner',
      builder: (_, st) => VerifyScreen(code: normalizeSerial(st.pathParameters['code']!)),
    ),
    GoRoute(
      path: '/plateau/:id',
      redirect: (_, st) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/directs',
      builder: (_, st) => LiveStageScreen(streamId: st.pathParameters['id']!),
    ),
    GoRoute(
      path: '/direct/:id',
      redirect: (_, st) =>
          RegExp(r'^[0-9a-f-]{36}$').hasMatch(st.pathParameters['id'] ?? '') ? null : '/directs',
      builder: (_, st) => LiveWatchScreen(id: st.pathParameters['id']!),
    ),
    GoRoute(path: '/caisse', builder: (_, st) => CheckoutScreen(subscriptionId: st.uri.queryParameters['abonnement'])),
    GoRoute(path: '/commandes', builder: (_, _) => const OrdersScreen()),
    GoRoute(path: '/remboursements', builder: (_, _) => const MyRefundsScreen()),
    // La Bourse CORABEILLE (27/12/2026) : page publique, fiche d'offre, « Ma bourse », espace de l'équipe.
    // Espace membre (parité avec /membre du site, 27/12/2026).
    GoRoute(path: '/mes-adresses', builder: (_, _) => const MyAddressesScreen()),
    GoRoute(path: '/mes-favoris', builder: (_, _) => const MyFavoritesScreen()),
    GoRoute(path: '/ma-fidelite', builder: (_, _) => const MyLoyaltyScreen()),
    GoRoute(path: '/mes-paiements', builder: (_, _) => const MyPaymentsScreen()),
    GoRoute(path: '/mes-abonnements', builder: (_, _) => const MySubscriptionsScreen()),
    GoRoute(path: '/aide', builder: (_, _) => const MyRequestsScreen()),
    GoRoute(path: '/parrainage', builder: (_, _) => const MyReferralScreen()),
    GoRoute(path: '/bourse', builder: (_, _) => const BourseScreen()),
    GoRoute(path: '/bourse/offre/:id', builder: (_, st) => BourseOfferScreen(id: st.pathParameters['id']!)),
    GoRoute(path: '/ma-bourse', builder: (_, st) => MyBourseScreen(buyListing: st.uri.queryParameters['acheter'])),
    GoRoute(path: '/equipe/bourse', builder: (_, _) => const StaffBourseScreen()),
    GoRoute(path: '/mes-documents', builder: (_, _) => const MyDocumentsScreen()),
    GoRoute(
      path: '/verification-identite',
      builder: (_, st) => IdentityScreen(only: st.uri.queryParameters['pour']),
    ),
    // Assistance par chat (Chatwoot, serveur 0243) : écran natif.
    GoRoute(path: '/assistance', builder: (_, _) => const SupportChatScreen()),
    GoRoute(path: '/mes-tampons', builder: (_, _) => const MyStampsScreen()),
    GoRoute(path: '/nouvelles', builder: (_, _) => const NewsletterScreen()),
    // Pages publiques du site (parité du 28/12/2026).
    GoRoute(path: '/contact', builder: (_, _) => const ContactScreen()),
    GoRoute(path: '/services', builder: (_, _) => const ServicesScreen()),
    GoRoute(
      path: '/services/:slug',
      builder: (_, st) => PublicItemScreen(kind: 'service', slug: st.pathParameters['slug']!),
    ),
    GoRoute(path: '/opportunites', builder: (_, _) => const OpportunitiesScreen()),
    GoRoute(
      path: '/opportunites/:slug',
      builder: (_, st) => PublicItemScreen(kind: 'opportunite', slug: st.pathParameters['slug']!),
    ),
    GoRoute(path: '/equipe/marketing', builder: (_, _) => const StaffMarketingScreen()),
    GoRoute(path: '/mes-diagnostics', builder: (_, _) => const MyDiagnosticsScreen()),
    GoRoute(path: '/mon-rucher', builder: (_, _) => const BeekeeperRequestScreen()),
    // Carnet de ruchers (parité du 28/12/2026).
    GoRoute(path: '/mes-ruchers', builder: (_, _) => const ApiariesScreen()),
    GoRoute(path: '/equipe/ruchers', builder: (_, _) => const ApiariesScreen(manage: true)),
    GoRoute(path: '/travaux', builder: (_, _) => const OwnerWorksScreen()),
    GoRoute(path: '/mes-missions', builder: (_, _) => const WorkerSpaceScreen()),
    GoRoute(path: '/equipe/travaux', builder: (_, _) => const FieldworkBoardScreen()),
    GoRoute(path: '/mes-boitiers', builder: (_, _) => const HiveBoxesScreen()),
    GoRoute(path: '/equipe/boitiers', builder: (_, _) => const HiveBoxesTeamScreen()),
    GoRoute(path: '/materiel', builder: (_, _) => const LoansCatalogScreen()),
    GoRoute(path: '/mes-prets', builder: (_, _) => const MyLoansScreen()),
    GoRoute(path: '/equipe/prets', builder: (_, _) => const LoansTeamScreen()),
    GoRoute(path: '/equipe/statistiques', builder: (_, _) => const StaffStatsScreen()),
    GoRoute(path: '/equipe/apiculteurs', builder: (_, _) => const StaffBeekeepersScreen()),
    GoRoute(path: '/equipe/partenaires', builder: (_, _) => const StaffPartnersScreen()),
    GoRoute(path: '/equipe/produits', builder: (_, _) => const StaffProductsScreen()),
    GoRoute(path: '/equipe/documents', builder: (_, _) => const StaffCenterScreen()),
    GoRoute(path: '/equipe/images-ia', builder: (_, _) => const StaffAiImagesScreen()),
    GoRoute(path: '/equipe/echanges', builder: (_, _) => const StaffExchangesScreen()),
    GoRoute(path: '/equipe/formulaires', builder: (_, _) => const StaffFormsScreen()),
    GoRoute(
      path: '/commandes/:id',
      builder: (_, state) => OrderDetailScreen(
        id: state.pathParameters['id']!,
        summary: state.extra is OrderSummary
            ? state.extra as OrderSummary
            : null,
      ),
    ),
    GoRoute(
      path: '/a-propos',
      builder: (context, _) => Scaffold(
        appBar: AppBar(),
        body: AboutScreen(api: api),
      ),
    ),
  ]),
);

/// Pages ouvertes par-dessus les onglets : centrées et encadrées sur tablette et ordinateur
/// (WideFrame). Les onglets (StatefulShellRoute) gardent leur propre mise en page.
/// Accueils d'espace et réglages : plus larges sur ordinateur (panneaux côte à côte).
const _kWideRoutes = {'/equipe', '/equipe/organisations', '/equipe/saisons', '/equipe/reglages', '/producteur', '/terrain', '/livreur', '/reglages-notifications', '/affichage', '/miellerie'};

/// Espaces de travail : textes de l'équipe à accepter d'abord.
bool _needsCharters(String path) => path == '/terrain' || path == '/equipe' || path.startsWith('/equipe/');

List<RouteBase> _framed(List<RouteBase> routes) => [
  for (final r in routes)
    if (r is GoRoute && r.builder != null)
      GoRoute(
        path: r.path,
        name: r.name,
        redirect: r.redirect,
        routes: r.routes,
        builder: (c, s) => WideFrame(
          maxWidth: _kWideRoutes.contains(r.path) ? 1280 : 920,
          child: _needsCharters(r.path) ? CharterGate(child: r.builder!(c, s)) : r.builder!(c, s),
        ),
      )
    else
      r,
];

/// Onglets en bas sur téléphone et tablette, rail à gauche sur grand écran (comme le web
/// installé). Toucher l'onglet ouvert revient à son premier écran.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.cart, scope.auth, NotificationCount.instance]),
      builder: (context, _) {
        Widget cartIcon(IconData i) {
          final n = scope.cart.count;
          return n == 0
              ? Icon(i)
              : Badge(label: Text(n > 99 ? '99+' : '$n'), child: Icon(i));
        }

        Widget meIcon(IconData i) {
          final n = scope.auth.signedIn ? NotificationCount.instance.unread : 0;
          return n == 0
              ? Icon(i)
              : Badge(label: Text(n > 99 ? '99+' : '$n'), child: Icon(i));
        }

        final tabs = [
          (
            const Icon(Icons.newspaper_outlined),
            const Icon(Icons.newspaper),
            s.t('feed'),
          ),
          (
            const Icon(Icons.shopping_bag_outlined),
            const Icon(Icons.shopping_bag),
            s.t('shop'),
          ),
          (
            const Icon(Icons.sensors_outlined),
            const Icon(Icons.sensors),
            s.t('lives'),
          ),
          (
            cartIcon(Icons.shopping_cart_outlined),
            cartIcon(Icons.shopping_cart),
            s.t('cart'),
          ),
          (
            meIcon(Icons.person_outline),
            meIcon(Icons.person),
            scope.auth.signedIn ? s.t('me') : s.t('login'),
          ),
        ];
        // Onglets selon l'appareil (lib/core/capabilities.dart) : la télévision ne garde que
        // le fil, les directs et Moi (ni boutique ni panier à la télécommande).
        final shown = DeviceCaps.of(context).form == DeviceForm.tv ? const [0, 2, 4] : const [0, 1, 2, 3, 4];
        final selected = shown.indexOf(shell.currentIndex).clamp(0, shown.length - 1);
        void go(int i) {
          // Retour par vibration (réglage d'accessibilité, actif par défaut).
          if (DisplayScope.maybeOf(context)?.haptics ?? true) {
            HapticFeedback.selectionClick();
          }
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        }

        if (MediaQuery.sizeOf(context).width >= 840) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: selected,
                  onDestinationSelected: (i) => go(shown[i]),
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: SeasonLogo(size: 48),
                  ),
                  destinations: [
                    for (final t in [for (final i in shown) tabs[i]])
                      NavigationRailDestination(
                        icon: t.$1,
                        selectedIcon: t.$2,
                        label: Text(t.$3),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: BeeBubble(
                    child: Column(
                      children: [
                        const UpdateBanner(),
                        Expanded(child: shell),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Scaffold(
          body: BeeBubble(
            child: Column(
              children: [
                const UpdateBanner(),
                Expanded(child: shell),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: selected,
            onDestinationSelected: (i) => go(shown[i]),
            destinations: [
              for (final t in [for (final i in shown) tabs[i]])
                NavigationDestination(
                  icon: t.$1,
                  selectedIcon: t.$2,
                  label: t.$3,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Verrouillage par empreinte ou visage (si la personne l'a activé) à l'ouverture et au retour.
class BiometricGate extends StatefulWidget {
  const BiometricGate({super.key, required this.child});
  final Widget child;
  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate>
    with WidgetsBindingObserver {
  bool _locked = false;
  bool _checked = false;
  bool _authenticating = false;
  bool _failed = false;
  DateTime? _leftAt;

  /// Verrou activé sur cet appareil (lu une fois, puis à chaque retour) : décide sans attendre.
  bool _bioOn = false;

  /// Écran neutre (logo seul) : tant que le réglage n'est pas lu au lancement, et dès que
  /// l'application passe en arrière-plan avec le verrou activé (aperçu des applications récentes
  /// sans données ; audit du 28/12/2026, N-01).
  bool _cover = true;

  /// Verrouillage au retour après au moins 30 s hors de l'application (pas à chaque coup d'œil
  /// sur une autre application, ni pendant la saisie du code de l'appareil).
  static const _grace = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_checked) {
      _checked = true;
      // Réglage activé ou retiré, connexion ou déconnexion : relu aussitôt.
      _auth = AppScope.of(context).auth..addListener(_onAuth);
      _maybeLock();
    }
  }

  AuthService? _auth;
  void _onAuth() => unawaited(_refreshSetting());

  Future<void> _maybeLock() async {
    final auth = AppScope.of(context).auth;
    if (_authenticating) return;
    final on = auth.signedIn && await auth.biometricEnabled();
    if (!mounted) return;
    _bioOn = on;
    if (on) {
      setState(() {
        _locked = true;
        _cover = false;
      });
      await _unlock();
    } else {
      setState(() => _cover = false);
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) return;
    _authenticating = true;
    final scope = AppScope.of(context);
    final reason = S.of(context).t('biometricReason');
    try {
      final ok = await scope.auth.unlock(reason);
      if (mounted) {
        setState(() {
          if (ok) _locked = false;
          _failed = !ok;
        });
      }
    } finally {
      _authenticating = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // La fenêtre de l'empreinte ou du code met l'application en pause : on l'ignore.
    if (_authenticating) return;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (state == AppLifecycleState.paused) _leftAt ??= DateTime.now();
      if (_bioOn && !_locked && !_cover) setState(() => _cover = true);
    } else if (state == AppLifecycleState.resumed) {
      final away = _leftAt == null ? Duration.zero : DateTime.now().difference(_leftAt!);
      _leftAt = null;
      if (_bioOn && away >= _grace && !_locked) {
        // Verrouillé tout de suite (pas d'image des données avant l'empreinte), puis relu.
        setState(() {
          _locked = true;
          _cover = false;
        });
        unawaited(_unlock());
      } else if (_cover) {
        setState(() => _cover = false);
        // Réglage changé entre-temps (activé ou retiré) : relu sans bloquer.
        unawaited(_refreshSetting());
      }
    }
  }

  Future<void> _refreshSetting() async {
    final auth = _auth;
    if (auth == null) return;
    final on = auth.signedIn && await auth.biometricEnabled();
    if (mounted) _bioOn = on;
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuth);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // L'application reste montée sous l'écran neutre ou verrouillé : pile de navigation et saisies
    // gardées ; elle n'est ni visible, ni touchable, ni lue par le lecteur d'écran.
    final hide = _cover || _locked;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(excluding: hide, child: widget.child),
        if (_locked)
          _lockScreen(context)
        else if (_cover)
          Scaffold(key: const Key('privacy-cover'), body: Center(child: SeasonLogo(size: 96))),
      ],
    );
  }

  Widget _lockScreen(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SeasonLogo(size: 96),
            const SizedBox(height: 16),
            Text(s.t('locked'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            if (_failed) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(s.t('unlockFailed'), textAlign: TextAlign.center),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton.icon(
              key: const Key('unlock'),
              onPressed: _unlock,
              icon: const Icon(Icons.fingerprint),
              label: Text(s.t('unlock')),
            ),
            TextButton(
              onPressed: () async {
                await AppScope.of(context).auth.signOut();
                if (mounted) setState(() => _locked = false);
              },
              child: Text(s.t('signOutInstead')),
            ),
          ],
        ),
      ),
    );
  }
}


/// Adresse inconnue : retour au Fil, sans message technique.
class _UnknownPage extends StatelessWidget {
  const _UnknownPage();
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) context.go('/fil');
    });
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
