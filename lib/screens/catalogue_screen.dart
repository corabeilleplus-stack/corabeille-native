// Catalogue (onglets « Boutique » et « Directs / Formations ») : liste paginée des contenus
// publiés, avec recherche, comme la boutique du site.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../ui/common.dart';

class CatalogueList extends StatefulWidget {
  const CatalogueList({
    super.key,
    required this.type,
    this.searchable = false,
    this.query,
  });
  final ContentType type;
  final bool searchable;

  /// Recherche demandée de l'extérieur (commande vocale, partage vers CORABEILLE).
  final String? query;
  @override
  State<CatalogueList> createState() => _CatalogueListState();
}

class _CatalogueListState extends State<CatalogueList>
    with AutomaticKeepAliveClientMixin {
  final _items = <Item>[];
  int? _next = 0;
  bool _loading = false;
  Object? _error;
  late String _q = widget.query ?? '';
  late final _searchCtl = TextEditingController(text: widget.query ?? '');
  Timer? _debounce;

  @override
  void didUpdateWidget(CatalogueList old) {
    super.didUpdateWidget(old);
    if (widget.query != null && widget.query != old.query) {
      _q = widget.query!;
      _searchCtl.text = _q;
      _load(reset: true);
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items.isEmpty && _next == 0 && !_loading) _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    final page = reset ? 0 : _next;
    if (page == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = AppScope.of(context).api;
      final lang = S.of(context).lang;
      final res = await api.catalogue(
        widget.type,
        q: _q,
        page: page,
        lang: lang,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.items);
        _next = res.nextPage;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _q = q;
      _load(reset: true);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = S.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 1100
        ? 4
        : width >= 700
        ? 3
        : 2;
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: CustomScrollView(
        slivers: [
          if (widget.searchable)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: SearchBar(
                  controller: _searchCtl,
                  hintText: s.t('searchHint'),
                  leading: const Icon(Icons.search),
                  onChanged: _search,
                ),
              ),
            ),
          if (_error != null && _items.isEmpty)
            SliverToBoxAdapter(
              child: ErrorState(_error!, onRetry: () => _load(reset: true)),
            )
          else if (!_loading && _items.isEmpty)
            SliverToBoxAdapter(
              child: EmptyState(
                _q.isNotEmpty
                    ? s.t('noResult')
                    : widget.type == ContentType.produits
                    ? s.t('emptyShop')
                    : s.t('emptyList'),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.72,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => ItemCard(
                    _items[i],
                    onTap: () => context.push(
                      '/fiche/${_items[i].type.name}/${Uri.encodeComponent(_items[i].id)}',
                    ),
                  ),
                  childCount: _items.length,
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator()
                    : _next != null && _items.isNotEmpty
                    ? OutlinedButton(
                        onPressed: _load,
                        child: Text(s.t('loadMore')),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Onglet « Boutique ».
class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key, this.query});
  final String? query;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).t('shop'))),
    body: CatalogueList(
      type: ContentType.produits,
      searchable: true,
      query: query,
    ),
  );
}

/// Onglet « Directs » : évènements à venir et formations.
class LivesScreen extends StatelessWidget {
  const LivesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('lives')),
          bottom: TabBar(
            tabs: [
              Tab(text: s.t('events')),
              Tab(text: s.t('trainings')),
              Tab(text: s.t('articles')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            CatalogueList(type: ContentType.evenements),
            CatalogueList(type: ContentType.formations),
            CatalogueList(type: ContentType.articles),
          ],
        ),
      ),
    );
  }
}
