import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/models/staff_role.dart';
import '../../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/product_picker.dart';
import '../widgets/sync_status_pill.dart';
import 'cart_controller.dart';
import 'cart_panel.dart';

/// From this width the sell screen shows the product grid and a persistent
/// cart panel side by side instead of a pinned cart bar.
const double _twoPaneBreakpoint = 900;
const double _cartPanelWidth = 380;

/// Point of sale. Sales always come out of the selling-point store
/// (SRS FR-STORE-02). Works fully offline.
class SellScreen extends ConsumerWidget {
  const SellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final canSell = ref.watch(canProvider(Permission.makeSales));
    final store = ref.watch(sellingStoreProvider).valueOrNull;
    final cart = ref.watch(cartProvider);
    final cartCtl = ref.read(cartProvider.notifier);
    final currency = ref.watch(currencyProvider);

    void checkout() => context.push('/sell/checkout');

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= _twoPaneBreakpoint;

        final picker = ProductPicker(
          storeId: store?.id,
          bottomPadding: cart.isEmpty || wide ? Insets.lg : 120,
          onPick: cartCtl.add,
          trailing: (p, stock) {
            final inCart = cart
                .where((i) => i.product.id == p.id)
                .fold(0, (s, i) => s + i.quantity);
            if (inCart == 0) {
              return IconButton.filledTonal(
                onPressed: () => cartCtl.add(p),
                icon: const Icon(Icons.add_rounded),
              );
            }
            return QtyStepper(
              quantity: inCart,
              onIncrement: () => cartCtl.changeQty(p.id, 1),
              onDecrement: () => inCart <= 1
                  ? cartCtl.remove(p.id)
                  : cartCtl.changeQty(p.id, -1),
            );
          },
        );

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Sell',
                  style: theme.appBarTheme.titleTextStyle!.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (store != null)
                  Text(
                    store.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Sales history',
                icon: const Icon(Icons.receipt_long_outlined),
                onPressed: () => context.push('/sell/history'),
              ),
              const Padding(
                padding: EdgeInsets.only(right: Insets.lg),
                child: Center(child: SyncStatusPill()),
              ),
            ],
          ),
          body: !canSell
              ? const EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'Selling is not enabled for you',
                  message:
                      'Ask the Owner or an Admin for the Make Sales access.',
                )
              : wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: picker),
                    SizedBox(
                      width: _cartPanelWidth,
                      child: CartPanel(onCheckout: checkout),
                    ),
                  ],
                )
              : picker,
          bottomSheet: cart.isEmpty || !canSell || wide
              ? null
              : CartBar(
                  count: cartCount(cart),
                  total: cartTotal(cart),
                  currency: currency,
                  label: 'Checkout',
                  onPressed: checkout,
                ),
        );
      },
    );
  }
}
