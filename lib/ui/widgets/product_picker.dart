import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import 'empty_state.dart';
import 'scanner_page.dart';

/// Live search over active products.
final productSearchProvider = StreamProvider.autoDispose
    .family<List<Product>, String>(
      (ref, query) =>
          ref.watch(databaseProvider).productsDao.watchSearch(query),
    );

/// Live stock levels at one store (productId → qty); all stores when null.
final storeLevelsProvider = StreamProvider.autoDispose
    .family<Map<String, int>, String?>(
      (ref, storeId) => ref
          .watch(databaseProvider)
          .projectionDao
          .watchLevels(storeId: storeId),
    );

/// Width from which the product list becomes a multi-column grid of cards.
const double _gridBreakpoint = 720;

/// Search box + barcode scan + product list showing stock at [storeId].
/// [trailing] draws the right-hand control for each row.
///
/// Styled after the Stitch "Search" and "Sell" exports: a tall filled search
/// field, then product cards (initial tile · name · SKU · price · stock).
/// On wide layouts the cards flow into a grid.
class ProductPicker extends ConsumerStatefulWidget {
  const ProductPicker({
    super.key,
    required this.storeId,
    required this.onPick,
    this.trailing,
    this.priceOf,
    this.bottomPadding = Insets.lg,
    this.emptyMessage = 'Add products from the Products tab.',
  });

  final String? storeId;
  final void Function(Product p) onPick;
  final Widget Function(Product p, int stock)? trailing;
  final int Function(Product p)? priceOf;
  final double bottomPadding;
  final String emptyMessage;

