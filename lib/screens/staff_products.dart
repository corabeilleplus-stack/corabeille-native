// Fiches produits de la boutique (parité du 28/12/2026) : même page que le site (/admin/boutique).
// Lecture par productsStaffList (administration, gérant boutique ; brouillons et variantes compris),
// écritures par productCommand / toggleCatalogue / variantCommand (rôles et champs vérifiés par le
// serveur). Une nouvelle fiche n'a ni prix ni stock inventés : ils sont à saisir ; elle reste en
// brouillon. En modification, seuls les champs changés sont envoyés (le stock seulement s'il change).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/media_field.dart';
import '../theme.dart';

const kCatalogRoles = {'admin', 'shop_manager'};
const kProductCategories = ['hive_equipment', 'protection', 'hive_products', 'starter_kits', 'consumables', 'services'];
const _filters = ['all', 'published', 'draft', 'low', 'noWeight'];
const _axisPresets = ['contenance', 'poids', 'format', 'conditionnement', 'couleur', 'taille'];

void _snack(BuildContext context, String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Article physique livré sans poids : la livraison serait calculée pour 1 kg.
bool missingWeight(Map<String, dynamic> p) => p['kind'] != 'service' && p['requires_delivery'] != false && p['weight_grams'] == null;
bool isLowStock(Map<String, dynamic> p) =>
    p['kind'] != 'service' && p['low_stock_threshold'] != null && (asIntOrNull(p['stock']) ?? 0) <= (asIntOrNull(p['low_stock_threshold']) ?? 0);

/// CSV du catalogue (cellules protégées contre les formules de tableur).
String catalogCsv(S s, List<Map<String, dynamic>> products) {
  String cell(Object? v) {
    var t = '${v ?? ''}';
    if (RegExp(r'^[=+\-@\t\r]').hasMatch(t)) t = "'$t";
    return RegExp(r'[;"\n\r]').hasMatch(t) ? '"${t.replaceAll('"', '""')}"' : t;
  }

  final head = ['Nom', 'Référence', 'Catégorie', 'Prix (F CFA)', 'Prix barré', 'Stock', 'Seuil bas', 'Poids (g)', 'Publié', 'Mis en avant', 'Nature'];
  final rows = [
    for (final p in products)
      [
        p['name'],
        p['sku'] ?? '',
        s.has('fp_categories_${p['category']}') ? s.t('fp_categories_${p['category']}') : p['category'],
        p['price'] ?? '',
        p['compare_price'] ?? '',
        p['kind'] == 'service' ? '' : (p['stock'] ?? ''),
        p['kind'] == 'service' ? '' : (p['low_stock_threshold'] ?? ''),
        p['weight_grams'] ?? '',
        p['is_published'] == true ? 'oui' : 'non',
        p['is_featured'] == true ? 'oui' : 'non',
        p['kind'] == 'service' ? 'service' : 'article',
      ],
  ];
  return [head, ...rows].map((r) => r.map(cell).join(';')).join('\r\n');
}

class StaffProductsScreen extends StatefulWidget {
  const StaffProductsScreen({super.key});
  @override
  State<StaffProductsScreen> createState() => _StaffProductsScreenState();
}

class _StaffProductsScreenState extends State<StaffProductsScreen> {
  final _items = <Map<String, dynamic>>[];
  final _variants = <String, List<Map<String, dynamic>>>{};
  int? _next;
  bool _loading = false;
  Object? _error;
  String _search = '', _filter = 'all';
  Timer? _debounce;
  Map<String, dynamic>? _review, _alerts;
  final _selected = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(() => _load(reset: true)));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    final api = AppScope.of(context).api;
    setState(() => (_loading = true, _error = null));
    try {
      final r = jsonMap(await api.fn('productsStaffList', {
        if (!reset && _next != null) 'cursor': _next,
        if (_search.trim().isNotEmpty) 'search': _search.trim(),
      }));
      if (reset) {
        Map<String, dynamic>? review, alerts;
        try {
          review = jsonMap(await api.fn('productsPendingReview', {}));
        } catch (_) {}
        try {
          alerts = jsonMap(await api.fn('stockAlerts', {}));
        } catch (_) {}
        _review = review;
        _alerts = alerts;
      }
      if (!mounted) return;
      setState(() {
        if (reset) {
          _items.clear();
          _variants.clear();
          _selected.clear();
        }
        _items.addAll(jsonList(r['items']));
        for (final v in jsonList(r['variants'])) {
          (_variants['${v['parent_id']}'] ??= []).add(v);
        }
        _next = r['has_more'] == true ? asIntOrNull(r['next_cursor']) : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _write(String fn, Map<String, dynamic> body, String done) async {
    final s = S.of(context);
    try {
      final r = await AppScope.of(context).api.fn(fn, body);
      if (!mounted) return true;
      final notice = r is Map ? r['notice'] : null;
      _snack(context, notice is String ? notice : s.t(done));
      return true;
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
      return false;
    }
  }

  Future<void> _open({Map<String, dynamic>? product, Map<String, dynamic>? copy}) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ProductFormScreen(product: product, copy: copy, variants: product == null ? const [] : (_variants['${product['id']}'] ?? const [])),
    ));
    if (saved == true) await _load(reset: true);
  }

  bool _lowGroup(Map<String, dynamic> p) {
    final v = _variants['${p['id']}'];
    return v != null && v.isNotEmpty ? v.any(isLowStock) : isLowStock(p);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final shown = _items.where((p) => switch (_filter) {
          'published' => p['is_published'] == true,
          'draft' => p['is_published'] != true,
          'low' => _lowGroup(p),
          'noWeight' => missingWeight(p),
          _ => true,
        }).toList();
    final review = jsonList(_review?['items']);
    final alerts = _alerts;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('fp_title')), actions: [
        IconButton(
          key: const Key('pr-csv'),
          tooltip: s.t('fp_exportAll'),
          icon: const Icon(Icons.ios_share),
          onPressed: _items.isEmpty
              ? null
              : () => SharePlus.instance.share(ShareParams(
                    files: [XFile.fromData(Uint8List.fromList(utf8.encode('\uFEFF${catalogCsv(s, _items)}')), mimeType: 'text/csv', name: 'catalogue.csv')],
                    fileNameOverrides: const ['catalogue.csv'],
                  )),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(key: const Key('pr-add'), onPressed: () => _open(), icon: const Icon(Icons.add), label: Text(s.t('fp_add'))),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
          if (alerts != null)
            Card(
              child: SwitchListTile(
                key: const Key('pr-alerts'),
                value: alerts['enabled'] == true,
                title: Text(s.t('fp_alerts_title')),
                subtitle: Text(alerts['ready'] != true ? s.t('fp_alerts_notReady') : alerts['can_switch'] == true ? s.t('fp_alerts_help') : s.t('fp_alerts_adminOnly')),
                onChanged: alerts['ready'] != true || alerts['can_switch'] != true
                    ? null
                    : (v) async {
                        if (await _write('stockAlertsSave', {'enabled': v}, v ? 'fp_alerts_on' : 'fp_alerts_off')) await _load(reset: true);
                      },
              ),
            ),
          if (review.isNotEmpty)
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(s.t('fpr_review_title', {'count': '${review.length}'}), style: Theme.of(context).textTheme.titleMedium),
                  Text(s.t(_review?['can_approve'] == true ? 'fpr_review_help' : 'fpr_review_adminOnly'), style: Theme.of(context).textTheme.bodySmall),
                  for (final p in review)
                    ListTile(
                      key: Key('pr-rev-${p['id']}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text('${p['name']}${p['sku'] != null ? ' · ${p['sku']}' : ''}'),
                      subtitle: Text([
                        s.t('fpr_review_received', {'date': dateTime(context, DateTime.tryParse('${p['created_at']}')?.toLocal())}),
                        s.t('fpr_review_stock', {'count': '${p['stock'] ?? 0}'}),
                        if ((asIntOrNull(p['price']) ?? 0) <= 0) s.t('fpr_review_noPrice'),
                      ].join(' · ')),
                      trailing: _review?['can_approve'] == true
                          ? PopupMenuButton<String>(
                              key: Key('pr-rev-menu-${p['id']}'),
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  final full = _items.where((x) => x['id'] == p['id']).firstOrNull;
                                  if (full != null) await _open(product: full);
                                  return;
                                }
                                if (await _write('productReviewApprove', {'id': p['id'], 'publish': v == 'publish'}, v == 'publish' ? 'fpr_review_published' : 'fpr_review_approved')) {
                                  await _load(reset: true);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'edit', child: Text(s.t('fpr_review_edit'))),
                                PopupMenuItem(value: 'approve', child: Text(s.t('fpr_review_approve'))),
                                if ((asIntOrNull(p['price']) ?? 0) > 0) PopupMenuItem(value: 'publish', child: Text(s.t('fpr_review_publish'))),
                              ],
                            )
                          : null,
                    ),
                ]),
              ),
            ),
          TextField(
            key: const Key('pr-search'),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: s.t('fp_searchLabel'), hintText: s.t('fp_searchPlaceholder')),
            onChanged: (v) {
              _search = v;
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), () => _load(reset: true));
            },
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final f in _filters)
              ChoiceChip(key: Key('pr-f-$f'), label: Text(s.t('fp_filter_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
          ]),
          if (_selected.isNotEmpty) _bulkBar(),
          const SizedBox(height: 6),
          if (_error != null) ErrorState(_error!, onRetry: () => _load(reset: true)),
          if (!_loading && _error == null && shown.isEmpty) EmptyState(s.t(_items.isEmpty ? 'fp_empty' : 'fp_noMatch')),
          for (final p in shown) _card(p),
          if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _next != null)
            Center(child: TextButton(key: const Key('pr-more'), onPressed: _load, child: Text(s.t('fp_more')))),
        ]),
      ),
    );
  }

  Widget _bulkBar() {
    final s = S.of(context);
    Future<void> apply(Map<String, dynamic> values, String done) async {
      var n = 0;
      for (final id in _selected.toList()) {
        try {
          await AppScope.of(context).api.fn('toggleCatalogue', {'entity': 'Product', 'id': id, 'values': values});
          n++;
        } catch (e) {
          if (mounted) _snack(context, errorText(context, e));
        }
      }
      if (!mounted) return;
      if (n > 0) _snack(context, s.t(done, {'count': '$n'}));
      await _load(reset: true);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(s.t('fp_bulk_selected', {'count': '${_selected.length}'})),
          OutlinedButton(key: const Key('pr-bulk-publish'), onPressed: () => apply({'is_published': true}, 'fp_bulk_published'), child: Text(s.t('fp_bulk_publish'))),
          OutlinedButton(key: const Key('pr-bulk-unpublish'), onPressed: () => apply({'is_published': false}, 'fp_bulk_unpublished'), child: Text(s.t('fp_bulk_unpublish'))),
          TextButton(onPressed: () => setState(_selected.clear), child: Text(s.t('fp_bulk_clear'))),
        ]),
      ),
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final s = S.of(context);
    final id = '${p['id']}';
    final vs = _variants[id] ?? const [];
    final images = (p['images'] as List?) ?? const [];
    final stock = vs.isNotEmpty ? vs.fold<int>(0, (a, v) => a + (asIntOrNull(v['stock']) ?? 0)) : (asIntOrNull(p['stock']) ?? 0);
    final minPrice = vs.isEmpty ? null : vs.map((v) => asIntOrNull(v['price']) ?? 0).reduce((a, b) => a < b ? a : b);
    return Card(
      key: Key('pr-$id'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(
            key: Key('pr-sel-$id'),
            value: _selected.contains(id),
            semanticLabel: s.t('fp_bulk_select', {'name': '${p['name']}'}),
            onChanged: (v) => setState(() => v == true ? _selected.add(id) : _selected.remove(id)),
          ),
          if (images.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: NetImage('${images.first}', width: 64, height: 64)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p['name']}', style: Theme.of(context).textTheme.titleMedium),
              Text([
                s.has('fp_categories_${p['category']}') ? s.t('fp_categories_${p['category']}') : '${p['category'] ?? ''}',
                if ('${p['sku'] ?? ''}'.isNotEmpty) '${p['sku']}',
                minPrice != null ? s.t('fp_variants_from', {'price': fcfa(context, minPrice)}) : fcfa(context, asIntOrNull(p['price'])),
              ].join(' · ')),
              Wrap(spacing: 4, runSpacing: 2, children: [
                if (p['is_published'] != true) Chip(label: Text(s.t('fp_draft'))),
                if (p['kind'] == 'service')
                  Chip(label: Text(s.t('fp_service')))
                else
                  Chip(label: Text('${s.t('fp_stock', {'count': '$stock'})}${p['track_units'] == true ? ' · ${s.t('fp_tracked')}' : ''}')),
                if (vs.isNotEmpty) Chip(label: Text(s.t('fp_variants_count', {'count': '${vs.length}'}))),
                if (_lowGroup(p)) Chip(backgroundColor: Theme.of(context).colorScheme.errorContainer, label: Text(s.t('fp_lowStock'))),
                if (missingWeight(p)) Tooltip(message: s.t('fp_noWeightHelp'), child: Chip(label: Text(s.t('fp_noWeight')))),
              ]),
              Wrap(spacing: 4, children: [
                TextButton.icon(key: Key('pr-edit-$id'), icon: const Icon(Icons.edit_outlined), onPressed: () => _open(product: p), label: Text(s.t('fw_edit'))),
                TextButton.icon(
                  key: Key('pr-dup-$id'),
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () {
                    _snack(context, s.t('fp_duplicated'));
                    _open(copy: p);
                  },
                  label: Text(s.t('fp_duplicateShort')),
                ),
                TextButton.icon(
                  key: Key('pr-del-$id'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: Text(s.t('fp_deleteTitle')),
                        content: Text(s.t('fp_confirmDelete', {'name': '${p['name']}'})),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('fw_back'))),
                          FilledButton(key: const Key('pr-del-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('fp_delete', {'name': '${p['name']}'}))),
                        ],
                      ),
                    );
                    if (ok == true && await _write('productCommand', {'action': 'delete', 'id': id}, 'fp_deleted')) await _load(reset: true);
                  },
                  label: Text(s.t('hs_ruleDelete')),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Fiche produit en quatre onglets (Général, Prix et taxes, Stock et livraison, Vitrine) et les
/// variantes. Création : nom, prix et (pour un article) stock et seuil bas à saisir ; brouillon.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product, this.copy, this.variants = const []});
  final Map<String, dynamic>? product;
  final Map<String, dynamic>? copy;
  final List<Map<String, dynamic>> variants;
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  static const _text = ['name', 'description', 'specifications', 'usage_tips', 'delivery_estimate', 'sku'];
  static const _nums = ['price', 'compare_price', 'stock', 'low_stock_threshold', 'weight_grams', 'non_refundable_fee_xof', 'tax_specific_xof', 'deposit_percent'];
  late final Map<String, dynamic> _src = widget.product ?? widget.copy ?? const {};
  late final _c = {
    for (final k in [..._text, ..._nums]) k: TextEditingController(text: _src[k] == null ? '' : '${_src[k]}'),
  };
  late final _checklist = TextEditingController(text: ((_src['service_checklist'] as List?) ?? const []).join('\n'));
  late String _kind = _src['kind'] == 'service' ? 'service' : 'physical';
  late String _category = kProductCategories.contains(_src['category']) ? '${_src['category']}' : 'hive_equipment';
  late String? _priceMode = _src['price_mode'] as String?;
  late String? _taxGroup = _src['tax_group'] as String?;
  late bool _delivery = _src['requires_delivery'] != false;
  late bool _completes = _src['completes_on_payment'] == true;
  late String _trace = _src['track_units'] == true ? 'unit' : ('${_src['trace_mode'] ?? ''}'.isEmpty ? 'none' : '${_src['trace_mode']}');
  late bool _published = widget.product?['is_published'] == true;
  late bool _featured = widget.product?['is_featured'] == true;
  late final List<String> _images = [for (final i in (_src['images'] as List?) ?? const []) '$i'];
  late final List<String> _alts = [
    for (var i = 0; i < _images.length; i++) i < ((_src['image_alts'] as List?) ?? const []).length ? '${(_src['image_alts'] as List)[i] ?? ''}' : '',
  ];
  bool _busy = false, _uploading = false;
  String _tab = 'general';

  @override
  void initState() {
    super.initState();
    // Copie : brouillon, sans référence ni stock (le stock passe par les lots).
    if (widget.copy != null) {
      _c['name']!.text = '${widget.copy!['name']} (copie)'.substring(0, ('${widget.copy!['name']} (copie)').length.clamp(0, 200));
      _c['sku']!.text = '';
      _c['stock']!.text = '';
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _checklist.dispose();
    super.dispose();
  }

  int? _int(String k) => _c[k]!.text.trim().isEmpty ? null : int.tryParse(_c[k]!.text.trim());
  bool _bad(String k) => _c[k]!.text.trim().isNotEmpty && int.tryParse(_c[k]!.text.trim()) == null;

  Map<String, dynamic> _full() {
    final service = _kind == 'service';
    return {
      for (final k in _text) k: k == 'sku' ? _c[k]!.text.trim().toUpperCase() : _c[k]!.text.trim(),
      'price': _int('price'),
      'compare_price': _int('compare_price'),
      'category': service ? 'services' : (_category == 'services' ? 'hive_equipment' : _category),
      'stock': service ? null : _int('stock'),
      'low_stock_threshold': service ? null : _int('low_stock_threshold'),
      'weight_grams': service ? null : _int('weight_grams'),
      'non_refundable_fee_xof': _int('non_refundable_fee_xof'),
      'kind': _kind,
      'track_units': !service && _trace == 'unit',
      'trace_mode': service || _trace == 'unit' || _trace == 'none' ? null : _trace,
      'price_mode': _priceMode,
      'tax_group': _taxGroup,
      'tax_specific_xof': _int('tax_specific_xof'),
      'deposit_percent': _int('deposit_percent'),
      'requires_delivery': _delivery,
      'completes_on_payment': (service || !_delivery) && _completes,
      'service_checklist': service ? [for (final l in _checklist.text.split('\n')) if (l.trim().isNotEmpty) l.trim().substring(0, l.trim().length.clamp(0, 200))].take(20).toList() : <String>[],
      'is_published': _published,
      'is_featured': _featured,
      'images': _images,
      'image_alts': [for (final a in _alts) a.trim()],
    };
  }

  /// Ce qui manque ou ne va pas ; vide si la fiche peut partir.
  String? _problem(S s) {
    final f = _full();
    if ('${f['name']}'.isEmpty) return s.t('fp_err_name');
    if (f['price'] == null || (f['price'] as int) < 0) return s.t('fp_err_price');
    for (final k in _nums) {
      if (_bad(k)) return s.t('hb_err_invalid_values');
    }
    if (_kind != 'service' && widget.product == null) {
      if (f['stock'] == null) return s.t('fp_err_stock');
      if (f['low_stock_threshold'] == null) return s.t('fp_err_low');
    }
    final sku = '${f['sku']}';
    if (sku.isNotEmpty && !RegExp(r'^[A-Z0-9]{2,12}$').hasMatch(sku)) return s.t('fp_err_sku');
    final dep = f['deposit_percent'] as int?;
    if (dep != null && (dep < 1 || dep > 99)) return s.t('hb_err_invalid_values');
    final w = f['weight_grams'] as int?;
    if (w != null && w < 1) return s.t('hb_err_invalid_values');
    return null;
  }

  Map<String, dynamic> _payload() {
    final next = _full();
    final o = widget.product;
    if (o == null) {
      next.removeWhere((k, v) => v == null);
      if (next['completes_on_payment'] != true) next.remove('completes_on_payment');
      if ((next['service_checklist'] as List).isEmpty) next.remove('service_checklist');
      if ('${next['sku']}'.isEmpty) next.remove('sku');
      return next;
    }
    final before = <String, dynamic>{
      for (final k in next.keys) k: o[k],
      'track_units': o['track_units'] == true,
      'requires_delivery': o['requires_delivery'] != false,
      'completes_on_payment': o['completes_on_payment'] == true,
      'is_published': o['is_published'] == true,
      'is_featured': o['is_featured'] == true,
      'images': (o['images'] as List?) ?? const [],
      'image_alts': (o['image_alts'] as List?) ?? const [],
      'service_checklist': (o['service_checklist'] as List?) ?? const [],
      for (final k in _text) k: '${o[k] ?? ''}',
    };
    return {
      for (final e in next.entries)
        if (jsonEncode(e.value) != jsonEncode(before[e.key])) e.key: e.value,
    };
  }

  Future<void> _save() async {
    final s = S.of(context);
    final problem = _problem(s);
    if (problem != null) return _snack(context, problem);
    final values = _payload();
    if (widget.product != null && values.isEmpty) return Navigator.pop(context, false);
    setState(() => _busy = true);
    try {
      final flags = values.keys.every((k) => k == 'is_published' || k == 'is_featured');
      final r = widget.product != null && flags
          ? await AppScope.of(context).api.fn('toggleCatalogue', {'entity': 'Product', 'id': widget.product!['id'], 'values': values})
          : await AppScope.of(context).api.fn('productCommand', {
              'action': widget.product == null ? 'create' : 'update',
              if (widget.product != null) 'id': widget.product!['id'],
              'values': values,
            });
      if (!mounted) return;
      final notice = r is Map ? r['notice'] : null;
      _snack(context, notice is String ? notice : s.t(widget.product == null ? 'fp_created' : 'fp_updated'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addImage() async {
    if (_images.length >= 20) return;
    setState(() => _uploading = true);
    try {
      final url = await uploadPublicMedia(context, AppScope.of(context).api, 'product');
      if (url != null && mounted) {
        setState(() {
          _images.add(url);
          _alts.add('');
        });
      }
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final service = _kind == 'service';
    final hasVariants = widget.variants.isNotEmpty;
    final missing = {
      'general': _c['name']!.text.trim().isEmpty,
      'prix': _int('price') == null,
      'stock': !service && _delivery && _int('weight_grams') == null,
    };
    Widget f(String k, String label, {TextInputType? type, int? max, int lines = 1, String? help, String? hint}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: Key('pr-f-$k'),
            controller: _c[k],
            keyboardType: type,
            maxLength: max,
            maxLines: lines,
            decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 3, hintText: hint),
            onChanged: (_) => setState(() {}),
          ),
        );
    const num = TextInputType.number;
    final tabs = <String, List<Widget>>{
      'general': [
        f('name', '${s.t('fp_fields_name')} *', max: 200),
        f('description', s.t('fp_fields_description'), max: 20000, lines: 4),
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const Key('pr-f-kind'),
          initialValue: _kind,
          decoration: InputDecoration(labelText: s.t('fp_fields_kind')),
          items: [
            DropdownMenuItem(value: 'physical', child: Text(s.t('fp_fields_physical'))),
            DropdownMenuItem(value: 'service', child: Text(s.t('fp_fields_serviceKind'))),
          ],
          onChanged: (v) => setState(() => _kind = v ?? _kind),
        ),
        const SizedBox(height: 8),
        if (service)
          Text(s.t('fp_serviceCategory'), style: Theme.of(context).textTheme.bodySmall)
        else
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('pr-f-category'),
            initialValue: _category == 'services' ? 'hive_equipment' : _category,
            decoration: InputDecoration(labelText: s.t('fp_fields_category')),
            items: [for (final c in kProductCategories.where((c) => c != 'services')) DropdownMenuItem(value: c, child: Text(s.t('fp_categories_$c')))],
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
        const SizedBox(height: 8),
        if (service)
          TextField(
            key: const Key('pr-f-checklist'),
            controller: _checklist,
            maxLines: 4,
            decoration: InputDecoration(labelText: s.t('fp_checklist_label'), helperText: s.t('fp_checklist_help'), helperMaxLines: 3),
          ),
        f('sku', s.t('fp_fields_sku'), max: 12, help: s.t('fp_fields_skuHelp')),
      ],
      'prix': [
        f('price', '${s.t('fp_fields_price')} *', type: num),
        f('compare_price', s.t('fp_fields_comparePrice'), type: num, help: s.t('fp_fields_comparePriceHelp')),
        f('non_refundable_fee_xof', s.t('fp_fields_nonRefundableFee'), type: num, help: s.t('fp_fields_nonRefundableFeeHelp')),
        Text('${s.t('fp_fiscal_title')} ${s.t('fp_fiscal_optional')}', style: Theme.of(context).textTheme.titleSmall),
        Text(s.t('fp_fiscal_help'), style: Theme.of(context).textTheme.bodySmall),
        DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: _priceMode,
          decoration: InputDecoration(labelText: s.t('fp_fiscal_priceMode')),
          items: [
            DropdownMenuItem(value: null, child: Text(s.t('fp_fiscal_general'))),
            const DropdownMenuItem(value: 'ttc', child: Text('TTC')),
            const DropdownMenuItem(value: 'ht', child: Text('HT')),
          ],
          onChanged: (v) => setState(() => _priceMode = v),
        ),
        DropdownButtonFormField<String?>(
          initialValue: _taxGroup,
          isExpanded: true,
          decoration: InputDecoration(labelText: s.t('fp_fiscal_taxGroup')),
          items: [
            DropdownMenuItem(value: null, child: Text(s.t('fp_fiscal_notSet'))),
            for (final g in ['A', 'B', 'C', 'D', 'E', 'F']) DropdownMenuItem(value: g, child: Text(s.t('fp_fiscal_groups_$g'))),
          ],
          onChanged: (v) => setState(() => _taxGroup = v),
        ),
        f('tax_specific_xof', s.t('fp_fiscal_taxSpecific'), type: num),
        f('deposit_percent', s.t('fp_fiscal_deposit'), type: num, hint: s.t('fp_fiscal_general')),
        SwitchListTile(
          key: const Key('pr-f-delivery'),
          contentPadding: EdgeInsets.zero,
          value: _delivery,
          title: Text(s.t('fp_fiscal_delivery')),
          subtitle: Text(s.t('fp_fiscal_deliveryHelp')),
          onChanged: (v) => setState(() => _delivery = v),
        ),
        if (service || !_delivery)
          SwitchListTile(
            key: const Key('pr-f-completes'),
            contentPadding: EdgeInsets.zero,
            value: _completes,
            title: Text(s.t('fp_fiscal_completes')),
            subtitle: Text(s.t('fp_fiscal_completesHelp')),
            onChanged: (v) => setState(() => _completes = v),
          ),
      ],
      'stock': [
        if (hasVariants) Text(s.t('fp_variants_parentStock')),
        if (!service) ...[
          f('stock', s.t('fp_fields_stock'), type: num, help: _trace == 'unit' ? s.t('fp_fields_stockTracked') : null),
          f('low_stock_threshold', s.t('fp_fields_lowThreshold'), type: num),
          f('weight_grams', s.t('fp_fields_weight'), type: num, help: s.t('fp_fields_weightHelp')),
          DropdownButtonFormField<String>(
            key: const Key('pr-f-trace'),
            initialValue: _trace,
            isExpanded: true,
            decoration: InputDecoration(labelText: s.t('fp_trace_label'), helperText: s.t('fp_trace_help_$_trace'), helperMaxLines: 4),
            items: [for (final k in ['none', 'unit', 'lot', 'reference']) DropdownMenuItem(value: k, child: Text(s.t('fp_trace_levels_$k')))],
            onChanged: (v) => setState(() => _trace = v ?? _trace),
          ),
          const SizedBox(height: 8),
        ],
        f('delivery_estimate', s.t('fp_fields_deliveryEstimate'), max: 200, hint: s.t('fp_fields_deliveryEstimatePlaceholder')),
        if (widget.product != null && !service) _StockHistory(productId: '${widget.product!['id']}'),
      ],
      'vitrine': [
        Text(s.t('fp_fields_images'), style: Theme.of(context).textTheme.titleSmall),
        Text(s.t(_uploading ? 'fp_fields_imageUploading' : 'fp_photos_help'), style: Theme.of(context).textTheme.bodySmall),
        for (var i = 0; i < _images.length; i++)
          Card(
            key: Key('pr-img-$i'),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                NetImage(_images[i], width: 72, height: 72),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (i == 0) Text(s.t('fp_photos_main'), style: Theme.of(context).textTheme.labelLarge),
                    TextFormField(
                      key: Key('pr-alt-$i-${_images[i]}'),
                      initialValue: _alts[i],
                      maxLength: 200,
                      decoration: InputDecoration(labelText: s.t('fp_photos_alt', {'n': '${i + 1}'}), hintText: s.t('fp_photos_altPlaceholder')),
                      onChanged: (v) => _alts[i] = v,
                    ),
                    Wrap(children: [
                      if (i > 0)
                        IconButton(
                          tooltip: s.t('fp_photos_makeMain', {'n': '${i + 1}'}),
                          icon: const Icon(Icons.star_outline),
                          onPressed: () => setState(() {
                            _images.insert(0, _images.removeAt(i));
                            _alts.insert(0, _alts.removeAt(i));
                          }),
                        ),
                      if (i > 0)
                        IconButton(
                          tooltip: s.t('fp_photos_left', {'n': '${i + 1}'}),
                          icon: const Icon(Icons.arrow_upward),
                          onPressed: () => setState(() {
                            _images.insert(i - 1, _images.removeAt(i));
                            _alts.insert(i - 1, _alts.removeAt(i));
                          }),
                        ),
                      if (i < _images.length - 1)
                        IconButton(
                          tooltip: s.t('fp_photos_right', {'n': '${i + 1}'}),
                          icon: const Icon(Icons.arrow_downward),
                          onPressed: () => setState(() {
                            _images.insert(i + 1, _images.removeAt(i));
                            _alts.insert(i + 1, _alts.removeAt(i));
                          }),
                        ),
                      IconButton(
                        key: Key('pr-img-del-$i'),
                        tooltip: s.t('fp_fields_removeImage', {'n': '${i + 1}'}),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => setState(() {
                          _images.removeAt(i);
                          _alts.removeAt(i);
                        }),
                      ),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        if (_images.length < 20)
          OutlinedButton.icon(key: const Key('pr-img-add'), icon: const Icon(Icons.add_a_photo_outlined), onPressed: _uploading ? null : _addImage, label: Text(s.t('fp_fields_addImage'))),
        f('specifications', s.t('fp_fields_specifications'), max: 20000, lines: 3),
        f('usage_tips', s.t('fp_fields_usageTips'), max: 20000, lines: 3),
        SwitchListTile(
          key: const Key('pr-f-published'),
          contentPadding: EdgeInsets.zero,
          value: _published,
          title: Text(s.t('fp_fields_published')),
          subtitle: Text(s.t('fp_fields_publishedHelp')),
          onChanged: (v) => setState(() => _published = v),
        ),
        SwitchListTile(
          key: const Key('pr-f-featured'),
          contentPadding: EdgeInsets.zero,
          value: _featured,
          title: Text(s.t('fp_fields_featured')),
          onChanged: (v) => setState(() => _featured = v),
        ),
      ],
      'variantes': [
        if (widget.product == null)
          Text(s.t('fp_variants_saveFirst'))
        else if (widget.product!['parent_id'] != null)
          Text(s.t('fp_variants_isVariant'))
        else
          ProductVariantsPanel(product: widget.product!),
      ],
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.product == null ? 'fp_newTitle' : 'fp_editTitle'))),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            for (final t in tabs.keys)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: Key('pr-tab-$t'),
                  label: Text('${s.t('fp_tabs_$t')}${missing[t] == true ? ' •' : ''}', semanticsLabel: missing[t] == true ? '${s.t('fp_tabs_$t')}, ${s.t('fp_tabs_missing')}' : null),
                  selected: _tab == t,
                  onSelected: (_) => setState(() => _tab = t),
                ),
              ),
          ]),
        ),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: tabs[_tab]!)),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('pr-save'),
                onPressed: _busy || _uploading ? null : _save,
                child: Text(s.t(_busy ? 'fp_saving' : widget.product == null ? 'fp_save' : 'fp_update')),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _StockHistory extends StatefulWidget {
  const _StockHistory({required this.productId});
  final String productId;
  @override
  State<_StockHistory> createState() => _StockHistoryState();
}

