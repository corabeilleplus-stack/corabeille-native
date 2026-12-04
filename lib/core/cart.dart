// Panier de l'application (gardé sur l'appareil pendant la session). Le prix affiché est
// indicatif : le serveur recalcule toujours le montant avant le paiement, comme sur le site.
import 'package:flutter/foundation.dart';

import '../models.dart';

class CartLine {
  CartLine(this.item, this.quantity);
  final Item item;
  int quantity;
  int get totalXof => (item.priceXof ?? 0) * quantity;
}

class Cart extends ChangeNotifier {
  final List<CartLine> _lines = [];
  List<CartLine> get lines => List.unmodifiable(_lines);
  int get count => _lines.fold(0, (n, l) => n + l.quantity);
  int get totalXof => _lines.fold(0, (n, l) => n + l.totalXof);

  void add(Item product, [int quantity = 1]) {
    final i = _lines.indexWhere((l) => l.item.id == product.id);
    if (i >= 0) {
      _lines[i].quantity = (_lines[i].quantity + quantity).clamp(1, 99);
    } else {
      _lines.add(CartLine(product, quantity.clamp(1, 99)));
    }
    notifyListeners();
  }

  void setQuantity(String id, int quantity) {
    final i = _lines.indexWhere((l) => l.item.id == id);
    if (i < 0) return;
    if (quantity <= 0) {
      _lines.removeAt(i);
    } else {
      _lines[i].quantity = quantity.clamp(1, 99);
    }
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    notifyListeners();
  }
}