  @override
  ConsumerState<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends ConsumerState<ProductPicker> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await ScannerPage.scan(context);
    if (code == null || !mounted) return;
    final product = await ref
        .read(databaseProvider)
        .productsDao
        .getByBarcode(code);
    if (!mounted) return;
    if (product != null && product.isActive) {
      widget.onPick(product);
    } else {
      _search.text = code;
      setState(() => _query = code);
    }
  }

  void _clear() {
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(productSearchProvider(_query));
    final levels =
        ref.watch(storeLevelsProvider(widget.storeId)).valueOrNull ?? const {};
    final currency = ref.watch(currencyProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Insets.lg,
            Insets.sm,
            Insets.lg,
            Insets.md,
          ),
          child: PickerSearchField(
            controller: _search,
            hint: 'Search name, SKU or barcode',
            onChanged: (v) => setState(() => _query = v),
            onClear: _query.isEmpty ? null : _clear,
            onScan: _scan,
          ),
        ),
        Expanded(
          child: results.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => EmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Could not load products',
              message: '$e',
            ),
            data: (products) {
              if (products.isEmpty) {
                return EmptyState(
                  icon: _query.isEmpty
                      ? Icons.inventory_2_outlined
                      : Icons.search_off_rounded,
                  title: _query.isEmpty
                      ? 'No products yet'
                      : 'No results found',
                  message: _query.isEmpty
                      ? widget.emptyMessage
                      : 'Try another name, or scan the barcode.',
                );
              }

              Widget card(int i, {required bool compact}) {
                final p = products[i];
                final stock = levels[p.id] ?? 0;
                final low =
                    p.lowStockThreshold > 0 && stock <= p.lowStockThreshold;
                final price = (widget.priceOf ?? (p) => p.sellingPrice)(p);
                return _ProductCard(
                  product: p,
                  price: formatKobo(price, symbol: currency),
                  stock: stock,
                  low: low,
                  compact: compact,
                  onTap: () => widget.onPick(p),
                  trailing:
                      widget.trailing?.call(p, stock) ??
                      IconButton.filledTonal(
                        onPressed: () => widget.onPick(p),
                        icon: const Icon(Icons.add_rounded),
                      ),
                );
              }

              final padding = EdgeInsets.fromLTRB(
                Insets.lg,
                0,
                Insets.lg,
                widget.bottomPadding,
              );
              return LayoutBuilder(
                builder: (context, box) {
                  if (box.maxWidth >= _gridBreakpoint) {
                    return GridView.builder(
                      padding: padding,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 440,
                            mainAxisExtent: 104,
                            crossAxisSpacing: Insets.md,
                            mainAxisSpacing: Insets.md,
                          ),
                      itemCount: products.length,
                      itemBuilder: (context, i) => card(i, compact: true),
                    );
                  }
                  return ListView.separated(
                    padding: padding,
                    itemCount: products.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Insets.md),
                    itemBuilder: (context, i) => card(i, compact: false),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The tall, filled search field from the Stitch "Search" export, with an
/// optional clear (×) and barcode-scan action.
class PickerSearchField extends StatelessWidget {
  const PickerSearchField({
    super.key,
    required this.onChanged,
    this.controller,
    this.hint = 'Search',
    this.onClear,
    this.onScan,
  });

  final TextEditingController? controller;
  final ValueChanged<String> onChanged;
  final String hint;

  /// Shown as a × button when non-null.
  final VoidCallback? onClear;

  /// Shown as a barcode button when non-null.
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final none = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Corners.lg),
      borderSide: BorderSide.none,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Corners.lg),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: theme.textTheme.bodyLarge,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: scheme.surfaceContainerLow,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: Insets.lg,
            vertical: Insets.lg,
          ),
          border: none,
          enabledBorder: none,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Corners.lg),
            borderSide: BorderSide(color: scheme.primary, width: 2),
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: Insets.xs),
            child: Icon(Icons.search_rounded, color: scheme.outline),
          ),
          suffixIcon: (onClear == null && onScan == null)
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onClear != null)
                      IconButton(
                        onPressed: onClear,
                        icon: Icon(Icons.close_rounded, color: scheme.outline),
                        tooltip: 'Clear',
                      ),
                    if (onScan != null)
                      Padding(
                        padding: const EdgeInsets.only(right: Insets.xs),
                        child: IconButton(
                          onPressed: onScan,
                          icon: Icon(
                            Icons.barcode_reader,
                            color: scheme.primary,
                          ),
                          tooltip: 'Scan barcode',
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.price,
    required this.stock,
    required this.low,
    required this.compact,
    required this.onTap,
    required this.trailing,
  });

  final Product product;
  final String price;
  final int stock;
  final bool low;
  final bool compact;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sku = product.sku?.trim();
    final initial = product.name.trim().isEmpty
        ? '?'
        : product.name.trim()[0].toUpperCase();

    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.lg),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Insets.md,
            Insets.md,
            Insets.sm,
            Insets.md,
          ),
          child: Row(
            children: [
              Container(
                width: Insets.touchTarget,
                height: Insets.touchTarget,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(Corners.md),
                ),
                child: Text(
                  initial,
                  style: theme.textTheme.titleMedium!.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge!.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (sku != null && sku.isNotEmpty)
                      Text(
                        'SKU: $sku',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: Insets.xs),
                    Wrap(
                      spacing: Insets.sm,
                      runSpacing: Insets.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          price,
                          style: theme.textTheme.titleSmall!.copyWith(
                            color: scheme.primary,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        StockBadge(stock: stock, low: low),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Insets.sm),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class StockBadge extends StatelessWidget {
  const StockBadge({super.key, required this.stock, this.low = false});

  final int stock;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    final out = stock <= 0;
    final bg = out
        ? theme.colorScheme.errorContainer
        : low
        ? tokens.warningContainer
        : tokens.successContainer;
    final fg = out
        ? theme.colorScheme.onErrorContainer
        : low
        ? tokens.onWarningContainer
        : tokens.onSuccessContainer;
    final dot = out
        ? theme.colorScheme.error
        : low
        ? tokens.warning
        : tokens.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: Insets.xs),
          Text(
            out ? 'Out of stock' : '${formatQty(stock)} in stock',
            style: theme.textTheme.labelSmall!.copyWith(
              color: fg,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

/// − qty + control, after the Stitch Sell screen's quantity selector:
/// a tinted track holding two raised white buttons.
class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.quantity,
    required this.onIncrement,
    required this.onDecrement,
  });

  final int quantity;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget button(IconData icon, VoidCallback onTap, String tip) => Tooltip(
      message: tip,
      child: Material(
        color: scheme.surfaceContainerLowest,
        elevation: 0,
        shadowColor: scheme.shadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.md),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(Insets.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Corners.lg),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(Icons.remove_rounded, onDecrement, 'Decrease'),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36),
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium!.copyWith(
                fontFeatures: tabularFigures,
              ),
            ),
          ),
          button(Icons.add_rounded, onIncrement, 'Increase'),
        ],
      ),
    );
  }
}

/// Pinned bar: "N items · label   total →", after the Stitch Sell screen's
/// fixed "Confirm Sale — total" action bar.
class CartBar extends StatelessWidget {
  const CartBar({
    super.key,
    required this.count,
    required this.total,
    required this.currency,
    required this.label,
    required this.onPressed,
  });

  final int count;
  final int total;
  final String currency;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    return Material(
      color: scheme.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Insets.lg,
              vertical: Insets.lg,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Corners.xl),
                boxShadow: [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Corners.xl),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: on.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        formatQty(count),
                        style: theme.textTheme.labelMedium!.copyWith(
                          color: on,
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(width: Insets.md),
                    Flexible(
                      child: Text(
                        '${count == 1 ? 'item' : 'items'} · $label',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge!.copyWith(color: on),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      formatKobo(total, symbol: currency),
                      style: theme.textTheme.titleMedium!.copyWith(
                        color: on,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                    const SizedBox(width: Insets.sm),
                    Icon(Icons.arrow_forward_rounded, color: on),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
