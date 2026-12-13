import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/models/event_type.dart';
import '../../domain/models/staff_role.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import '../widgets/ref_actions.dart';
import 'product_widgets.dart';

final _productProvider = StreamProvider.autoDispose.family<Product?, String>(
  (ref, id) => ref.watch(databaseProvider).productsDao.watchById(id),
);

final _byStoreProvider = StreamProvider.autoDispose
    .family<Map<String, int>, String>(
      (ref, id) =>
          ref.watch(databaseProvider).projectionDao.watchProductByStore(id),
    );

final _historyProvider = StreamProvider.autoDispose
    .family<List<StockEvent>, String>(
      (ref, id) =>
          ref.watch(databaseProvider).eventsDao.watchForProduct(id, limit: 100),
    );

/// Human label + icon for an event type.
(IconData, String) eventLabel(
  StockEventType? type,
  String raw,
) => switch (type) {
  StockEventType.sale => (Icons.point_of_sale_rounded, 'Sale'),
  StockEventType.purchase => (Icons.add_shopping_cart_rounded, 'Purchase'),
  StockEventType.receive => (Icons.move_to_inbox_rounded, 'Received'),
  StockEventType.adjust => (Icons.tune_rounded, 'Adjustment'),
  StockEventType.countAdjust => (Icons.fact_check_rounded, 'Stock count'),
  StockEventType.saleReturn => (Icons.keyboard_return_rounded, 'Sale reversed'),
  StockEventType.purchaseReturn => (Icons.undo_rounded, 'Purchase reversed'),
  StockEventType.transferOut => (Icons.outbox_rounded, 'Transfer out'),
  StockEventType.transferIn => (Icons.move_to_inbox_outlined, 'Transfer in'),
  StockEventType.damage => (Icons.dangerous_outlined, 'Damaged'),
  _ => (Icons.receipt_outlined, raw),
};

/// Product detail: stock per store, prices, and the movement history.
class ProductDetailsScreen extends ConsumerWidget {
  const ProductDetailsScreen({super.key, required this.productId});

  final String productId;

  /// At this width the history moves into its own column.
  static const _twoColumnWidth = 900.0;

