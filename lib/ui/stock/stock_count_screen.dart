import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import 'stock_success.dart';
import 'stock_ui.dart';

/// Screen 09 — stock take. Walk the checklist entering counted quantities,
/// then review variances; approving emits COUNT_ADJUST deltas (the raw count
/// lives in the event note — §4 projector rules).
class StockCountScreen extends ConsumerStatefulWidget {
  const StockCountScreen({super.key});

  @override
  ConsumerState<StockCountScreen> createState() => _StockCountScreenState();
}

class _StockCountScreenState extends ConsumerState<StockCountScreen> {
  /// productId → counted quantity entered this session.
  final Map<String, int> _counts = {};
  bool _reviewing = false;
  bool _submitting = false;
  String? _storeId;

  Future<void> _enterCount(Product product, int expected) async {
    final counted = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CountKeypadSheet(
          product: product, expected: expected, initial: _counts[product.id]),
    );
    if (counted != null) {
      setState(() => _counts[product.id] = counted);
    }
  }

  Future<void> _approve(List<Product> products,
      Map<String, int> levels) async {
    final staff = ref.read(sessionProvider);
    final boot = ref.read(bootstrapProvider).valueOrNull;
    final storeId = _storeId;
    if (staff == null || boot == null || storeId == null) return;

    setState(() => _submitting = true);
    final inventory = ref.read(inventoryServiceProvider);
    var adjustments = 0;
    final failures = <String>[];
    for (final entry in _counts.entries) {
      final result = await inventory.recordCount(
        productId: entry.key,
        storeId: storeId,
        countedQty: entry.value,
        deviceId: boot.deviceId ?? 'unknown',
        staffRef: staff.staffRef,
      );
      result.when(
        ok: (event) {
          if (event != null) adjustments++;
        },
        err: failures.add,
      );
    }
    if (!mounted) return;
    setState(() => _submitting = false);
    if (failures.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Some counts could not be saved: ${failures.first}')));
      return;
    }
    final byId = {for (final p in products) p.id: p};
    final storeName = (ref.read(storesProvider).valueOrNull ?? const <Store>[])
        .where((s) => s.id == storeId)
        .map((s) => s.name)
        .firstOrNull;
    await showStockSuccess(
      context,
      title: adjustments == 0 ? 'Count complete' : 'Stock updated',
      receiptLabel: adjustments == 0
          ? 'Stock count'
          : 'Count · $adjustments adjustment${adjustments == 1 ? '' : 's'}',
      receiptMeta: storeName,
      lines: [
        for (final e in _counts.entries)
          if (byId[e.key] case final p?)
            if (e.value != (levels[e.key] ?? 0))
              StockSuccessLine(
                name: p.name,
                delta: e.value - (levels[e.key] ?? 0),
                unit: p.unit,
                detail: 'Expected ${formatQty(levels[e.key] ?? 0)} · '
                    'Counted ${formatQty(e.value)}',
              ),
      ],
      emptyMessage: 'No variances: every count matched the system.',
      primaryLabel: 'Back to Stock',
    );
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    final db = ref.watch(databaseProvider);
    final access = ref.watch(accessProvider);
    final stores = (ref.watch(storesProvider).valueOrNull ?? const <Store>[])
        .where((s) => access?.operatesAt(s.id) ?? false)
        .toList();
    if (_storeId == null && stores.isNotEmpty) _storeId = stores.first.id;
    final storeName =
        stores.where((s) => s.id == _storeId).map((s) => s.name).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(_reviewing ? 'Review variances' : 'Stock count'),
        leading: _reviewing
            ? BackButton(onPressed: () => setState(() => _reviewing = false))
            : null,
        bottom: stores.length < 2
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: StockBody(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        Insets.lg, 0, Insets.lg, Insets.sm),
                    child: Container(
                      padding: const EdgeInsets.only(
                          left: Insets.md, right: Insets.xs),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(Corners.md),
                        border: Border.all(
                            color: theme.colorScheme.outlineVariant),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _storeId,
                          borderRadius: BorderRadius.circular(Corners.lg),
                          dropdownColor:
                              theme.colorScheme.surfaceContainerLowest,
                          icon: Icon(_counts.isNotEmpty
                              ? Icons.lock_outline_rounded
                              : Icons.expand_more_rounded),
                          items: [
                            for (final s in stores)
                              DropdownMenuItem(
                                  value: s.id,
                                  child: Row(children: [
                                    Icon(Icons.storefront_outlined,
                                        size: 20,
                                        color: theme
                                            .colorScheme.onSurfaceVariant),
                                    const SizedBox(width: Insets.sm),
                                    Expanded(
                                      child: Text('Counting at ${s.name}',
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                  ])),
                          ],
                          onChanged: _counts.isNotEmpty
                              ? null // switching stores would mix counts
                              : (v) => setState(() => _storeId = v),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
      body: StreamBuilder<List<Product>>(
        stream: db.productsDao.watchActive(),
        builder: (context, productsSnap) {
          final products = productsSnap.data ?? const <Product>[];
          return StreamBuilder<Map<String, int>>(
            stream: db.projectionDao.watchLevels(storeId: _storeId ?? '-'),
            builder: (context, levelsSnap) {
              final levels = levelsSnap.data ?? const <String, int>{};
              if (products.isEmpty) {
                return const EmptyState(
                  icon: Icons.fact_check_outlined,
                  title: 'Nothing to count',
                  message: 'Add products first, then run a stock take.',
                );
              }
              return StockBody(
                child: _reviewing
                    ? _buildReview(theme, tokens, products, levels)
                    : _buildChecklist(
                        theme, tokens, products, levels, storeName),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildChecklist(ThemeData theme, StockMeshTokens tokens,
      List<Product> products, Map<String, int> levels, String? storeName) {
    final scheme = theme.colorScheme;
    final done = _counts.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              Insets.lg, Insets.md, Insets.lg, Insets.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: storeName == null
                        ? const SizedBox.shrink()
                        : CapsLabel('Counting at $storeName'),
                  ),
                  Text('$done / ${products.length} counted',
                      style: theme.textTheme.titleSmall!.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabularFigures)),
                ],
              ),
              const SizedBox(height: Insets.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: products.isEmpty ? 0 : done / products.length,
                  minHeight: 8,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.lg),
            itemCount: products.length,
            separatorBuilder: (_, _) => const SizedBox(height: Insets.sm),
            itemBuilder: (context, index) {
              final product = products[index];
              final expected = levels[product.id] ?? 0;
              final counted = _counts[product.id];
              final diff = counted == null ? 0 : counted - expected;
              return StockPanel(
                padding: const EdgeInsets.symmetric(
                    horizontal: Insets.lg, vertical: Insets.md),
                onTap: () => _enterCount(product, expected),
                child: Row(children: [
                  Icon(
                    counted == null
                        ? Icons.radio_button_unchecked_rounded
                        : Icons.check_circle_rounded,
                    color: counted == null
                        ? scheme.outlineVariant
                        : tokens.success,
                  ),
                  const SizedBox(width: Insets.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(product.name,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        Text('Expected ${formatQty(expected)}',
                            style: theme.textTheme.bodySmall!.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontFeatures: tabularFigures)),
                      ],
                    ),
                  ),
                  if (counted != null) ...[
                    const SizedBox(width: Insets.md),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatQty(counted),
                          style: theme.textTheme.titleMedium!.copyWith(
                            fontFeatures: tabularFigures,
                            color: counted == expected
                                ? tokens.success
                                : tokens.warning,
                          ),
                        ),
                        if (diff != 0)
                          Text('${diff > 0 ? '+' : ''}${formatQty(diff)}',
                              style: theme.textTheme.labelSmall!.copyWith(
                                  color: tokens.warning,
                                  fontFeatures: tabularFigures)),
                      ],
                    ),
                  ],
                ]),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                Insets.lg, Insets.sm, Insets.lg, Insets.lg),
            child: Row(children: [
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed:
                      done == 0 ? null : () => setState(() => _counts.clear()),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Reset'),
                ),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: done == 0
                      ? null
                      : () => setState(() => _reviewing = true),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Text('Review $done count${done == 1 ? '' : 's'}',
                      overflow: TextOverflow.ellipsis),
                ),
              ),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildReview(ThemeData theme, StockMeshTokens tokens,
      List<Product> products, Map<String, int> levels) {
    final scheme = theme.colorScheme;
    final byId = {for (final p in products) p.id: p};
    final entries = _counts.entries
        .where((e) => byId.containsKey(e.key))
        .toList(growable: false);
    final variances = entries
        .where((e) => e.value != (levels[e.key] ?? 0))
        .length;

    Widget stat(String label, int value, Color? color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CapsLabel(label),
              Text(formatQty(value),
                  style: theme.textTheme.headlineMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: color,
                      fontFeatures: tabularFigures)),
            ],
          ),
        );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              Insets.lg, Insets.md, Insets.lg, Insets.md),
          child: StockPanel(
            child: IntrinsicHeight(
              child: Row(children: [
                stat('Counted', entries.length, null),
                const VerticalDivider(width: Insets.xxl),
                stat('Variances', variances,
                    variances == 0 ? tokens.success : tokens.warning),
              ]),
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding:
                const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.lg),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: Insets.sm),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final product = byId[entry.key]!;
              final expected = levels[entry.key] ?? 0;
              final diff = entry.value - expected;
              return StockPanel(
                padding: const EdgeInsets.symmetric(
                    horizontal: Insets.lg, vertical: Insets.md),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(product.name,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        Text(
                            'Expected ${formatQty(expected)} · Counted ${formatQty(entry.value)}',
                            style: theme.textTheme.bodySmall!.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontFeatures: tabularFigures)),
                      ],
                    ),
                  ),
                  const SizedBox(width: Insets.md),
                  diff == 0
                      ? Icon(Icons.check_rounded, color: tokens.success)
                      : Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: Insets.md, vertical: Insets.xs),
                          decoration: BoxDecoration(
                            color: diff < 0
                                ? scheme.errorContainer
                                : tokens.successContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${diff > 0 ? '+' : ''}${formatQty(diff)}',
                            style: theme.textTheme.titleSmall!.copyWith(
                              fontFeatures: tabularFigures,
                              color: diff < 0
                                  ? scheme.onErrorContainer
                                  : tokens.onSuccessContainer,
                            ),
                          ),
                        ),
                ]),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                Insets.lg, Insets.sm, Insets.lg, Insets.lg),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _approve(products, levels),
                icon: const Icon(Icons.verified_rounded),
                label: Text(_submitting
                    ? 'Recording…'
                    : variances == 0
                        ? 'Finish count'
                        : 'Approve $variances adjustment${variances == 1 ? '' : 's'}'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountKeypadSheet extends StatefulWidget {
  const _CountKeypadSheet(
      {required this.product, required this.expected, this.initial});

  final Product product;
  final int expected;
  final int? initial;

  @override
  State<_CountKeypadSheet> createState() => _CountKeypadSheetState();
}

class _CountKeypadSheetState extends State<_CountKeypadSheet> {
  late String _value = widget.initial?.toString() ?? '';

  void _tap(String key) {
    setState(() {
      if (key == '⌫') {
        if (_value.isNotEmpty) _value = _value.substring(0, _value.length - 1);
      } else if (_value.length < 6) {
        if (_value.isEmpty && key == '0') {
          _value = '0';
        } else {
          _value += key;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final counted = int.tryParse(_value);
    final variance = counted == null ? null : counted - widget.expected;

    Widget stat(String label, String value, Color? color) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: theme.textTheme.bodySmall!
                    .copyWith(color: scheme.onSurfaceVariant)),
            Text(value,
                style: theme.textTheme.displaySmall!.copyWith(
                    color: color ?? scheme.onSurfaceVariant)),
          ],
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            Insets.xxl, 0, Insets.xxl, Insets.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.product.sku case final sku? when sku.isNotEmpty) ...[
              Align(alignment: Alignment.centerLeft, child: SkuChip(sku)),
              const SizedBox(height: Insets.sm),
            ],
            Text(widget.product.name,
                style: theme.textTheme.headlineSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: Insets.lg),
            IntrinsicHeight(
              child: Row(children: [
                stat('Expected', formatQty(widget.expected), null),
                const VerticalDivider(width: Insets.xxxl),
                stat(
                  'Variance',
                  variance == null
                      ? '—'
                      : '${variance > 0 ? '+' : ''}${formatQty(variance)}',
                  variance == null || variance == 0
                      ? null
                      : variance < 0
                          ? scheme.error
                          : tokens.warning,
                ),
              ]),
            ),
            const SizedBox(height: Insets.xl),
            const CapsLabel('Actual count'),
            const SizedBox(height: Insets.sm),
            Container(
              padding: const EdgeInsets.symmetric(vertical: Insets.sm),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(Corners.lg),
                border: Border.all(
                    color: _value.isEmpty ? scheme.outlineVariant : scheme.primary,
                    width: 2),
              ),
              child: Text(
                _value.isEmpty ? '—' : formatQty(counted ?? 0),
                textAlign: TextAlign.center,
                style: theme.textTheme.displayLarge!.copyWith(
                  color: _value.isEmpty
                      ? scheme.outlineVariant
                      : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: Insets.lg),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['', '0', '⌫'],
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: Insets.sm),
                child: Row(
                  children: [
                    for (final key in row)
                      Expanded(
                        child: key.isEmpty
                            ? const SizedBox(height: 52)
                            : Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: Insets.xs),
                                child: Material(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius:
                                      BorderRadius.circular(Corners.lg),
                                  child: InkWell(
                                    borderRadius:
                                        BorderRadius.circular(Corners.lg),
                                    onTap: () => _tap(key),
                                    child: SizedBox(
                                      height: 52,
                                      child: Center(
                                        child: key == '⌫'
                                            ? const Icon(
                                                Icons.backspace_outlined)
                                            : Text(key,
                                                style: theme.textTheme
                                                    .headlineSmall),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: Insets.sm),
            FilledButton.icon(
              onPressed: counted == null
                  ? null
                  : () => Navigator.pop(context, counted),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Confirm count'),
            ),
          ],
        ),
      ),
    );
  }
}
