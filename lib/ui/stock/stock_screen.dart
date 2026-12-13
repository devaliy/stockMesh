import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/providers.dart';
import '../../domain/models/staff_role.dart';
import '../../domain/reporting_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/sync_status_pill.dart';
import 'stock_ui.dart';

final _lowStockProvider = StreamProvider.autoDispose
    .family<List<LowStockItem>, String?>((ref, storeId) =>
        ref.watch(reportingServiceProvider).watchLowStock(storeId: storeId));

final _stockValueProvider = StreamProvider.autoDispose<int>(
    (ref) => ref.watch(reportingServiceProvider).watchStockValueKobo());

final _stockFilterProvider = StateProvider<String?>((ref) => null);

/// The Stock tab: purchases, transfers, adjustments, counts, and a live
/// low-stock list per store.
class StockScreen extends ConsumerWidget {
  const StockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final can = ref.watch(accessProvider);
    final stores = ref.watch(storesProvider).valueOrNull ?? const [];
    final storeId = ref.watch(_stockFilterProvider);
    final lowStock = ref.watch(_lowStockProvider(storeId));
    // Stock value is a cost figure — only shown to report viewers.
    final showValue = can?.can(Permission.viewReports) ?? false;
    final stockValue = showValue ? ref.watch(_stockValueProvider) : null;
    final currency = ref.watch(currencyProvider);

    final actions = [
      if (can?.can(Permission.createPurchase) ?? false)
        (Icons.add_shopping_cart_rounded, 'New purchase', '/stock/purchase'),
      if (can?.can(Permission.createPurchase) ?? false)
        (Icons.receipt_long_outlined, 'Purchases', '/stock/purchases'),
      if (can?.can(Permission.createStockTransfer) ?? false)
        (Icons.swap_horiz_rounded, 'Transfer', '/stock/transfer'),
      if (can?.can(Permission.createStockAdjustment) ?? false)
        (Icons.tune_rounded, 'Adjust stock', '/stock/adjust'),
      if (can?.can(Permission.stockCount) ?? false)
        (Icons.fact_check_rounded, 'Stock count', '/stock/count'),
    ];

