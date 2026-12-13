import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../domain/receipt.dart';

/// One product line in a cart. [unitPrice] starts at the product's price
/// and may be changed by staff holding Edit Price.
class CartItem {
  const CartItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
  });

  final Product product;
  final int quantity;
  final int unitPrice;

  int get lineTotal => unitPrice * quantity;

  CartItem copyWith({int? quantity, int? unitPrice}) => CartItem(
        product: product,
        quantity: quantity ?? this.quantity,
        unitPrice: unitPrice ?? this.unitPrice,
      );

  ReceiptLine toLine() => ReceiptLine(
        productId: product.id,
        name: product.name,
        quantity: quantity,
        unitPrice: unitPrice,
      );
}

/// A cart of products. Used for sales (selling price) and purchases (cost
/// price): [priceOf] picks which.
class CartController extends Notifier<List<CartItem>> {
  CartController(this.priceOf);

  final int Function(Product p) priceOf;

  @override
  List<CartItem> build() => const [];

  void add(Product product, {int quantity = 1}) {
    final index = state.indexWhere((i) => i.product.id == product.id);
    if (index == -1) {
      state = [
        ...state,
        CartItem(
            product: product, quantity: quantity, unitPrice: priceOf(product)),
      ];
    } else {
      changeQty(product.id, quantity);
    }
  }

  void changeQty(String productId, int delta) {
    state = [
      for (final item in state)
        if (item.product.id == productId && item.quantity + delta > 0)
          item.copyWith(quantity: item.quantity + delta)
        else
          item
    ];
  }

  void setQty(String productId, int quantity) {
    if (quantity <= 0) return remove(productId);
    state = [
      for (final item in state)
        item.product.id == productId ? item.copyWith(quantity: quantity) : item
    ];
  }

  void setPrice(String productId, int unitPrice) {
    state = [
      for (final item in state)
        item.product.id == productId
            ? item.copyWith(unitPrice: unitPrice)
            : item
    ];
  }

  void remove(String productId) {
    state = state.where((i) => i.product.id != productId).toList();
  }

  void clear() => state = const [];

  List<ReceiptLine> toLines() => [for (final i in state) i.toLine()];
}

final cartProvider = NotifierProvider<CartController, List<CartItem>>(
    () => CartController((p) => p.sellingPrice));

final purchaseCartProvider = NotifierProvider<CartController, List<CartItem>>(
    () => CartController((p) => p.costPrice));

int cartTotal(List<CartItem> items) =>
    items.fold(0, (sum, item) => sum + item.lineTotal);

int cartCount(List<CartItem> items) =>
    items.fold(0, (sum, item) => sum + item.quantity);
