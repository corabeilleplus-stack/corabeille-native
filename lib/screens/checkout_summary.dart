// Détail du montant avant de payer : taxes comprises, acompte et reste, frais de livraison.
// Estimation du serveur ; le montant définitif vient de la préparation du paiement.
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/remote.dart';

class CheckoutSummary extends StatelessWidget {
  const CheckoutSummary({super.key, required this.items, required this.balanceMode, required this.onBalanceMode});

  /// Lignes du panier : product_id et quantity.
  final List<Map<String, dynamic>> items;
  final String balanceMode;
  final ValueChanged<String> onBalanceMode;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget line(String label, num? value, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        key: key,
        children: [
          Expanded(child: Text(label)),
          Text(fcfa(context, value?.round())),
        ],
      ),
    );
    return RemoteSection<Map<String, dynamic>>(
      key: ValueKey(items.map((i) => '${i['product_id']}:${i['quantity']}').join(',')),
      load: (Api api) async => jsonMap(await api.fn('cartTaxPreview', {'items': items})),
      isEmpty: (d) => d['subtotal'] == null,
      builder: (context, d, _) {
        final regime = '${d['regime']}';
        final balance = asInt(d['balance']);
        final due = d['balance_due_days'];
        return [
          line(s.t('cks_subtotal'), d['subtotal'] as num?),
          if (regime != 'undefined') ...[
            if (asInt(d['vat']) > 0) line(s.t('cks_vat'), d['vat'] as num?),
            if (asInt(d['specific']) > 0) line(s.t('cks_specific'), d['specific'] as num?),
            if (regime == 'tps' && asInt(d['vat']) == 0) Text(s.t('cks_tps'), style: Theme.of(context).textTheme.bodySmall),
          ],
          if (balance > 0) ...[
            const SizedBox(height: 8),
            Text(s.t('cks_depositTitle'), style: Theme.of(context).textTheme.titleSmall),
            line(s.t('cks_deposit'), d['deposit'] as num?, key: const Key('cks-deposit')),
            line(s.t(balanceMode == 'online' ? 'cks_restOnline' : 'cks_restDelivery'), balance),
            RadioGroup<String>(
              groupValue: balanceMode,
              onChanged: (v) => onBalanceMode(v ?? 'online'),
              child: Column(
                children: [
                  for (final m in const ['online', 'on_delivery'])
                    RadioListTile<String>(key: Key('cks-$m'), contentPadding: EdgeInsets.zero, value: m, title: Text(s.t('cks_mode_$m'))),
                ],
              ),
            ),
            if (due != null) Text(s.t('cks_due', {'n': '$due'}), style: Theme.of(context).textTheme.bodySmall),
          ],
        ];
      },
    );
  }
}

/// Frais de livraison calculés par la distance, dès que la position est donnée.
class DeliveryQuote extends StatelessWidget {
  const DeliveryQuote({super.key, required this.items, required this.lat, required this.lng});
  final List<Map<String, dynamic>> items;
  final double lat;
  final double lng;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      key: ValueKey('${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}'),
      quiet: false,
      load: (api) async => jsonMap(await api.fn('shopDeliveryQuote', {'lat': lat, 'lng': lng, 'items': items})),
      builder: (context, q, _) => [
        Text(
          q['ok'] != true
              ? s.t(q['reason'] == 'out_of_range' ? 'cks_outOfRange' : 'rs_error')
              : s.t(q['fee_paid_at'] == 'order' ? 'cks_feeNow' : 'cks_feeLater', {
                  'f': fcfa(context, (q['fee_xof'] as num?)?.round()),
                  'd': '${q['distance_km'] ?? ''}',
                }),
          key: const Key('cks-quote'),
        ),
      ],
    );
  }
}
