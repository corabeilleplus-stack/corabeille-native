// Accueil : logo, état du serveur et nouveautés publiées par le serveur (/api/version).
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../strings.dart';
import '../theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.api});
  final Api api;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<ServerVersion?> _load = _fetch();

  Future<ServerVersion?> _fetch() async {
    try {
      return await widget.api.version();
    } catch (_) {
      return null;
    }
  }

  Future<void> _refresh() async {
    final f = _fetch();
    setState(() => _load = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: RefreshIndicator(
        color: Brand.gold,
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                child: Row(children: [
                  Semantics(
                    label: 'CORABEILLE',
                    image: true,
                    child: Image.asset('assets/brand/logo.png', width: 64, height: 64),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.t('welcome'), style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text(s.t('tagline'),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ]),
                  ),
                ]),
              ),
            ),
            FutureBuilder<ServerVersion?>(
              future: _load,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator(color: Brand.gold)),
                  );
                }
                final v = snap.data;
                if (v == null) return SliverToBoxAdapter(child: _Offline(onRetry: _refresh));
                final items = <(DateTime?, ReleaseItem)>[
                  for (final r in v.releases)
                    for (final it in r.items)
                      if (it.audience.contains('all')) (r.date, it),
                ];
                return SliverList.list(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(children: [
                      Icon(Icons.check_circle, size: 18, color: theme.colorScheme.secondary),
                      const SizedBox(width: 8),
                      Text(s.t('online'), style: theme.textTheme.bodySmall),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                    child: Text(s.t('news'), style: theme.textTheme.titleLarge),
                  ),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(s.t('newsEmpty')),
                    ),
                  for (final (date, it) in items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (date != null)
                              Text(
                                MaterialLocalizations.of(context).formatMediumDate(date),
                                style: theme.textTheme.labelMedium?.copyWith(color: goldText(context)),
                              ),
                            const SizedBox(height: 6),
                            Text(it.text(s.lang), style: theme.textTheme.bodyMedium),
                          ]),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Offline extends StatelessWidget {
  const _Offline({required this.onRetry});
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.wifi_off, color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 12),
              Expanded(child: Text(s.t('offline'))),
            ]),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: Text(s.t('retry'))),
          ]),
        ),
      ),
    );
  }
}