  Future<void> _delete(BuildContext context, WidgetRef ref, Product p) async {
    final ok = await confirmAction(
      context,
      title: 'Delete ${p.name}?',
      message:
          'It will no longer appear for sale or purchase. Its sales history is kept.',
    );
    if (!ok || !context.mounted) return;
    final data = p.toJson()..['isActive'] = false;
    final done = await saveRef(
      context,
      ref,
      entity: RefEntityName.product,
      id: p.id,
      data: data,
      success: 'Product deleted',
    );
    if (done && context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    final product = ref.watch(_productProvider(productId)).valueOrNull;
    final byStore =
        ref.watch(_byStoreProvider(productId)).valueOrNull ?? const {};
    final history = ref.watch(_historyProvider(productId));
    final stores = ref.watch(storesByIdProvider).valueOrNull ?? const {};
    final staff = ref.watch(staffByRefProvider).valueOrNull ?? const {};
    final currency = ref.watch(currencyProvider);
    final canEdit = ref.watch(canProvider(Permission.editProduct));
    final canDelete = ref.watch(canProvider(Permission.deleteProduct));
    final category = ref.watch(_categoryName(product?.categoryId)).valueOrNull;

    if (product == null || !product.isActive) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Product not found',
        ),
      );
    }
    final total = byStore.values.fold(0, (a, b) => a + b);
    final low =
        product.lowStockThreshold > 0 && total <= product.lowStockThreshold;
    final fmt = DateFormat('d/M/yy HH:mm');
    final scheme = theme.colorScheme;

    // ---- Header: category chip, name, SKU ----
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProductThumb(name: product.name, size: 72),
            const SizedBox(width: Insets.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (category != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Insets.md,
                        vertical: Insets.xs,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.successContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        category,
                        style: theme.textTheme.labelSmall!.copyWith(
                          color: tokens.onSuccessContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: Insets.sm),
                  ],
                  Text(product.name, style: theme.textTheme.headlineMedium),
                  if (product.sku != null)
                    Text(
                      'SKU: ${product.sku}',
                      style: theme.textTheme.labelSmall!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );

    // ---- Current stock ----
    final stockCard = SurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CURRENT STOCK',
                  style: theme.textTheme.labelSmall!.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Insets.xs),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatQty(total),
                        style: theme.textTheme.displayLarge!.copyWith(
                          color: low ? tokens.warning : scheme.primary,
                        ),
                      ),
                      TextSpan(
                        text: '  ${product.unit}',
                        style: theme.textTheme.titleMedium!.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  'In stock across all stores',
                  style: theme.textTheme.labelMedium!.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (low) const LowStockTag(),
        ],
      ),
    );

    // ---- Prices ----
    Widget priceTile(String label, int kobo, Color valueColor) => Expanded(
      child: SurfaceCard(
        color: scheme.surfaceContainerLow,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium!.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Insets.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatKobo(kobo, symbol: currency),
                style: theme.textTheme.headlineMedium!.copyWith(
                  color: valueColor,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final prices = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          priceTile('Selling price', product.sellingPrice, scheme.secondary),
          const SizedBox(width: Insets.lg),
          priceTile('Cost price', product.costPrice, scheme.onSurfaceVariant),
        ],
      ),
    );

    // ---- Barcode + low-stock setting ----
    final details = SurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.xl,
        vertical: Insets.sm,
      ),
      child: Column(
        children: [
          if (product.barcode != null) ...[
            _DetailRow(
              icon: Icons.barcode_reader,
              label: 'Barcode',
              value: product.barcode!,
            ),
            const Divider(),
          ],
          _DetailRow(
            icon: Icons.notifications_active_outlined,
            label: 'Low stock alert',
            value: product.lowStockThreshold == 0
                ? 'Off'
                : 'At ${product.lowStockThreshold}',
          ),
        ],
      ),
    );

    // ---- Distribution per store ----
    final activeStores = stores.values.where((s) => s.isActive).toList();
    final showDistribution = byStore.length > 1 || stores.length > 1;
    final distribution = SurfaceCard(
      color: scheme.surfaceContainerLow,
      bordered: false,
      child: Column(
        children: [
          for (final (i, s) in activeStores.indexed) ...[
            if (i > 0) const SizedBox(height: Insets.lg),
            _StoreBar(
              name: s.name,
              qty: byStore[s.id] ?? 0,
              total: total,
              color: i.isEven ? scheme.primary : scheme.secondary,
            ),
          ],
        ],
      ),
    );

    // ---- Movement history ----
    final historySection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Inventory history', icon: Icons.history_rounded),
        const SizedBox(height: Insets.md),
        history.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('$e'),
          data: (events) => events.isEmpty
              ? SurfaceCard(
                  child: Text(
                    'No stock movement yet.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              : SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, e) in events.indexed) ...[
                        if (i > 0) const Divider(),
                        _HistoryRow(
                          event: e,
                          subtitle: [
                            fmt.format(
                              DateTime.fromMillisecondsSinceEpoch(e.createdAt),
                            ),
                            stores[e.storeId]?.name ?? '',
                            staff[e.staffRef]?.fullName ?? '',
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );

    final overview = <Widget>[
      header,
      const SizedBox(height: Insets.xxl),
      stockCard,
      const SizedBox(height: Insets.lg),
      prices,
      const SizedBox(height: Insets.lg),
      details,
      if (showDistribution) ...[
        const SizedBox(height: Insets.xxl),
        const SectionTitle(
          'Distribution',
          icon: Icons.store_mall_directory_outlined,
        ),
        const SizedBox(height: Insets.md),
        distribution,
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Product'),
        actions: [
          if (canEdit)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit',
              onPressed: () => context.push('/products/${product.id}/edit'),
            ),
          if (canDelete)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
              onPressed: () => _delete(context, ref, product),
            ),
        ],
      ),
      body: ContentWidth(
        child: LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < _twoColumnWidth) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  Insets.lg,
                  Insets.sm,
                  Insets.lg,
                  Insets.xxxl,
                ),
                children: [
                  ...overview,
                  const SizedBox(height: Insets.xxl),
                  historySection,
                ],
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Insets.xxl,
                Insets.sm,
                Insets.xxl,
                Insets.xxxl,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: overview,
                    ),
                  ),
                  const SizedBox(width: Insets.xxl),
                  Expanded(flex: 6, child: historySection),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

final _categoryName = StreamProvider.autoDispose.family<String?, String?>((
  ref,
  id,
) {
  if (id == null) return Stream.value(null);
  return ref
      .watch(databaseProvider)
      .referenceDao
      .watchCategories()
      .map(
        (all) => all.where((c) => c.id == id && c.isActive).firstOrNull?.name,
      );
});

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.md),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: Insets.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall!.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  value,
                  style: theme.textTheme.titleMedium!.copyWith(
                    fontFeatures: tabularFigures,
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

class _StoreBar extends StatelessWidget {
  const _StoreBar({
    required this.name,
    required this.qty,
    required this.total,
    required this.color,
  });

  final String name;
  final int qty;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = total <= 0 ? 0.0 : (qty / total).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(name, style: theme.textTheme.bodyLarge)),
            Text(
              formatQty(qty),
              style: theme.textTheme.titleMedium!.copyWith(
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: Insets.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: share,
            minHeight: 8,
            color: color,
            backgroundColor: theme.colorScheme.surfaceContainerHigh,
          ),
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.event, required this.subtitle});

  final StockEvent event;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final (icon, label) = eventLabel(
      StockEventType.fromWire(event.eventType),
      event.eventType,
    );
    final positive = event.quantityDelta > 0;
    final accent = positive ? tokens.success : scheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.lg,
        vertical: Insets.md,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: positive
                  ? tokens.successContainer
                  : scheme.surfaceContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 20,
              color: positive ? accent : scheme.secondary,
            ),
          ),
          const SizedBox(width: Insets.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.titleSmall),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (event.hubSeq == null)
            Padding(
              padding: const EdgeInsets.only(right: Insets.xs),
              child: Tooltip(
                message: 'Waiting to sync',
                child: Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          Text(
            '${positive ? '+' : ''}${formatQty(event.quantityDelta)}',
            style: theme.textTheme.titleMedium!.copyWith(
              color: accent,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}