class _StockHistoryState extends State<_StockHistory> {
  Map<String, dynamic>? _d;
  bool _error = false, _open = false;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = <(String, String, int, int?)>[
      for (final m in jsonList(_d?['movements']))
        (
          '${m['created_at']}',
          '${s.has('fp_history_reason_${m['reason']}') ? s.t('fp_history_reason_${m['reason']}') : m['reason']}${m['note'] != null ? ' · ${m['note']}' : ''}',
          asIntOrNull(m['delta']) ?? 0,
          asIntOrNull(m['stock_after']),
        ),
      for (final x in jsonList(_d?['sales']))
        (
          '${x['created_at']}',
          '${s.t('fp_history_sale', {'number': '${x['order_number'] ?? '—'}'})}${x['cancelled'] == true ? ' (${s.t('fp_history_cancelled')})' : ''}',
          -(asIntOrNull(x['quantity']) ?? 0),
          null,
        ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return ExpansionTile(
      key: const Key('pr-history'),
      tilePadding: EdgeInsets.zero,
      title: Text(s.t('fp_history_title')),
      onExpansionChanged: (v) async {
        _open = v;
        if (v && _d == null) {
          try {
            final r = jsonMap(await AppScope.of(context).api.fn('productStockHistory', {'product_id': widget.productId}));
            if (mounted) setState(() => _d = r);
          } catch (_) {
            if (mounted) setState(() => _error = true);
          }
        }
      },
      children: [
        if (_error) Text(s.t('fp_history_error')),
        if (!_error && _open && _d == null) const CircularProgressIndicator(),
        if (_d != null && rows.isEmpty) Text(s.t('fp_history_empty')),
        for (final r in rows)
          ListTile(
            dense: true,
            title: Text(r.$2),
            subtitle: Text('${dateTime(context, DateTime.tryParse(r.$1)?.toLocal())}${r.$4 != null ? ' · ${s.t('fp_history_after', {'count': '${r.$4}'})}' : ''}'),
            trailing: Text(r.$3 > 0 ? '+${r.$3}' : '${r.$3}', style: TextStyle(color: r.$3 < 0 ? Theme.of(context).colorScheme.error : Status.success(context))),
          ),
      ],
    );
  }
}

/// Variantes : options (jusqu'à 3), puis chaque variante avec son prix, son stock et ses lots.
class ProductVariantsPanel extends StatefulWidget {
  const ProductVariantsPanel({super.key, required this.product});
  final Map<String, dynamic> product;
  @override
  State<ProductVariantsPanel> createState() => _ProductVariantsPanelState();
}

class _ProductVariantsPanelState extends State<ProductVariantsPanel> {
  Map<String, dynamic>? _d;
  List<String>? _axes;
  final _axis = TextEditingController();
  bool _busy = false;

