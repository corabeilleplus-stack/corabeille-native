// Mes taxes (0192) dans l'application, onglet Argent du producteur : mêmes fonctions que le site.
// ptaxMine : retenues récentes, reversements mensuels (à payer, payé avec référence, annulé) et
// ventes sans retenue avec leur raison ; ptaxReceiptUrl : lien court vers la quittance de la DGI
// (le producteur ne voit que les siennes, le serveur le vérifie). Invisible si la base n'est pas
// prête ou si le compte n'est pas producteur.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

/// Mois d'un reversement (AAAA-MM-JJ) → MM/AAAA.
String taxMonth(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class MyTaxesSection extends StatefulWidget {
  const MyTaxesSection({super.key, this.opener});
  final Future<void> Function(String url)? opener;
  @override
  State<MyTaxesSection> createState() => _MyTaxesSectionState();
}

class _MyTaxesSectionState extends State<MyTaxesSection> {
  Map<String, dynamic>? _d;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('ptaxMine'));
      if (mounted) setState(() => _d = d);
    } catch (_) {
      // Base pas prête ou compte non producteur : la rubrique ne s'affiche pas.
    }
  }

  Future<void> _receipt(Map<String, dynamic> r) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final u = jsonMap(await AppScope.of(context).api.fn('ptaxReceiptUrl', {'id': r['id']}));
      final url = '${u['url'] ?? ''}';
      if (!url.startsWith('https://')) throw StateError('url');
      final open = widget.opener ?? (x) => launchUrl(Uri.parse(x), mode: LaunchMode.externalApplication);
      await open(url);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('ptx_receiptFailed'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final reasons = jsonMap(d['not_withheld']);
    final remits = jsonList(d['remittances']);
    final lines = jsonList(d['lines']);
    return Card(
      key: const Key('my-taxes'),
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('ptx_title'), style: t.titleMedium),
            const SizedBox(height: 4),
            Text(s.t('ptx_help'), style: t.bodySmall),
            if (reasons.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${s.t('ptx_notWithheld')} ${reasons.entries.map((e) => '${s.has('ptx_reason_${e.key}') ? s.t('ptx_reason_${e.key}') : e.key} (${e.value})').join(' ; ')}',
                key: const Key('my-taxes-reasons'),
              ),
            ],
            const SizedBox(height: 12),
            Text(s.t('ptx_remittances'), style: t.titleSmall),
            if (remits.isEmpty) Text(s.t('ptx_noRemittance'), style: t.bodySmall),
            for (final r in remits)
              ListTile(
                key: Key('ptx-r-${r['id']}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${taxMonth(r['month'])} · ${fcfa(context, asInt(r['total_xof']))}'),
                subtitle: Text([
                  s.has('ptx_st_${r['status']}') ? s.t('ptx_st_${r['status']}') : '${r['status']}',
                  if ('${r['paid_reference'] ?? ''}'.isNotEmpty) '${r['paid_reference']}',
                ].join(' · ')),
                trailing: r['has_receipt'] == true
                    ? TextButton.icon(
                        key: Key('ptx-receipt-${r['id']}'),
                        onPressed: () => _receipt(r),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: Text(s.t('ptx_receipt')),
                      )
                    : null,
              ),
            const SizedBox(height: 12),
            Text(s.t('ptx_lines'), style: t.titleSmall),
            if (lines.isEmpty) Text(s.t('ptx_noLine'), style: t.bodySmall),
            for (final l in lines.take(50))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${dateTime(context, DateTime.tryParse('${l['created_at'] ?? ''}'), time: false)} · ${l['label'] ?? ''} '
                        '(${s.t('ptx_pctOf', {'pct': '${l['pct'] ?? ''}', 'base': fcfa(context, asInt(l['base_xof']))})})',
                        style: t.bodySmall,
                      ),
                    ),
                    Text(fcfa(context, asInt(l['amount_xof'])), style: t.bodySmall),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
