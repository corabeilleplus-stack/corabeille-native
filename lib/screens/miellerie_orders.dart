// Miellerie, ordres de production : ce que la plateforme demande de produire, et où on en est.
// Un ordre ne se refuse pas : il attend le miel, se commence, puis se termine quand ses pots sont
// entrés en stock.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'miellerie_forms.dart';

/// Ordres ouverts, le plus pressé d'abord. Null avec un poste d'avant la version 0.7.0.
Future<List<Map<String, dynamic>>?> loadOrders() async {
  try {
    final list = (await poste.get('/v1/ordres'))['ordres'];
    return list == null ? null : jsonList(list);
  } on PosteRefused catch (e) {
    if (e.status == 404) return null;
    rethrow;
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard(this.order, {super.key, this.onJar});
  final Map<String, dynamic> order;

  /// Ouvre la mise en pot avec le bon format ; absent si la personne ne produit pas.
  final VoidCallback? onJar;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final state = '${order['etat']}';
    final asked = asInt(order['quantite']), made = asInt(order['faits']);
    final due = DateTime.tryParse('${order['pour_le']}T11:00:00Z');
    return Card(
      key: Key('mi-order-${order['numero']}'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text('${order['format_nom']}', style: t.titleMedium)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: toneColor(context, state == 'waiting' ? Tone.warn : Tone.ok),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(s.t('mi_order_$state'), style: t.labelSmall),
              ),
            ]),
            const SizedBox(height: 4),
            Text(s.t('mi_orderN', {'n': '${order['numero']}', 'by': '${order['demandeur']}'}), style: t.bodySmall),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: asked == 0 ? 0 : (made / asked).clamp(0, 1), color: Brand.gold, backgroundColor: Theme.of(context).colorScheme.outlineVariant, minHeight: 8),
            const SizedBox(height: 8),
            Text(forKind(s, 'mi_orderMade', isWax(order), {'made': '$made', 'asked': '$asked', 'stock': '${order['en_stock']}'})),
            if (due != null) Text(s.t('mi_orderDue', {'date': dateTime(context, due, time: false)})),
            if (order['consigne'] case final String note) Text(note),
            if (order['raison'] case final String why) Text(why, key: const Key('mi-order-why')),
            if (made >= asked)
              Text(forKind(s, 'mi_orderLabels', isWax(order)))
            else if (onJar != null) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                key: Key('mi-order-jar-${order['numero']}'),
                onPressed: onJar,
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(forKind(s, 'mi_a_jar', isWax(order))),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
