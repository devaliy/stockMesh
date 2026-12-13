import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../../domain/models/staff_role.dart';
import '../widgets/scanner_page.dart';
import '../widgets/sync_status_pill.dart';
import 'product_widgets.dart';

final _productSearchProvider = StateProvider<String>((ref) => '');

/// Selected category chip (null = All).
final _categoryFilterProvider = StateProvider<String?>((ref) => null);

/// Active categories, id → name, for the chip row and card meta line.
final _categoriesByIdProvider = StreamProvider<Map<String, String>>(
  (ref) => ref
      .watch(databaseProvider)
      .referenceDao
      .watchCategories()
      .map(
        (all) => {for (final c in all.where((c) => c.isActive)) c.id: c.name},
      ),
);

final _productListProvider = StreamProvider<List<Product>>((ref) {
  final db = ref.watch(databaseProvider);
  // A filter pointing at a since-deleted category falls back to All.
  final categories = ref.watch(_categoriesByIdProvider).valueOrNull;
  final selected = ref.watch(_categoryFilterProvider);
  final categoryId =
      selected != null && (categories?.containsKey(selected) ?? false)
      ? selected
      : null;
  return db.productsDao.watchSearch(
    ref.watch(_productSearchProvider),
    categoryId: categoryId,
  );
});

final _levelsProvider = StreamProvider<Map<String, int>>((ref) {
  return ref.watch(databaseProvider).projectionDao.watchLevels();
});

