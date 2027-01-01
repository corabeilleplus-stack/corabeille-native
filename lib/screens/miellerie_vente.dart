// Miellerie : étiquettes de vente des pots. Le poste demande un numéro unique par pot à la
// plateforme ; l'appareil imprime la même planche que « Étiquettes du lot » (core/label_sheet_pdf.dart).
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../core/haptics.dart';
import '../core/json.dart';
import '../core/label_sheet_pdf.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/reason_dialog.dart';
import 'miellerie_forms.dart';
import 'miellerie_scan.dart';

/// Partie « Étiquettes de vente » de la fiche d'un lot de pots.
class SaleLabels extends StatefulWidget {
  const SaleLabels({super.key, required this.lot, required this.unitLabel, required this.canAct});
  final String lot;
  final String unitLabel;
  final bool canAct;

  @visibleForTesting
  static Future<void> Function(Uint8List pdf)? debugPrint;

  @override
  State<SaleLabels> createState() => _SaleLabelsState();
}

class _SaleLabelsState extends State<SaleLabels> {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _busy = false;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _again?.cancel();
    try {
      final d = await poste.get('/v1/etiquettes/${widget.lot}');
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
      // La réponse de la plateforme arrive au poste en quelques secondes.
      if (d['etat'] == 'en_attente') _again = Timer(const Duration(seconds: 5), _load);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<bool> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!await work() || !mounted) return;
      Haptics.success(context);
      await _load();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
      // Réponse perdue : l'accueil propose le renvoi.
      if (poste.pending != null) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _good() => [
        for (final n in jsonList(_data!['numeros']))
          if (n['ratee'] != true) '${n['serie']}',
      ];

  /// Où en sont les pots de ce lot ; vide avec un poste d'avant la version 0.7.0.
  List<Widget> _stock(BuildContext context, bool blocked) {
    final s = S.of(context);
    final good = [for (final n in jsonList(_data!['numeros'])) if (n['ratee'] != true) n];
    if (good.isEmpty || good.first['scanne'] == null) return const [];
    int count(String k) => good.where((n) => n[k] == true).length;
    final scanned = count('scanne'), refused = [for (final n in good) if (n['refus'] != null) n];
    return [
      const SizedBox(height: 8),
      Text(s.t('mi_saleStock', {'scanned': '$scanned', 'total': '${good.length}', 'stock': '${count('en_stock')}'})),
      for (final n in refused.take(5))
        Text(
          s.t('mi_scanRefused', {'n': formatSerial('${n['serie']}'), 'why': '${n['refus']}'}),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (refused.length > 5) Text(s.t('mi_scanRefusedMore', {'n': '${refused.length - 5}'})),
      if (widget.canAct) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('mi-sale-scan'),
          onPressed: blocked
              ? null
              : () async {
                  await openPostePage<void>(context, const JarScanPage());
                  if (mounted && poste.me != null) await _load();
                },
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(s.t('mi_a_scan')),
        ),
      ],
    ];
  }

  Future<void> _print() async {
    final s = S.of(context);
    final d = _data!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final pdf = await buildLabelSheetPdf(
        lot: {
          'code': d['code'],
          'best_before': d['dluo'],
          'unit_label': widget.unitLabel,
          'products': {'name': d['produit']},
        },
        units: [for (final n in _good()) {'serial': n}],
        lotLabel: (c) => s.t('lbs_lot', {'code': c}),
        bestBeforeLabel: (date) => s.t('lbs_bestBefore', {'date': date}),
      );
      if (SaleLabels.debugPrint case final print?) {
        await print(pdf);
      } else {
        await Printing.layoutPdf(name: '${d['code']}', onLayout: (_) async => pdf);
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('mi_printFailed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() => _run(() async {
        await poste.act('/v1/etiquettes', {'lot': widget.lot});
        return true;
      });

  Future<void> _spoiled() => _run(() async {
        final picked = await openPostePage<List<String>>(context, _SpoiledPage(serials: _good()));
        if (picked == null || picked.isEmpty || !mounted) return false;
        final why = await showDialog<String>(
          context: context,
          builder: (_) => ReasonDialog(title: S.of(context).t('mi_saleSpoiledN', {'n': '${picked.length}'}), keyPrefix: 'mi'),
        );
        if (why == null || !mounted) return false;
        await poste.act('/v1/etiquettes/ratees', {'lot': widget.lot, 'numeros': picked, 'motif': why});
        return true;
      });

  @override
  Widget build(BuildContext context) {
    final e = _error;
    // Un poste d'avant la version 0.6.0 ne connaît pas ces étiquettes.
    if (e is PosteRefused && e.status == 404) return const SizedBox.shrink();
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _data;
    final state = '${d?['etat']}';
    final free = d?['imprimable'] == true;
    final blocked = _busy || poste.pending != null;
    final count = d == null ? 0 : _good().length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(s.t('mi_sale'), style: t.titleMedium),
        const SizedBox(height: 4),
        if (d == null)
          Text(e == null ? '…' : posteError(context, e))
        else if (d['essai'] == true)
          Text(s.t('mi_saleTrial'))
        else if (!free)
          Text(s.t('mi_saleNotFree'))
        else if (state == 'faite') ...[
          Text(s.t('mi_saleReady', {'code': '${d['code']}', 'product': '${d['produit']}'})),
          Text(s.t('lbs_format'), style: t.bodySmall),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('mi-sale-print'),
            onPressed: _busy || count == 0 ? null : _print,
            icon: const Icon(Icons.print_outlined),
            label: Text(s.t('mi_salePrint', {'n': '$count'})),
          ),
          ..._stock(context, blocked),
          if (widget.canAct)
            TextButton(
              key: const Key('mi-sale-spoiled'),
              onPressed: blocked || count == 0 ? null : _spoiled,
              child: Text(s.t('mi_saleSpoiled')),
            ),
        ] else if (state == 'en_attente') ...[
          Text(s.t('mi_saleWaiting')),
          if (d['message'] != null) Text('${d['message']}', style: t.bodySmall),
        ] else ...[
          if (d['relie'] != true)
            Text(s.t('mi_saleNoProduct'))
          else if (state == 'refusee')
            Text(s.t('mi_saleRefused', {'why': '${d['message'] ?? ''}'}))
          else
            Text(s.t('mi_saleNotAsked')),
          if (widget.canAct && d['relie'] == true) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('mi-sale-ask'),
              onPressed: blocked ? null : _ask,
              icon: const Icon(Icons.qr_code_2),
              label: Text(s.t('mi_saleAsk')),
            ),
          ],
        ],
      ],
    );
  }
}

