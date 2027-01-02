// Proposer ou corriger un produit (producteur vérifié, 14/12/2026, plan unifié lot 3) : même
// formulaire que le site (producerProposeProduct) — nom, description, catégorie parmi les siennes,
// poids, stockage au dépôt CORABEILLE ou chez soi (quantité disponible), prix client proposé avec
// la part qui lui revient après la commission de sa catégorie, photos (mediaUploadSlot
// « product », 8 au plus). La boutique valide ensuite le produit et son prix de vente.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/media_field.dart';
import '../theme.dart';

/// Part du producteur : prix moins la commission de la catégorie (même calcul que le site).
({num pct, int fee, int net}) producerShare(num price, String category, Map<String, dynamic> commission) {
  final pct = (commission[category] as num?) ?? 0;
  final fee = (price * pct / 100).round();
  return (pct: pct, fee: fee, net: price.round() - fee);
}

class ProducerProductForm extends StatefulWidget {
  const ProducerProductForm({super.key, required this.data, this.item});
  final Map<String, dynamic> data;
  final Map<String, dynamic>? item;
  @override
  State<ProducerProductForm> createState() => _ProducerProductFormState();
}

class _ProducerProductFormState extends State<ProducerProductForm> {
  Map<String, dynamic> get _it => widget.item ?? const {};
  Map<String, dynamic> get _prod => jsonMap(_it['product']);
  late final List<String> _cats = [for (final c in (jsonMap(widget.data['profile'])['categories'] as List? ?? const [])) '$c'];
  late final _name = TextEditingController(text: '${_prod['name'] ?? ''}');
  late final _desc = TextEditingController(text: '${_prod['description'] ?? ''}');
  late final _price = TextEditingController(text: _it['proposed_price_xof'] == null ? '' : '${_it['proposed_price_xof']}');
  late final _weight = TextEditingController(text: _prod['weight_grams'] == null ? '' : '${_prod['weight_grams']}');
  late final _qty = TextEditingController(text: _it['declared_qty'] == null ? '' : '${_it['declared_qty']}');
  late String _cat = _cats.contains(_it['category']) ? '${_it['category']}' : (_cats.isEmpty ? 'ruche' : _cats.first);
  late String _loc = _it['stock_location'] == 'producteur' ? 'producteur' : 'depot';
  late final List<String> _images = [for (final u in (_prod['images'] as List? ?? const [])) '$u'];
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _desc, _price, _weight, _qty]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final api = AppScope.of(context).api;
    try {
      final u = await uploadPublicMedia(context, api, 'product');
      if (u != null && u.startsWith('https://') && mounted) setState(() => _images.add(u));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  Future<void> _send() async {
    final s = S.of(context);
    final price = int.tryParse(_price.text.trim());
    if (_name.text.trim().length < 2 || price == null || price < 1) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('ppf_required'))));
      return;
    }
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('producerProposeProduct', {
        if (widget.item != null) 'product_id': _it['product_id'],
        'name': _name.text.trim(),
        if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
        'category': _cat,
        'stock_location': _loc,
        'proposed_price_xof': price,
        if (int.tryParse(_weight.text.trim()) != null) 'weight_grams': int.parse(_weight.text.trim()),
        if (_loc == 'producteur') 'declared_qty': int.tryParse(_qty.text.trim()) ?? 0,
        'images': _images,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('ppf_sent'))));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final commission = jsonMap(jsonMap(widget.data['settings'])['commission']);
    final price = int.tryParse(_price.text.trim()) ?? 0;
    final share = producerShare(price, _cat, commission);
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.item == null ? 'ppf_new' : 'ppf_edit'))),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            children: [
              TextField(key: const Key('ppf-name'), controller: _name, maxLength: 120, decoration: InputDecoration(labelText: s.t('ppf_name'), hintText: s.t('ppf_nameHint'))),
              TextField(controller: _desc, minLines: 3, maxLines: 8, maxLength: 4000, decoration: InputDecoration(labelText: s.t('ppf_description'), hintText: s.t('ppf_descriptionHint'))),
              DropdownButtonFormField<String>(
                key: const Key('ppf-cat'),
                isExpanded: true,
                initialValue: _cat,
                decoration: InputDecoration(labelText: s.t('ppf_category')),
                items: [for (final c in (_cats.isEmpty ? [_cat] : _cats)) DropdownMenuItem(value: c, child: Text(s.t('sp_cat_$c')))],
                onChanged: (v) => setState(() => _cat = v ?? _cat),
              ),
              TextField(controller: _weight, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ppf_weight'), suffixText: 'g')),
              const SizedBox(height: 12),
              Text(s.t('ppf_where'), style: Theme.of(context).textTheme.labelLarge),
              RadioGroup<String>(
                groupValue: _loc,
                onChanged: (v) => setState(() => _loc = v ?? _loc),
                child: Column(children: [
                  RadioListTile<String>(key: const Key('ppf-depot'), value: 'depot', contentPadding: EdgeInsets.zero, title: Text(s.t('ppf_depot')), subtitle: Text(s.t('ppf_depotHint'))),
                  RadioListTile<String>(key: const Key('ppf-home'), value: 'producteur', contentPadding: EdgeInsets.zero, title: Text(s.t('ppf_home')), subtitle: Text(s.t('ppf_homeHint'))),
                ]),
              ),
              if (_loc == 'producteur')
                TextField(key: const Key('ppf-qty'), controller: _qty, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('ppf_qtyToday'))),
              TextField(
                key: const Key('ppf-price'),
                controller: _price,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: s.t('ppf_price'), suffixText: 'F CFA'),
              ),
              if (price > 0)
                Text(
                  s.t('ppf_share', {'net': fcfa(context, share.net), 'pct': '${share.pct}', 'fee': fcfa(context, share.fee)}),
                  key: const Key('ppf-share'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              Text(s.t('ppf_priceNote'), style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              Text(s.t('ppf_photos'), style: Theme.of(context).textTheme.labelLarge),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _images.length; i++)
                  Stack(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.m),
                      child: Image.network(_images[i], width: 80, height: 80, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 80, height: 80, child: Icon(Icons.broken_image_outlined))),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        tooltip: s.t('pon_remove'),
                        onPressed: () => setState(() => _images.removeAt(i)),
                        icon: const Icon(Icons.close, size: 16),
                      ),
                    ),
                  ]),
                if (_images.length < 8)
                  OutlinedButton.icon(key: const Key('ppf-photo'), onPressed: _busy ? null : _addPhoto, icon: const Icon(Icons.add_a_photo_outlined), label: Text(s.t('pon_addPhoto'))),
              ]),
              const SizedBox(height: 16),
              FilledButton(key: const Key('ppf-send'), onPressed: _busy ? null : _send, child: Text(s.t('ppf_submit'))),
            ],
          ),
        ),
      ),
    );
  }
}
