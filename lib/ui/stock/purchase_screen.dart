import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../sell/cart_controller.dart';
import '../sell/receipt_form.dart';
import '../widgets/product_picker.dart';
import 'stock_ui.dart';
import 'store_selector.dart';

/// Purchase from a supplier into one store: pick items at cost price, then
/// review taxes and payment.
class PurchaseScreen extends ConsumerStatefulWidget {
  const PurchaseScreen({super.key});

  @override
  ConsumerState<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends ConsumerState<PurchaseScreen> {
  String? _storeId;

  @override
  Widget build(BuildContext context) {
    final stores = ref.watch(myStoresProvider);
    _storeId ??= stores.isEmpty ? null : stores.first.id;
    final cart = ref.watch(purchaseCartProvider);
    final ctl = ref.read(purchaseCartProvider.notifier);
    final currency = ref.watch(currencyProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('New purchase')),
      body: StockBody(
        child: Column(children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
            child: StockPanel(
              padding: const EdgeInsets.all(Insets.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    IconChip(Icons.move_to_inbox_rounded,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Receive stock',
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                              cart.isEmpty
                                  ? 'Pick items below at cost price.'
                                  : '${cartCount(cart)} item${cartCount(cart) == 1 ? '' : 's'} in this purchase',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: Insets.lg),
                  StoreDropdown(
                    label: 'Receive into',
                    stores: stores,
                    value: _storeId,
                    onChanged: cart.isNotEmpty
                        ? null
                        : (v) => setState(() => _storeId = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Insets.sm),
          Expanded(
            child: ProductPicker(
              storeId: _storeId,
              priceOf: (p) => p.costPrice,
              bottomPadding: cart.isEmpty ? Insets.lg : 120,
              onPick: ctl.add,
              trailing: (p, _) {
                final inCart = cart
                    .where((i) => i.product.id == p.id)
                    .fold(0, (s, i) => s + i.quantity);
                return inCart == 0
                    ? IconButton.filledTonal(
                        onPressed: () => ctl.add(p),
                        icon: const Icon(Icons.add_rounded))
                    : QtyStepper(
                        quantity: inCart,
                        onIncrement: () => ctl.changeQty(p.id, 1),
                        onDecrement: () => inCart <= 1
                            ? ctl.remove(p.id)
                            : ctl.changeQty(p.id, -1));
              },
            ),
          ),
        ]),
      ),
      bottomSheet: cart.isEmpty || _storeId == null
          ? null
          : CartBar(
              count: cartCount(cart),
              total: cartTotal(cart),
              currency: currency,
              label: 'Review',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      ReceiptForm(isSale: false, storeId: _storeId!))),
            ),
    );
  }
}
