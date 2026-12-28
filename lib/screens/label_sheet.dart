// Étiquettes d'un lot (parité du 28/12/2026) : planche A4 de 24 étiquettes 70 × 37 mm en PDF, à
// imprimer à 100 % ou à envoyer ; rien ne s'imprime pour un lot rappelé.

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/label_sheet_pdf.dart';
import '../strings.dart';
import '../ui/common.dart';

class LabelSheetScreen extends StatefulWidget {
  const LabelSheetScreen({super.key, required this.lot, required this.units});
  final Map<String, dynamic> lot;
  final List<Map<String, dynamic>> units;
  @override
  State<LabelSheetScreen> createState() => _LabelSheetScreenState();
}

class _LabelSheetScreenState extends State<LabelSheetScreen> {
  bool _onlyInStock = true, _guides = false, _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final recalled = widget.lot['status'] == 'recalled';
    final printable = printableUnits(widget.lot, widget.units, onlyInStock: _onlyInStock);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('lbs_title', {'code': '${widget.lot['code'] ?? ''}'}))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        if (recalled)
          Card(child: ListTile(leading: const Icon(Icons.report_outlined), title: Text(s.t('lbs_recalled', {'reason': '${widget.lot['recall_reason'] ?? '—'}'})))),
        SwitchListTile(key: const Key('lbs-stock'), contentPadding: EdgeInsets.zero, value: _onlyInStock, onChanged: (v) => setState(() => _onlyInStock = v), title: Text(s.t('lbs_onlyInStock'))),
        SwitchListTile(key: const Key('lbs-guides'), contentPadding: EdgeInsets.zero, value: _guides, onChanged: (v) => setState(() => _guides = v), title: Text(s.t('lbs_guides'))),
        Text(s.t('lbs_format'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        if (printable.isEmpty && !recalled) EmptyState(s.t('lbs_empty')),
        FilledButton.icon(
          key: const Key('lbs-print'),
          icon: const Icon(Icons.print_outlined),
          onPressed: printable.isEmpty || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final pdf = await buildLabelSheetPdf(
                      lot: widget.lot,
                      units: printable,
                      guides: _guides,
                      lotLabel: (c) => s.t('lbs_lot', {'code': c}),
                      bestBeforeLabel: (d) => s.t('lbs_bestBefore', {'date': d}),
                    );
                    final name = 'etiquettes-${widget.lot['code'] ?? 'lot'}.pdf';
                    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(pdf, mimeType: 'application/pdf', name: name)], fileNameOverrides: [name]));
                  } catch (e) {
                    if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(this.context, e))));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          label: Text(s.t('lbs_print', {'count': '${printable.length}'})),
        ),
      ]),
    );
  }
}
