// Bienvenue, guide et autorisations (propriétaire, 04/12 et 08/12/2026 : « écran de bienvenue,
// d'instruction et guide », « animé, professionnel », « demander dès l'ouverture l'accès au micro,
// aux notifications, à la caméra, au stockage… »). Fond noir de la charte avec alvéoles dorées qui
// dérivent, abeille vivante, illustrations qui entrent en douceur, puis une page d'autorisations
// (téléphone et tablette) avant d'ouvrir l'application. « Revoir le guide » dans À propos.
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/welcome.dart';
import '../strings.dart';
import '../theme.dart';
import '../core/display.dart' show DisplayScope;
import '../ui/bee.dart';
import '../ui/hive_art.dart';

/// Affiche le guide tant qu'il n'a pas été vu sur cet appareil.
class WelcomeGate extends StatefulWidget {
  const WelcomeGate({super.key, required this.store, required this.child});
  final WelcomeStore store;
  final Widget child;

  /// Rejoue le guide (depuis À propos).
  static void replay(BuildContext context) =>
      context.findAncestorStateOfType<_WelcomeGateState>()?._show();

  @override
  State<WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends State<WelcomeGate> {
  bool? _seen;

  @override
  void initState() {
    super.initState();
    widget.store.seen().then((v) {
      if (mounted) setState(() => _seen = v);
    });
  }

  void _show() => setState(() => _seen = false);

  Future<void> _done() async {
    setState(() => _seen = true);
    await widget.store.setSeen(true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _seen == false
          ? WelcomeScreen(key: const ValueKey('welcome'), onDone: _done)
          : KeyedSubtree(key: const ValueKey('app'), child: widget.child),
    );
  }
}

/// Autorisations demandées sur téléphone et tablette.
bool get _mobile {
  try {
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onDone, this.askPermissions});
  final VoidCallback onDone;

