// Bienvenue et guide (propriétaire, 04/12/2026 : « écran de bienvenue, d'instruction et guide »).
// Six vues à la première ouverture ; « Passer » ou « Commencer » ouvre l'application ;
// « Revoir le guide de bienvenue » (À propos) le rejoue.
import 'package:material_ui/material_ui.dart';

import '../core/welcome.dart';
import '../strings.dart';
import '../theme.dart';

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
    if (_seen == false) return WelcomeScreen(onDone: _done);
    return widget.child;
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _i = 0;

  static const _slides = [
    (null, 'w1Title', 'w1Text'),
    (Icons.newspaper_outlined, 'w2Title', 'w2Text'),
    (Icons.shopping_cart_outlined, 'w3Title', 'w3Text'),
    (Icons.sensors_outlined, 'w4Title', 'w4Text'),
    (Icons.person_outline, 'w5Title', 'w5Text'),
    (Icons.system_update_outlined, 'w6Title', 'w6Text'),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final gold = theme.brightness == Brightness.dark
        ? Brand.goldTextDark
        : Brand.goldTextLight;
    final last = _i == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: widget.onDone,
                    style: TextButton.styleFrom(foregroundColor: gold),
                    child: Text(s.t('skip')),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (i) => setState(() => _i = i),
                    children: [
                      for (final (icon, title, text) in _slides)
                        SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            children: [
                              const SizedBox(height: 32),
                              if (icon == null)
                                Image.asset(
                                  'assets/brand/logo.png',
                                  width: 160,
                                  height: 160,
                                )
                              else
                                Container(
                                  width: 140,
                                  height: 140,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Brand.gold.withValues(alpha: 0.18),
                                  ),
                                  child: Icon(icon, size: 64, color: gold),
                                ),
                              const SizedBox(height: 32),
                              Text(
                                s.t(title),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                s.t(text),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Semantics(
                  label: '${_i + 1} / ${_slides.length}',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var k = 0; k < _slides.length; k++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.all(4),
                          width: k == _i ? 24 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: k == _i
                                ? Brand.gold
                                : theme.colorScheme.outline,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: last
                          ? widget.onDone
                          : () => _pages.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOut,
                            ),
                      child: Text(s.t(last ? 'start' : 'next')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