  String get _id => '${widget.product['id']}';

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _axis.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('productVariants', {'parent_id': _id}));
      if (mounted) setState(() => (_d = r, _axes = null));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<bool> _run(Map<String, dynamic> body, [String? done]) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('variantCommand', body);
      if (!mounted) return true;
      if (done != null) _snack(context, s.t(done));
      await _load();
      return true;
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
    if (d['ready'] != true) return Text(s.t('fp_variants_notReady'));
    final saved = [for (final a in (d['axes'] as List? ?? const [])) '$a'];
    final axes = _axes ?? saved;
    final changed = jsonEncode(axes) != jsonEncode(saved);
    final variants = jsonList(d['variants']);
    String label(String a) => s.has('fp_variants_presets_$a') ? s.t('fp_variants_presets_$a') : a;
    String vname(Map<String, dynamic> v) {
      final vals = v['variant_values'] is Map ? jsonMap(v['variant_values']) : const <String, dynamic>{};
      final t = saved.map((a) => vals[a]).where((x) => x != null && '$x'.isNotEmpty).join(' / ');
      return t.isEmpty ? '${v['name']}' : t;
    }

    Future<void> edit([Map<String, dynamic>? v]) async {
      final body = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
        builder: (_) => VariantFormScreen(axes: saved, variant: v, trackUnits: widget.product['track_units'] == true),
      ));
      if (body != null) await _run({'action': 'save', 'parent_id': _id, if (v != null) 'id': v['id'], 'variant': body}, 'fp_variants_saved');
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.t('fp_variants_intro'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      Text(s.t('fp_variants_axesTitle'), style: Theme.of(context).textTheme.titleSmall),
      Text(s.t('fp_variants_axesHelp'), style: Theme.of(context).textTheme.bodySmall),
      Wrap(spacing: 6, children: [
        for (final a in axes)
          InputChip(
            key: Key('pr-axis-$a'),
            label: Text(label(a)),
            onDeleted: () => setState(() => _axes = [...axes]..remove(a)),
            deleteButtonTooltipMessage: s.t('fp_variants_removeAxis', {'name': label(a)}),
          ),
      ]),
      if (axes.length < 3) ...[
        Wrap(spacing: 6, children: [
          for (final p in _axisPresets.where((p) => !axes.contains(p)))
            ActionChip(label: Text('+ ${label(p)}'), onPressed: () => setState(() => _axes = [...axes, p])),
        ]),
        Row(children: [
          Expanded(child: TextField(key: const Key('pr-axis-new'), controller: _axis, maxLength: 40, decoration: InputDecoration(labelText: s.t('fp_variants_axisLabel')))),
          TextButton(
            onPressed: () {
              final t = _axis.text.trim();
              if (t.isEmpty || axes.contains(t)) return;
              _axis.clear();
              setState(() => _axes = [...axes, t]);
            },
            child: Text(s.t('fp_variants_addAxis')),
          ),
        ]),
      ],
      if (changed)
        FilledButton(
          key: const Key('pr-axes-save'),
          onPressed: _busy ? null : () => _run({'action': 'axes', 'parent_id': _id, 'axes': axes}, 'fp_variants_axesSaved'),
          child: Text(s.t('fp_variants_saveAxes')),
        ),
      const SizedBox(height: 12),
      Text(s.t('fp_variants_listTitle', {'count': '${variants.length}'}), style: Theme.of(context).textTheme.titleSmall),
      if (variants.isEmpty) Text(s.t('fp_variants_none')),
      for (final (i, v) in variants.indexed)
        ListTile(
          key: Key('pr-var-${v['id']}'),
          contentPadding: EdgeInsets.zero,
          title: Text(vname(v)),
          subtitle: Text('${fcfa(context, asIntOrNull(v['price']))} · ${s.t('fp_variants_stock')} ${v['stock'] ?? 0}${v['is_published'] == false ? ' · ${s.t('fp_variants_hidden')}' : ''}'),
          onTap: () => edit(v),
          trailing: Wrap(children: [
            if (i > 0)
              IconButton(
                tooltip: s.t('fp_variants_up', {'name': vname(v)}),
                icon: const Icon(Icons.arrow_upward),
                onPressed: _busy ? null : () => _run({'action': 'move', 'parent_id': _id, 'ids': [for (final x in [...variants]..insert(i - 1, variants[i])..removeAt(i + 1)) x['id']]}),
              ),
            if (i < variants.length - 1)
              IconButton(
                tooltip: s.t('fp_variants_down', {'name': vname(v)}),
                icon: const Icon(Icons.arrow_downward),
                onPressed: _busy ? null : () => _run({'action': 'move', 'parent_id': _id, 'ids': [for (final x in [...variants]..insert(i + 2, variants[i])..removeAt(i)) x['id']]}),
              ),
          ]),
        ),
      if (saved.isNotEmpty && !changed)
        OutlinedButton.icon(key: const Key('pr-var-add'), icon: const Icon(Icons.add), onPressed: _busy ? null : edit, label: Text(s.t('fp_variants_add'))),
    ]);
  }
}

