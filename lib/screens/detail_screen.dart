// Fiche détaillée (produit avec ses variantes, formation, évènement, article), dans la langue de
// la personne. Partage natif du lien public de la fiche.
import 'member_space.dart' show FavoriteButton;
import 'package:material_ui/material_ui.dart';

import 'event_tickets.dart';
import 'formation_registration.dart' show FormationSection;
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.type, required this.id});
  final ContentType type;
  final String id;
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  Future<Item>? _future;
  Item? _variant;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _fetch();
  }

  Future<Item> _fetch() => AppScope.of(
    context,
  ).api.detail(widget.type, widget.id, lang: S.of(context).lang);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      body: FutureBuilder<Item>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return SafeArea(
              child: Column(
                children: [
                  const BackButton(),
                  ErrorState(
                    snap.error!,
                    onRetry: () => setState(() {
                      _future = _fetch();
                    }),
                  ),
                ],
              ),
            );
          }
          final item = snap.data!;
          final shown = _variant ?? item;
          final t = Theme.of(context).textTheme;
          final url = item.raw['url'] is String
              ? item.raw['url'] as String
              : null;
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 280,
                actions: [
                  // Favoris du membre (parité avec le site, 27/12/2026) : produits, formations, événements.
                  if (widget.type != ContentType.articles)
                    FavoriteButton(
                      kind: switch (widget.type) {
                        ContentType.formations => 'formation',
                        ContentType.evenements => 'event',
                        _ => 'product',
                      },
                      targetId: widget.id,
                    ),
                  if (url != null)
                    IconButton(
                      tooltip: s.t('share'),
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(text: '${item.title}\n$url'),
                      ),
                    ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: NetImage(shown.image ?? item.image, radius: 0),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverList.list(
                  children: [
                    Text(item.title, style: t.headlineSmall),
                    const SizedBox(height: 8),
                    ..._facts(context, item, shown),
                    if (item.variants.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(s.t('variants'), style: t.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final v in [item, ...item.variants])
                            ChoiceChip(
                              label: Text(v.title),
                              selected: shown.id == v.id,
                              onSelected: (_) => setState(
                                () => _variant = v.id == item.id ? null : v,
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (item.type == ContentType.produits) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: shown.inStock
                            ? () {
                                AppScope.of(context).cart.add(shown);
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    SnackBar(content: Text(s.t('added'))),
                                  );
                              }
                            : null,
                        icon: const Icon(Icons.add_shopping_cart),
                        label: Text(
                          shown.inStock ? s.t('addToCart') : s.t('outOfStock'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SelectableText(item.body, style: t.bodyLarge),
                    if (item.raw['specifications'] is String) ...[
                      const SizedBox(height: 20),
                      Text(s.t('specifications'), style: t.titleMedium),
                      const SizedBox(height: 6),
                      Text(item.raw['specifications'] as String),
                    ],
                    if (item.raw['usage_tips'] is String) ...[
                      const SizedBox(height: 20),
                      Text(s.t('usageTips'), style: t.titleMedium),
                      const SizedBox(height: 6),
                      Text(item.raw['usage_tips'] as String),
                    ],
                    if (item.raw['instructor'] is Map) ...[
                      const SizedBox(height: 20),
                      Text(s.t('instructor'), style: t.titleMedium),
                      const SizedBox(height: 6),
                      Text('${(item.raw['instructor'] as Map)['name']}'),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _facts(BuildContext context, Item item, Item shown) {
    final s = S.of(context);
    final gold = TextStyle(
      color: goldText(context),
      fontWeight: FontWeight.w600,
      fontSize: 18,
    );
    switch (item.type) {
      case ContentType.produits:
        return [
          Row(
            children: [
              Text(fcfa(context, shown.priceXof), style: gold),
              if ((shown.comparePriceXof ?? 0) > (shown.priceXof ?? 0)) ...[
                const SizedBox(width: 8),
                Text(
                  fcfa(context, shown.comparePriceXof),
                  style: const TextStyle(
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
            ],
          ),
          if (shown.meta != null) Text(shown.meta!),
        ];
      case ContentType.formations:
        return [
          Text(
            item.priceXof == 0 ? s.t('free') : fcfa(context, item.priceXof),
            style: gold,
          ),
          if (item.meta != null) Text(item.meta!),
          const SizedBox(height: 12),
          FormationSection(id: widget.id),
        ];
      case ContentType.evenements:
        return [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event, color: Brand.gold),
            title: Text(dateTime(context, item.startsAt)),
          ),
          if (item.place != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined, color: Brand.gold),
              title: Text(item.place!),
            ),
          EventTicketsSection(eventId: widget.id),
        ];
      case ContentType.articles:
        return [if (item.meta != null) Text(item.meta!)];
    }
  }
}
