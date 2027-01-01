// Miellerie : imprimer l'étiquette interne d'un lot.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../core/json.dart';
import '../core/lot_label_pdf.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'miellerie_forms.dart';

/// Ce qui s'écrit sous le code du lot.
List<String> lotLabelLines(BuildContext context, Map<String, dynamic> lot) {
  final s = S.of(context);
  final from = {for (final r in jsonList(lot['recoltes'])) '${r['origine']}'}.toList();
  return [
    s.t('mi_stage_${lot['stade']}'),
    '${kilos(context, lot['poids_g'])} kg',
    dateTime(context, DateTime.fromMillisecondsSinceEpoch(asInt(lot['cree_au']) * 1000), time: false),
    if (lot['contenant'] != null) '${s.t('mi_container')} : ${lot['contenant']}',
    if (from.isNotEmpty) from.length > 2 ? '${from.take(2).join(', ')}…' : from.join(', '),
  ];
}

class LotLabelDialog extends StatefulWidget {
  const LotLabelDialog({super.key, required this.lot});
  final Map<String, dynamic> lot;

  @visibleForTesting
  static Future<void> Function(Uint8List pdf)? debugPrint;

  @override
  State<LotLabelDialog> createState() => _LotLabelDialogState();
}

class _LotLabelDialogState extends State<LotLabelDialog> {
  int _copies = 1;
  int _first = 1;
  bool _busy = false;

  Future<void> _print() async {
    final s = S.of(context);
    final code = '${widget.lot['code']}';
    final lines = lotLabelLines(context, widget.lot);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final pdf = await buildLotLabels(code: code, lines: lines, copies: _copies, first: _first);
      if (LotLabelDialog.debugPrint case final print?) {
        await print(pdf);
      } else {
        await Printing.layoutPdf(name: code, onLayout: (_) async => pdf);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('mi_printFailed'))));
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _number(String key, String label, int value, ValueChanged<int> onChanged) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: DropdownButtonFormField<int>(
          key: Key(key),
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          items: [for (var i = 1; i <= kA4Eight.perPage; i++) DropdownMenuItem(value: i, child: Text('$i'))],
          onChanged: (v) => setState(() => onChanged(v!)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(s.t('mi_label')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('mi_labelHelp')),
          _number('mi-copies', s.t('mi_labelCopies'), _copies, (v) => _copies = v),
          _number('mi-first', s.t('mi_labelFirst'), _first, (v) => _first = v),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('mi-print'), onPressed: _busy ? null : _print, child: Text(s.t('mi_print'))),
      ],
    );
  }
}
