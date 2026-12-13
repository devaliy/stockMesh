import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/product_picker.dart';
import 'cart_controller.dart';

/// Persistent cart shown beside the product grid on wide windows. Reads and
/// edits the same [cartProvider] the phone layout uses; checkout goes
/// through [onCheckout] exactly like the phone's CartBar.
class CartPanel extends ConsumerWidget {
  const CartPanel({super.key, required this.onCheckout});

  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cart = ref.watch(cartProvider);
    final ctl = ref.read(cartProvider.notifier);
    final currency = ref.watch(currencyProvider);
    String money(int v) => formatKobo(v, symbol: currency);
    final count = cartCount(cart);
    final total = cartTotal(cart);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      child: SafeArea(
        left: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Insets.xl,
                Insets.xl,
                Insets.lg,
                Insets.sm,
              ),
              child: Row(
                children: [
                  Text('Current sale', style: theme.textTheme.titleMedium),
                  const SizedBox(width: Insets.sm),
                  if (count > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Insets.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${formatQty(count)} ${count == 1 ? 'item' : 'items'}',
                        style: theme.textTheme.labelSmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: cart.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Insets.xxl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.point_of_sale_rounded,
                              size: 40,
                              color: scheme.outline,
                            ),
                            const SizedBox(height: Insets.md),
                            Text(
                              'Tap a product to add it to the sale.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium!.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Insets.lg,
                        vertical: Insets.sm,
                      ),
                      itemCount: cart.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Insets.sm),
                      itemBuilder: (context, i) {
                        final item = cart[i];
                        return Container(
                          padding: const EdgeInsets.all(Insets.md),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(Corners.lg),
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${money(item.unitPrice)} each',
                                      style: theme.textTheme.bodySmall!
                                          .copyWith(
                                            color: scheme.onSurfaceVariant,
                                            fontFeatures: tabularFigures,
                                          ),
                                    ),
                                    const SizedBox(height: Insets.xs),
                                    Text(
                                      money(item.lineTotal),
                                      style: theme.textTheme.titleSmall!
                                          .copyWith(
                                            color: scheme.primary,
                                            fontFeatures: tabularFigures,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: Insets.sm),
                              QtyStepper(
                                quantity: item.quantity,
                                onIncrement: () =>
                                    ctl.changeQty(item.product.id, 1),
                                onDecrement: () => item.quantity <= 1
                                    ? ctl.remove(item.product.id)
                                    : ctl.changeQty(item.product.id, -1),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(Insets.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Total block in the Sell screen's secondary-container
                  // price chip style.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Insets.xl,
                      vertical: Insets.md,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(Corners.lg),
                    ),
                    child: Row(
                      children: [
                        Text(
                          'TOTAL',
                          style: theme.textTheme.labelSmall!.copyWith(
                            color: scheme.onSecondaryContainer.withValues(
                              alpha: 0.85,
                            ),
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(width: Insets.md),
                        Expanded(
                          child: FittedBox(
                            alignment: Alignment.centerRight,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              money(total),
                              style: theme.textTheme.headlineLarge!.copyWith(
                                color: scheme.onSecondaryContainer,
                                fontWeight: FontWeight.w700,
                                fontFeatures: tabularFigures,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Insets.md),
                  FilledButton.icon(
                    onPressed: cart.isEmpty ? null : onCheckout,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Corners.xl),
                      ),
                    ),
                    icon: const Icon(Icons.point_of_sale_rounded),
                    label: const Text('Checkout'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