/// Choix des étiquettes ratées, par leur numéro imprimé.
class _SpoiledPage extends StatefulWidget {
  const _SpoiledPage({required this.serials});
  final List<String> serials;
  @override
  State<_SpoiledPage> createState() => _SpoiledPageState();
}

class _SpoiledPageState extends State<_SpoiledPage> {
  final _picked = <String>{};
  String _find = '';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final shown = [for (final n in widget.serials) if (n.contains(_find)) n];
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_saleSpoiled'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const Key('mi-spoiled-find'),
            autocorrect: false,
            decoration: InputDecoration(labelText: s.t('mi_saleFind'), prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => _find = normalizeSerial(v)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: shown.length,
            itemBuilder: (context, i) => CheckboxListTile(
              key: Key('mi-spoiled-${shown[i]}'),
              value: _picked.contains(shown[i]),
              title: Text(formatSerial(shown[i])),
              // Le poste accepte 500 numéros par envoi.
              onChanged: (v) => setState(() => v! && _picked.length < 500 ? _picked.add(shown[i]) : _picked.remove(shown[i])),
            ),
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('mi-spoiled-ok'),
              onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked.toList()),
              child: Text(s.t('mi_saleSpoiledN', {'n': '${_picked.length}'})),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Administrateur : produit de la boutique vendu dans chaque format de pot.
class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  List<Map<String, dynamic>>? _formats;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final f = jsonList((await poste.get('/v1/formats'))['formats']);
      if (mounted) {
        setState(() {
          _formats = f;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _link(Map<String, dynamic> format) async {
    final v = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _ProductDialog(format: format));
    if (v == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await poste.act('/v1/formats/produit', {'format': format['id'], ...v});
      if (mounted) Haptics.success(context);
      await _load();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
      if (poste.pending != null) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final formats = _formats;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_a_products'))),
      body: formats == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : EmptyState(posteError(context, _error!)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.t('mi_productsHelp')),
                const SizedBox(height: 12),
                if (formats.isEmpty) EmptyState(s.t('mi_noFormats')),
                for (final f in formats)
                  Card(
                    child: ListTile(
                      key: Key('mi-format-${f['id']}'),
                      minTileHeight: 72,
                      enabled: !_busy,
                      title: Text('${f['nom']}'),
                      subtitle: Text(switch (f['produit']) {
                        final Map p => '${p['nom']} · ${p['sku']} · ${s.t('mi_months', {'n': '${p['dluo_mois']}'})}',
                        _ => s.t('mi_notLinked'),
                      }),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _link(f),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({required this.format});
  final Map<String, dynamic> format;
  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late final Map<String, dynamic> _was = jsonMap(widget.format['produit']);
  late final _sku = TextEditingController(text: '${_was['sku'] ?? ''}');
  late final _name = TextEditingController(text: '${_was['nom'] ?? ''}');
  late final _months = TextEditingController(text: '${_was['dluo_mois'] ?? ''}');

  @override
  void dispose() {
    _sku.dispose();
    _name.dispose();
    _months.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final sku = _sku.text.trim().toUpperCase();
    final months = int.tryParse(_months.text) ?? 0;
    final ok = RegExp(r'^[A-Z0-9]{2,12}$').hasMatch(sku) && _name.text.trim().length >= 2 && months >= 1 && months <= 120;
    return AlertDialog(
      scrollable: true,
      title: Text('${widget.format['nom']}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('mi-product-sku'),
            controller: _sku,
            maxLength: 12,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: s.t('mi_productSku'), helperText: s.t('mi_productSkuHelp'), helperMaxLines: 3),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            key: const Key('mi-product-name'),
            controller: _name,
            maxLength: 200,
            decoration: InputDecoration(labelText: s.t('mi_productName')),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            key: const Key('mi-product-months'),
            controller: _months,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 3,
            decoration: InputDecoration(labelText: s.t('mi_productMonths')),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('mi-product-save'),
          onPressed: ok ? () => Navigator.pop(context, {'sku': sku, 'nom': _name.text.trim(), 'dluo_mois': months}) : null,
          child: Text(s.t('mi_save')),
        ),
      ],
    );
  }
}