/// Une variante. Nouvelle variante : valeurs d'options, prix et stock à saisir ; rien d'inventé.
class VariantFormScreen extends StatefulWidget {
  const VariantFormScreen({super.key, required this.axes, this.variant, this.trackUnits = false});
  final List<String> axes;
  final Map<String, dynamic>? variant;
  final bool trackUnits;
  @override
  State<VariantFormScreen> createState() => _VariantFormScreenState();
}

class _VariantFormScreenState extends State<VariantFormScreen> {
  late final Map<String, dynamic> _vals = widget.variant?['variant_values'] is Map ? jsonMap(widget.variant!['variant_values']) : <String, dynamic>{};
  late final _axisC = {for (final a in widget.axes) a: TextEditingController(text: '${_vals[a] ?? ''}')};
  late final _c = {
    for (final k in ['price', 'compare_price', 'stock', 'low_stock_threshold', 'weight_grams', 'sku'])
      k: TextEditingController(text: widget.variant?[k] == null ? '' : '${widget.variant![k]}'),
  };
  late bool _published = widget.variant == null || widget.variant!['is_published'] != false;

  @override
  void dispose() {
    for (final c in [..._axisC.values, ..._c.values]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _n(String k) => _c[k]!.text.trim().isEmpty ? null : int.tryParse(_c[k]!.text.trim());

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    String label(String a) => s.has('fp_variants_presets_$a') ? s.t('fp_variants_presets_$a') : a;
    final sku = _c['sku']!.text.trim().toUpperCase();
    final ok = widget.axes.every((a) => _axisC[a]!.text.trim().isNotEmpty) &&
        _n('price') != null &&
        (widget.trackUnits || _n('stock') != null) &&
        _n('low_stock_threshold') != null &&
        (sku.isEmpty || RegExp(r'^[A-Z0-9]{2,12}$').hasMatch(sku)) &&
        !['compare_price', 'weight_grams'].any((k) => _c[k]!.text.trim().isNotEmpty && _n(k) == null);
    Widget f(String k, String l, {TextInputType type = TextInputType.number, String? help}) => TextField(
          key: Key('pr-v-$k'),
          controller: _c[k],
          keyboardType: type,
          decoration: InputDecoration(labelText: l, helperText: help, helperMaxLines: 3),
          onChanged: (_) => setState(() {}),
        );
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.variant == null ? 'fp_variants_newTitle' : 'fp_variants_editTitle'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        for (final a in widget.axes)
          TextField(key: Key('pr-v-axis-$a'), controller: _axisC[a], maxLength: 60, decoration: InputDecoration(labelText: label(a)), onChanged: (_) => setState(() {})),
        f('price', s.t('fp_variants_price')),
        f('compare_price', s.t('fp_variants_comparePrice')),
        if (!widget.trackUnits) f('stock', s.t('fp_variants_stock')) else Text(s.t('fp_variants_stockTracked'), style: Theme.of(context).textTheme.bodySmall),
        f('low_stock_threshold', s.t('fp_variants_lowThreshold')),
        f('weight_grams', s.t('fp_variants_weight')),
        f('sku', s.t('fp_variants_sku'), type: TextInputType.text),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _published, onChanged: (v) => setState(() => _published = v), title: Text(s.t('fp_variants_published'))),
        FilledButton(
          key: const Key('pr-v-save'),
          onPressed: !ok
              ? null
              : () => Navigator.pop(context, {
                    'values': {for (final a in widget.axes) a: _axisC[a]!.text.trim()},
                    'price': _n('price'),
                    'compare_price': _n('compare_price'),
                    if (!widget.trackUnits) 'stock': _n('stock'),
                    'low_stock_threshold': _n('low_stock_threshold'),
                    'weight_grams': _n('weight_grams'),
                    'sku': sku,
                    'is_published': _published,
                  }),
          child: Text(s.t('fp_variants_save')),
        ),
      ]),
    );
  }
}
