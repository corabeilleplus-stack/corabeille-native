// Panier (onglet « Panier ») : quantités, total indicatif ; le serveur recalcule toujours le
// montant exact. « Commander » ouvre la caisse (même circuit de paiement que le site).
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../ui/common.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cart = AppScope.of(context).cart;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('cart'))),
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          if (cart.lines.isEmpty) {
            return Center(
              child: EmptyState(
                s.t('cartEmpty'),
                icon: Icons.shopping_cart_outlined,
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final l in cart.lines)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        NetImage(l.item.image, width: 64, height: 64),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(fcfa(context, l.totalXof)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: s.t('remove'),
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () =>
                              cart.setQuantity(l.item.id, l.quantity - 1),
                        ),
                        Text('${l.quantity}'),
                        IconButton(
                          tooltip: S.of(context).t('a11y_more'),
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () =>
                              cart.setQuantity(l.item.id, l.quantity + 1),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              ListTile(
                title: Text(s.t('total')),
                trailing: Text(
                  fcfa(context, cart.totalXof),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                s.t('cartNote'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  context.push('/caisse');
                },
                icon: const Icon(Icons.payments_outlined),
                label: Text(s.t('checkout')),
              ),
            ],
          );
        },
      ),
    );
  }
}