  /// Page des autorisations (par défaut : téléphone et tablette seulement).
  final bool? askPermissions;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  final _pages = PageController();
  int _i = 0;
  bool? _intro;
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );

  static const _slides = [
    (null, 'w1Title', 'w1Text'),
    (Icons.dynamic_feed_rounded, 'w2Title', 'w2Text'),
    (Icons.shopping_bag_rounded, 'w3Title', 'w3Text'),
    (Icons.live_tv_rounded, 'w4Title', 'w4Text'),
    (Icons.account_circle_rounded, 'w5Title', 'w5Text'),
    (Icons.system_update_rounded, 'w6Title', 'w6Text'),
  ];

  bool get _permissions => widget.askPermissions ?? _mobile;
  int get _count => _slides.length + (_permissions ? 1 : 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ouverture animée une fois, avant les vues (pas en mouvement réduit).
    _intro ??= !stillMotion(context);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!still && !_drift.isAnimating && !_isTest) _drift.repeat();
  }

  static final bool _isTest = () {
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }();

  @override
  void dispose() {
    _pages.dispose();
    _drift.dispose();
    super.dispose();
  }

  void _next() => _pages.nextPage(
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );

  void _back() => _pages.previousPage(
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );

  /// Langue de l'application, choisie dès la première vue (comme les applications pro).
  Widget _language(ThemeData theme) {
    final prefs = DisplayScope.maybeOf(context);
    final cur = prefs?.language ?? Localizations.localeOf(context).languageCode;
    return Container(
      margin: const EdgeInsets.only(right: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Brand.gold.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final l in const ['fr', 'en'])
            InkWell(
              key: Key('welcome-lang-$l'),
              borderRadius: BorderRadius.circular(20),
              onTap: prefs == null ? null : () => prefs.update((x) => x.language = l),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: cur == l ? Brand.gold : null,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  l.toUpperCase(),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cur == l ? Brand.black : Brand.wax,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final last = _i == _count - 1;
    // Le guide garde toujours l'ambiance de la charte (noir et or), quel que soit le thème.
    final theme = buildTheme(Brightness.dark);
    if (_intro == true) {
      return IntroAnimation(onDone: () => setState(() => _intro = false));
    }
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: Brand.black,
        body: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, _) => CustomPaint(
                  painter: HoneycombPainter(
                    color: Brand.gold.withValues(alpha: 0.10),
                    cell: 26,
                    phase: _drift.value * 26 * math.sqrt(3) * 2,
                  ),
                ),
              ),
            ),
            // Halo doré derrière l'illustration.
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.35),
                      radius: 1.1,
                      colors: [
                        Brand.gold.withValues(alpha: 0.20),
                        Brand.gold.withValues(alpha: 0.07),
                        Brand.gold.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width >= 700 ? 980 : 560,
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                        child: Row(
                          children: [
                            Image.asset(
                              'assets/brand/logo.png',
                              width: 32,
                              height: 32,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'CORABEILLE',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontFamily: 'Playfair Display',
                                letterSpacing: 1.2,
                                color: Brand.goldTextDark,
                              ),
                            ),
                            const Spacer(),
                            _language(theme),
                            if (!last)
                              TextButton(
                                onPressed: widget.onDone,
                                style: TextButton.styleFrom(
                                  foregroundColor: Brand.wax,
                                ),
                                child: Text(s.t('skip')),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: PageView(
                          controller: _pages,
                          onPageChanged: (i) => setState(() => _i = i),
                          children: [
                            for (var k = 0; k < _slides.length; k++)
                              _Slide(
                                active: _i == k,
                                icon: _slides[k].$1,
                                title: s.t(_slides[k].$2),
                                text: s.t(_slides[k].$3),
                              ),
                            if (_permissions) _PermissionsPage(active: last),
                          ],
                        ),
                      ),
                      _Dots(count: _count, index: _i),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                        child: Row(
                          children: [
                            if (_i > 0) ...[
                              OutlinedButton.icon(
                                key: const Key('welcome-back'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 54),
                                  foregroundColor: Brand.wax,
                                ),
                                onPressed: _back,
                                icon: const Icon(Icons.chevron_left),
                                label: Text(s.t('back')),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: last ? widget.onDone : _next,
                            child: Text(s.t(last ? 'start' : 'next')),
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

/// Une vue du guide : l'illustration s'agrandit et le texte monte en douceur à l'arrivée.
/// Téléphone : l'une sous l'autre ; tablette et ordinateur : côte à côte.
class _Slide extends StatelessWidget {
  const _Slide({
    required this.active,
    required this.icon,
    required this.title,
    required this.text,
  });
  final bool active;
  final IconData? icon;
  final String title;
  final String text;

  Widget _art(Duration d) => AnimatedScale(
    scale: active ? 1 : 0.7,
    duration: d,
    curve: Curves.easeOutBack,
    child: AnimatedOpacity(
      opacity: active ? 1 : 0.2,
      duration: d,
      child: icon == null
          ? SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Image.asset('assets/brand/logo.png', width: 170, height: 170),
                  const Positioned(right: 0, top: 8, child: LiveBee(size: 64)),
                ],
              ),
            )
          : HoneyCell(icon: icon!, size: 220),
    ),
  );

  Widget _words(ThemeData theme, Duration d, TextAlign align) => AnimatedSlide(
    offset: active ? Offset.zero : const Offset(0, 0.25),
    duration: d,
    curve: Curves.easeOutCubic,
    child: AnimatedOpacity(
      opacity: active ? 1 : 0,
      duration: d,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: align == TextAlign.start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Text(title, textAlign: align, style: theme.textTheme.headlineMedium?.copyWith(color: Brand.wax)),
          const SizedBox(height: 16),
          Container(width: 48, height: 1, color: Brand.gold.withValues(alpha: 0.7)),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: align,
            style: theme.textTheme.bodyLarge?.copyWith(color: Brand.wax.withValues(alpha: 0.8), height: 1.5),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const d = Duration(milliseconds: 300);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    if (wide) {
      // Tablette et ordinateur : illustration à gauche, texte à droite.
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Row(
          children: [
            Expanded(child: Center(child: _art(d))),
            const SizedBox(width: 32),
            Expanded(child: _words(theme, d, TextAlign.start)),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          const SizedBox(height: 24),
          _art(d),
          const SizedBox(height: 32),
          _words(theme, d, TextAlign.center),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count;
  final int index;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${index + 1} / $count',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var k = 0; k < count; k++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.all(4),
            width: k == index ? 26 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: k == index
                  ? Brand.gold
                  : Brand.wax.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    ),
  );
}

/// Autorisations : chacune expliquée, demandée d'un geste, ou toutes d'un coup.
class _PermissionsPage extends StatefulWidget {
  const _PermissionsPage({required this.active});
  final bool active;
  @override
  State<_PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<_PermissionsPage> {
  final _status = <Permission, PermissionStatus>{};

  static final _items = <(Permission, IconData, String, String)>[
    (
      Permission.notification,
      Icons.notifications_active_rounded,
      'p_notif',
      'p_notifWhy',
    ),
    (
      Permission.locationWhenInUse,
      Icons.location_on_rounded,
      'p_location',
      'p_locationWhy',
    ),
    (Permission.microphone, Icons.mic_rounded, 'p_micro', 'p_microWhy'),
    (Permission.camera, Icons.photo_camera_rounded, 'p_camera', 'p_cameraWhy'),
    (Permission.photos, Icons.photo_library_rounded, 'p_photos', 'p_photosWhy'),
  ];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    for (final (p, _, _, _) in _items) {
      try {
        _status[p] = await p.status;
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _ask(Permission p) async {
    try {
      final st = await p.request();
      if (st.isPermanentlyDenied) await openAppSettings();
      _status[p] = st;
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _askAll() async {
    for (final (p, _, _, _) in _items) {
      if (_status[p]?.isGranted == true) continue;
      try {
        _status[p] = await p.request();
      } catch (_) {}
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      children: [
        Text(
          s.t('p_title'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(color: Brand.wax),
        ),
        const SizedBox(height: 8),
        Text(
          s.t('p_intro'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: Brand.wax.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(height: 16),
        for (final (p, icon, title, why) in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                leading: CircleAvatar(
                  backgroundColor: Brand.gold.withValues(alpha: 0.2),
                  child: Icon(icon, color: Brand.goldTextDark),
                ),
                title: Text(
                  s.t(title),
                  style: const TextStyle(
                    color: Brand.wax,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  s.t(why),
                  style: TextStyle(color: Brand.wax.withValues(alpha: 0.7)),
                ),
                trailing: _status[p]?.isGranted == true
                    ? const Icon(Icons.check_circle, color: Color(0xFF6BCB77))
                    : TextButton(
                        onPressed: () => _ask(p),
                        child: Text(s.t('p_allow')),
                      ),
              ),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Brand.goldTextDark,
            side: const BorderSide(color: Brand.gold),
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: _askAll,
          icon: const Icon(Icons.done_all_rounded),
          label: Text(s.t('p_allowAll')),
        ),
        const SizedBox(height: 8),
        Text(
          s.t('p_later'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: Brand.wax.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}