/// Inventory list with total stock across stores; low-stock rows get the
/// amber badge. Adding needs the Create Product permission.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  late final TextEditingController _search = TextEditingController(
    text: ref.read(_productSearchProvider),
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String v) =>
      ref.read(_productSearchProvider.notifier).state = v;

  Future<void> _scan() async {
    final code = await ScannerPage.scan(context);
    if (code == null || !mounted) return;
    _search.text = code;
    _setQuery(code);
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(_productListProvider);
    final categories =
        ref.watch(_categoriesByIdProvider).valueOrNull ?? const {};
    final selected = ref.watch(_categoryFilterProvider);
    final activeFilter = categories.containsKey(selected) ? selected : null;
    final searching = ref.watch(_productSearchProvider).isNotEmpty;
    final canAdd = ref.watch(canProvider(Permission.createProduct));
    // The empty-catalog card carries its own Add button.
    final catalogEmpty =
        !searching &&
        activeFilter == null &&
        (products.valueOrNull?.isEmpty ?? false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Products'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: Insets.lg),
            child: Center(child: SyncStatusPill()),
          ),
        ],
      ),
      floatingActionButton: canAdd && !catalogEmpty
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/products/add'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add product'),
            )
          : null,
      body: ContentWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Insets.lg,
                Insets.sm,
                Insets.lg,
                Insets.lg,
              ),
              child: _SearchRow(
                controller: _search,
                onChanged: _setQuery,
                onScan: _scan,
              ),
            ),
            if (categories.isNotEmpty)
              _CategoryChips(
                categories: categories,
                selected: activeFilter,
                onSelected: (id) =>
                    ref.read(_categoryFilterProvider.notifier).state = id,
              ),
            Expanded(
              child: products.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load products',
                  message: '$e',
                ),
                data: (list) {
                  if (list.isEmpty) {
                    if (searching || activeFilter != null) {
                      return EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No products found',
                        message: searching
                            ? 'Check the spelling or scan the item instead.'
                            : 'No products in ${categories[activeFilter]} yet.',
                      );
                    }
                    return _EmptyCatalog(canAdd: canAdd);
                  }
                  return _ProductList(
                    products: list,
                    title: activeFilter == null
                        ? 'All products'
                        : categories[activeFilter]!,
                    categories: categories,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.controller,
    required this.onChanged,
    required this.onScan,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(Corners.lg);
    final none = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide.none,
    );
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: 'Search by name, SKU or barcode…',
              prefixIcon: Icon(Icons.search_rounded, color: scheme.outline),
              filled: true,
              fillColor: scheme.surfaceContainer,
              border: none,
              enabledBorder: none,
              focusedBorder: OutlineInputBorder(
                borderRadius: radius,
                borderSide: BorderSide(color: scheme.primary, width: 2),
              ),
            ),
          ),
        ),
        const SizedBox(width: Insets.md),
        Tooltip(
          message: 'Scan barcode',
          child: Material(
            color: scheme.primaryContainer,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onScan,
              child: SizedBox.square(
                dimension: Insets.ctaHeight,
                child: Icon(
                  Icons.barcode_reader,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final Map<String, String> categories;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final sorted = categories.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        children: [
          _Pill(
            label: 'All',
            selected: selected == null,
            onTap: () => onSelected(null),
          ),
          for (final e in sorted)
            _Pill(
              label: e.value,
              selected: selected == e.key,
              onTap: () => onSelected(e.key),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: Insets.sm),
      child: Material(
        color: selected ? scheme.primary : scheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
            child: Center(
              child: Text(
                label,
                style: theme.textTheme.labelMedium!.copyWith(
                  color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductList extends ConsumerWidget {
  const _ProductList({
    required this.products,
    required this.title,
    required this.categories,
  });

  final List<Product> products;
  final String title;
  final Map<String, String> categories;

  static const _minCardWidth = 380.0;
  static const _gridCardHeight = 132.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final levels = ref.watch(_levelsProvider).valueOrNull ?? const {};
    final currency = ref.watch(currencyProvider);
    final n = products.length;

    Widget card(Product p, {required bool compact}) => _ProductCard(
      product: p,
      qty: levels[p.id] ?? 0,
      currency: currency,
      category: categories[p.categoryId],
      compact: compact,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const pad = EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, 96);
        final usable = constraints.maxWidth - pad.horizontal;
        final cols = ((usable + Insets.lg) / (_minCardWidth + Insets.lg))
            .floor()
            .clamp(1, 6);

        final header = Padding(
          padding: const EdgeInsets.only(top: Insets.xxl, bottom: Insets.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
              Text(
                n == 1 ? '1 item' : '${formatQty(n)} items',
                style: theme.textTheme.labelSmall!.copyWith(
                  color: theme.colorScheme.outline,
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
          ),
        );

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: pad.left),
              sliver: SliverToBoxAdapter(child: header),
            ),
            SliverPadding(
              padding: pad,
              sliver: cols == 1
                  ? SliverList.separated(
                      itemCount: n,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Insets.lg),
                      itemBuilder: (_, i) => card(products[i], compact: false),
                    )
                  : SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: Insets.lg,
                        crossAxisSpacing: Insets.lg,
                        mainAxisExtent: _gridCardHeight,
                      ),
                      itemCount: n,
                      itemBuilder: (_, i) => card(products[i], compact: true),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.qty,
    required this.currency,
    required this.category,
    required this.compact,
  });

  final Product product;
  final int qty;
  final String currency;
  final String? category;

  /// Fixed-height grid cell: names stay on one line.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final low =
        product.lowStockThreshold > 0 && qty <= product.lowStockThreshold;
    final meta = [
      ?category,
      if (product.sku != null) 'SKU ${product.sku}',
      if (product.barcode != null) product.barcode!,
    ].join(' • ');

    return SurfaceCard(
      onTap: () => context.go('/products/${product.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProductThumb(name: product.name, size: compact ? 56 : 72),
          const SizedBox(width: Insets.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: compact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (low) ...[
                      const SizedBox(width: Insets.sm),
                      const LowStockTag(),
                    ],
                  ],
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: Insets.xs),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall!.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: Insets.sm),
                Row(
                  children: [
                    Tag(
                      label: '${formatQty(qty)} ${product.unit}',
                      icon: low ? Icons.warning_amber_rounded : null,
                      background: low
                          ? tokens.warningContainer
                          : scheme.surfaceContainerHigh,
                      foreground: low
                          ? tokens.onWarningContainer
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: Insets.sm),
                    Expanded(
                      child: Text(
                        formatKobo(product.sellingPrice, symbol: currency),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium!.copyWith(
                          color: scheme.primary,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: scheme.outline),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "No products yet" — the Stitch empty-shelves card.
class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.canAdd});

  final bool canAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Insets.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: Insets.xxl,
                  vertical: Insets.xxxl,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(Corners.xxl),
                      ),
                      child: Icon(
                        Icons.inventory_2_outlined,
                        size: 56,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: Insets.xxl),
                    Text(
                      'Your shelves are empty',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: Insets.md),
                    Text(
                      canAdd
                          ? 'Add your first product to start selling.'
                          : 'Products added on the main phone appear here automatically.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (canAdd) ...[
                const SizedBox(height: Insets.xxl),
                FilledButton.icon(
                  onPressed: () => context.push('/products/add'),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add product'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
