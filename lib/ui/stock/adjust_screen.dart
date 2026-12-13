import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../domain/stock_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/product_picker.dart';
import 'stock_success.dart';
import 'stock_ui.dart';
import 'store_selector.dart';

/// Add or remove stock with a reason (damage, loss, correction…).
class AdjustScreen extends ConsumerStatefulWidget {
  const AdjustScreen({super.key});

  @override
  ConsumerState<AdjustScreen> createState() => _AdjustScreenState();
}

class _AdjustScreenState extends ConsumerState<AdjustScreen> {
  String? _storeId;

  Future<void> _adjust(Product p, int stock) async {
    final storeName = ref
        .read(myStoresProvider)
        .where((st) => st.id == _storeId)
        .map((st) => st.name)
        .firstOrNull;
    final result = await showModalBottomSheet<(int, AdjustReason, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _AdjustSheet(product: p, stock: stock, storeName: storeName),
    );
    if (result == null || !mounted) return;
    final staff = ref.read(sessionProvider);
    final boot = ref.read(bootstrapProvider).valueOrNull;
    if (staff == null || boot == null) return;
    final r = await ref.read(stockServiceProvider).adjust(
          storeId: _storeId!,
          productId: p.id,
          delta: result.$1,
          reason: result.$2,
          note: result.$3,
          deviceId: boot.deviceId ?? 'unknown',
          staffRef: staff.staffRef,
        );
    if (!mounted || !reportResult(context, r)) return;
    final action = await showStockSuccess(
      context,
      title: 'Stock adjusted',
      receiptLabel: 'Adjustment',
      receiptMeta: storeName,
      lines: [
        StockSuccessLine(
          name: p.name,
          delta: result.$1,
          unit: p.unit,
          detail: [
            result.$2.label,
            if (result.$3.isNotEmpty) result.$3,
          ].join(' · '),
        ),
      ],
      primaryLabel: 'Adjust more stock',
      primaryIcon: Icons.tune_rounded,
      secondaryLabel: 'Back to Stock',
      secondaryIcon: Icons.inventory_2_outlined,
    );
    if (action == StockSuccessAction.secondary && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final stores = ref.watch(myStoresProvider);
    _storeId ??= stores.isEmpty ? null : stores.first.id;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Adjust stock'),
        actions: [
          TextButton(onPressed: () => context.pop(), child: const Text('Done')),
        ],
      ),
      body: StockBody(
        child: Column(children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
            child: StoreDropdown(
              stores: stores,
              value: _storeId,
              onChanged: (v) => setState(() => _storeId = v),
            ),
          ),
          const SizedBox(height: Insets.sm),
          Expanded(
            child: ProductPicker(
              storeId: _storeId,
              onPick: (p) async {
                final stock = await ref
                    .read(databaseProvider)
                    .projectionDao
                    .quantityOf(p.id, _storeId ?? '');
                if (_storeId != null) await _adjust(p, stock);
              },
              trailing: (p, stock) => IconButton.filledTonal(
                onPressed: _storeId == null ? null : () => _adjust(p, stock),
                icon: const Icon(Icons.tune_rounded),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet(
      {required this.product, required this.stock, this.storeName});

  final Product product;
  final int stock;
  final String? storeName;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  bool _remove = true;
  AdjustReason _reason = AdjustReason.damaged;
  final _qty = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final next = ((int.tryParse(_qty.text) ?? 0) + delta).clamp(0, 999999);
    setState(() => _qty.text = next == 0 ? '' : '$next');
  }

  static IconData _reasonIcon(AdjustReason r) => switch (r) {
        AdjustReason.damaged => Icons.broken_image_outlined,
        AdjustReason.expired => Icons.event_busy_outlined,
        AdjustReason.lost => Icons.report_gmailerrorred_outlined,
        AdjustReason.found => Icons.search_rounded,
        AdjustReason.correction => Icons.edit_note_rounded,
        AdjustReason.other => Icons.more_horiz_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final qty = int.tryParse(_qty.text) ?? 0;
    final after = widget.stock + (_remove ? -qty : qty);
    final reasons = _remove
        ? const [
            AdjustReason.damaged,
            AdjustReason.expired,
            AdjustReason.lost,
            AdjustReason.correction,
            AdjustReason.other
          ]
        : const [AdjustReason.found, AdjustReason.correction, AdjustReason.other];
    if (!reasons.contains(_reason)) _reason = reasons.first;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg,
          MediaQuery.viewInsetsOf(context).bottom + Insets.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Product header (Stitch: SKU · name · current stock | location).
          StockPanel(
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.all(Insets.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.product.sku case final sku? when sku.isNotEmpty) ...[
                  SkuChip(sku),
                  const SizedBox(height: Insets.xs),
                ],
                Text(widget.product.name, style: theme.textTheme.titleLarge),
                const SizedBox(height: Insets.md),
                IntrinsicHeight(
                  child: Row(children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CapsLabel('In stock'),
                        Text.rich(TextSpan(children: [
                          TextSpan(
                              text: formatQty(widget.stock),
                              style: theme.textTheme.headlineMedium!.copyWith(
                                  color: tokens.success,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: tabularFigures)),
                          TextSpan(
                              text: ' ${widget.product.unit}',
                              style: theme.textTheme.bodyMedium!
                                  .copyWith(color: scheme.onSurfaceVariant)),
                        ])),
                      ],
                    ),
                    if (widget.storeName != null) ...[
                      const VerticalDivider(width: Insets.xxl),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CapsLabel('Store'),
                            Text(widget.storeName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge),
                          ],
                        ),
                      ),
                    ],
                  ]),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.xl),
          const FieldLabel('Adjustment type'),
          Container(
            padding: const EdgeInsets.all(Insets.xs),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(Corners.lg),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Row(children: [
              for (final (remove, label, icon) in const [
                (true, 'Remove', Icons.remove_circle_outline_rounded),
                (false, 'Add', Icons.add_circle_outline_rounded),
              ])
                Expanded(
                  child: _TypeButton(
                    label: label,
                    icon: icon,
                    selected: _remove == remove,
                    onTap: () => setState(() => _remove = remove),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: Insets.xl),
          const FieldLabel('Quantity'),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(Corners.lg),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(children: [
              IconButton(
                onPressed: qty <= 0 ? null : () => _step(-1),
                icon: const Icon(Icons.remove_rounded),
                iconSize: 28,
                padding: const EdgeInsets.all(Insets.md),
              ),
              Expanded(
                child: TextField(
                  controller: _qty,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: theme.textTheme.headlineMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabularFigures),
                  decoration: const InputDecoration(
                    hintText: '0',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                onPressed: () => _step(1),
                icon: const Icon(Icons.add_rounded),
                iconSize: 28,
                padding: const EdgeInsets.all(Insets.md),
              ),
            ]),
          ),
          if (qty > 0)
            Padding(
              padding: const EdgeInsets.only(top: Insets.sm, left: Insets.xs),
              child: Text('Stock after: ${formatQty(after)}',
                  style: theme.textTheme.bodySmall!.copyWith(
                      color: after < 0 ? scheme.error : scheme.onSurfaceVariant,
                      fontFeatures: tabularFigures)),
            ),
          const SizedBox(height: Insets.xl),
          const FieldLabel('Reason'),
          LayoutBuilder(builder: (context, c) {
            final w = (c.maxWidth - Insets.sm) / 2;
            return Wrap(
              spacing: Insets.sm,
              runSpacing: Insets.sm,
              children: [
                for (final r in reasons)
                  SizedBox(
                    width: w,
                    child: _ReasonButton(
                      label: r.label,
                      icon: _reasonIcon(r),
                      selected: _reason == r,
                      onTap: () => setState(() => _reason = r),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: Insets.xl),
          const FieldLabel('Note (optional)'),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                hintText: 'Add context for this adjustment…'),
          ),
          const SizedBox(height: Insets.xl),
          PrimaryButton(
            label: 'Save adjustment',
            icon: Icons.save_outlined,
            onPressed: qty <= 0
                ? null
                : () {
                    if (_remove && qty > widget.stock) {
                      showSnack(context,
                          'You can remove at most ${widget.stock}.', error: true);
                      return;
                    }
                    Navigator.pop(
                        context, (_remove ? -qty : qty, _reason, _note.text.trim()));
                  },
          ),
          const SizedBox(height: Insets.lg),
          Container(
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(Corners.md),
              border: Border(left: BorderSide(color: scheme.primary, width: 3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 18, color: scheme.primary),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    'Logged under your name. To undo, record a corrective '
                    'adjustment.',
                    style: theme.textTheme.bodySmall!
                        .copyWith(color: scheme.onSurfaceVariant),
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

class _TypeButton extends StatelessWidget {
  const _TypeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Material(
      color: selected ? scheme.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(Corners.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(Corners.md),
        onTap: onTap,
        child: SizedBox(
          height: Insets.touchTarget,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: Insets.sm),
              Text(label,
                  style: theme.textTheme.titleSmall!.copyWith(color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReasonButton extends StatelessWidget {
  const _ReasonButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final radius = BorderRadius.circular(Corners.md);
    return Material(
      color: selected ? tokens.infoChip : scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
            color: selected ? scheme.secondary : scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: SizedBox(
          height: Insets.touchTarget,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 18,
                  color: selected ? tokens.onInfoChip : scheme.onSurfaceVariant),
              const SizedBox(width: Insets.sm),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium!.copyWith(
                        color: selected ? tokens.onInfoChip : scheme.onSurface)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