    final items = lowStock.valueOrNull;
    final lowCount = items?.where((i) => i.quantity > 0).length;
    final outCount = items?.where((i) => i.quantity <= 0).length;
    String count(int? n) => n == null ? '—' : formatQty(n);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: Insets.lg),
            child: Center(child: SyncStatusPill()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            Insets.lg, Insets.sm, Insets.lg, Insets.xxxl),
        children: [
          StockBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Receive, move and count stock across your stores.',
                    style: theme.textTheme.bodyLarge!
                        .copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: Insets.xl),
                if (actions.isEmpty)
                  StockPanel(
                    child: Row(children: [
                      IconChip(Icons.lock_outline_rounded,
                          color: scheme.onSurfaceVariant),
                      const SizedBox(width: Insets.md),
                      const Expanded(
                        child: Text(
                            'You have no stock tasks. Ask the Owner or an Admin for access.'),
                      ),
                    ]),
                  )
                else
                  ResponsiveTiles(
                    minTileWidth: 200,
                    children: [
                      for (final (i, (icon, label, path)) in actions.indexed)
                        _ActionTile(
                          icon: icon,
                          label: label,
                          primary: i == 0,
                          onTap: () => context.push(path),
                        ),
                    ],
                  ),
                const SizedBox(height: Insets.xl),
                ResponsiveTiles(
                  minTileWidth: 260,
                  maxColumns: 3,
                  children: [
                    _KpiTile(
                      icon: Icons.warning_amber_rounded,
                      iconColor: tokens.warning,
                      label: 'Low stock items',
                      value: count(lowCount),
                      valueColor:
                          (lowCount ?? 0) > 0 ? tokens.warning : null,
                    ),
                    _KpiTile(
                      icon: Icons.remove_shopping_cart_outlined,
                      iconColor: scheme.error,
                      label: 'Out of stock',
                      value: count(outCount),
                      valueColor: (outCount ?? 0) > 0 ? scheme.error : null,
                    ),
                    if (stockValue != null)
                      _KpiTile(
                        icon: Icons.account_balance_wallet_rounded,
                        iconColor: scheme.secondary,
                        label: 'Stock value · all stores',
                        value: stockValue.valueOrNull == null
                            ? '—'
                            : formatKobo(stockValue.valueOrNull!,
                                symbol: currency, showDecimals: false),
                      ),
                  ],
                ),
                const SizedBox(height: Insets.xxl),
                Row(children: [
                  Expanded(
                    child: Text('Low stock',
                        style: theme.textTheme.titleMedium),
                  ),
                  Container(
                    padding: const EdgeInsets.only(
                        left: Insets.md, right: Insets.xs),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: storeId,
                        borderRadius: BorderRadius.circular(Corners.lg),
                        dropdownColor: scheme.surfaceContainerLowest,
                        icon: const Icon(Icons.expand_more_rounded),
                        style: theme.textTheme.labelMedium!
                            .copyWith(color: scheme.onSurface),
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('All stores')),
                          for (final s in stores)
                            DropdownMenuItem(value: s.id, child: Text(s.name)),
                        ],
                        onChanged: (v) =>
                            ref.read(_stockFilterProvider.notifier).state = v,
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: Insets.md),
                lowStock.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(Insets.xxl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => Text('$e'),
                  data: (items) => items.isEmpty
                      ? StockPanel(
                          child: Row(children: [
                            IconChip(Icons.check_circle_outline_rounded,
                                color: tokens.success),
                            const SizedBox(width: Insets.md),
                            const Expanded(
                                child: Text('Nothing is running low. Nice.')),
                          ]),
                        )
                      : StockPanel(
                          padding: EdgeInsets.zero,
                          child: Column(children: [
                            for (final (i, item) in items.indexed) ...[
                              if (i > 0)
                                const Divider(
                                    indent: Insets.lg, endIndent: Insets.lg),
                              _LowStockRow(
                                item: item,
                                onTap: () =>
                                    context.go('/products/${item.productId}'),
                              ),
                            ],
                          ]),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Quick-action tile. The first one gets the filled emerald treatment of
/// the dashboard's primary CTA; the rest are white bordered cards.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = primary ? scheme.onPrimary : scheme.onSurface;
    return SizedBox(
      height: 104,
      child: StockPanel(
        color: primary ? scheme.primary : null,
        padding: const EdgeInsets.all(Insets.lg),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            primary
                ? Icon(icon, color: scheme.onPrimary)
                : IconChip(icon, color: scheme.primary, size: 20),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall!.copyWith(color: fg)),
          ],
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StockPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconChip(icon, color: iconColor),
          const SizedBox(height: Insets.lg),
          CapsLabel(label),
          const SizedBox(height: Insets.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: theme.textTheme.headlineMedium!.copyWith(
                  fontWeight: FontWeight.w800,
                  color: valueColor ?? theme.colorScheme.onSurface,
                  fontFeatures: tabularFigures,
                )),
          ),
        ],
      ),
    );
  }
}

class _LowStockRow extends StatelessWidget {
  const _LowStockRow({required this.item, required this.onTap});

  final LowStockItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final out = item.quantity <= 0;
    final color = out ? scheme.error : tokens.warning;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Insets.lg, vertical: Insets.md),
        child: Row(children: [
          IconChip(out ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
              color: color, size: 20),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Text('Reorder at ${formatQty(item.threshold)}',
                    style: theme.textTheme.bodySmall!
                        .copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: Insets.md),
          Text(
            formatQty(item.quantity),
            style: theme.textTheme.titleMedium!.copyWith(
              color: color,
              fontFeatures: tabularFigures,
            ),
          ),
          const SizedBox(width: Insets.xs),
          Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}
