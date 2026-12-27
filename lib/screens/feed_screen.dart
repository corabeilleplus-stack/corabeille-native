// Fil d'accueil (onglet « Fil », comme l'application web installée) : produits, évènements à
// venir, formations et articles publiés, et les contacts officiels.
import 'notifications_screen.dart' show NotificationBell;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/phone_call.dart';
import '../core/shortcuts.dart' show routeForLink;
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/my_space.dart';
import 'bourse.dart' show BourseMarketsSection;
import 'guide_screen.dart' show HelpButton;
import '../ui/season.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});
  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  Future<Showcase>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.showcase();
  }

  Future<void> _reload() async {
    final f = AppScope.of(context).api.showcase();
    setState(() => _future = f);
    await f.catchError((_) => Showcase.fromJson(const {}));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (!railShowsLogo(context)) ...[
              SeasonLogo(size: 32),
              const SizedBox(width: 10),
            ],
            const Flexible(child: Text('CORABEILLE', overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          const HelpButton(),
          const NotificationBell(),
          IconButton(
            tooltip: S.of(context).t('d_title'),
            icon: const Icon(Icons.accessibility_new),
            onPressed: () => context.push('/affichage'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<Showcase>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(
                children: [ErrorState(snap.error!, onRetry: _reload)],
              );
            }
            final sc = snap.data!;
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Text(s.t('welcome'), style: t.headlineSmall),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(s.t('tagline')),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SeasonBanner(),
                ),
                const MySpaceCard(),
                if (sc.isEmpty) EmptyState(s.t('emptyFeed')),
                for (final a in sc.announcements) _AnnouncementCard(a),
                _Section(s.t('products'), sc.products),
                _Section(s.t('events'), sc.events),
                _Section(s.t('trainings'), sc.formations),
                const BourseMarketsSection(),
                _Section(s.t('articles'), sc.posts),
                _Contact(sc.company),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Annonce du Fil : image, titre, texte et bouton vers la page indiquée (lien interne seulement).
class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard(this.a);
  final Announcement a;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final route = a.linkPath == null ? null : routeForLink(Uri.parse('https://corabeille.com${a.linkPath}'));
    return Card(
      key: Key('ann-${a.id}'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (a.imageUrl != null)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                a.imageUrl!,
                fit: BoxFit.cover,
                semanticLabel: a.title,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  if (a.pinned) ...[Icon(Icons.push_pin, size: 18, color: goldText(context)), const SizedBox(width: 6)],
                  Expanded(child: Text(a.title, style: t.titleMedium)),
                ]),
                if (a.body != null && a.body!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(a.body!),
                ],
                if (route != null) ...[
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () {
                      const tabs = {'/fil', '/boutique', '/directs', '/panier', '/moi'};
                      tabs.contains(route) ? context.go(route) : context.push(route);
                    },
                    child: Text(a.linkLabel ?? S.of(context).t('ann_open')),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.items);
  final String title;
  final List<Item> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        SizedBox(
          height: 250,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => ItemCard(
              items[i],
              width: 180,
              onTap: () => context.push(
                '/fiche/${items[i].type.name}/${Uri.encodeComponent(items[i].id)}',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Contact extends StatelessWidget {
  const _Contact(this.company);
  final Company company;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (company.phone.isEmpty && company.email.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t('contact'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (company.whatsapp.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(company.whatsapp),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('WhatsApp'),
                    ),
                  if (company.phone.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () =>
                          callNumber(context, company.phone),
                      icon: const Icon(Icons.call_outlined),
                      label: Text(company.phoneLabel),
                    ),
                  if (company.email.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () =>
                          launchUrl(Uri.parse('mailto:${company.email}')),
                      icon: const Icon(Icons.mail_outline),
                      label: Text(company.email),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
