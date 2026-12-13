import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../theme/app_theme.dart';
import '../widgets/sync_status_pill.dart';
import 'stock_ui.dart';

/// One row on the success receipt: a product and how its stock moved.
class StockSuccessLine {
  const StockSuccessLine({
    required this.name,
    required this.delta,
    this.unit,
    this.detail,
  });

  final String name;

  /// Signed change in stock (+ received/found, − removed/sent).
  final int delta;
  final String? unit;

  /// Secondary text under the name (SKU, reason, counted figures…).
  final String? detail;
}

/// Which button closed the success page.
enum StockSuccessAction { primary, secondary }

/// Shows the "Stock updated" confirmation (Stitch success_stock_updated)
/// on top of the current screen. Resolves to the button pressed, or null if
/// the page was dismissed with the system back gesture.
Future<StockSuccessAction?> showStockSuccess(
  BuildContext context, {
  required String title,
  required String receiptLabel,
  String? receiptMeta,
  required List<StockSuccessLine> lines,
  String? emptyMessage,
  required String primaryLabel,
  IconData primaryIcon = Icons.inventory_2_outlined,
  String? secondaryLabel,
  IconData? secondaryIcon,
}) =>
    Navigator.of(context).push<StockSuccessAction>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => StockSuccessPage(
        title: title,
        receiptLabel: receiptLabel,
        receiptMeta: receiptMeta,
        lines: lines,
        emptyMessage: emptyMessage,
        primaryLabel: primaryLabel,
        primaryIcon: primaryIcon,
        secondaryLabel: secondaryLabel,
        secondaryIcon: secondaryIcon,
      ),
    ));

class StockSuccessPage extends StatelessWidget {
  const StockSuccessPage({
    super.key,
    required this.title,
    required this.receiptLabel,
    this.receiptMeta,
    required this.lines,
    this.emptyMessage,
    required this.primaryLabel,
    this.primaryIcon = Icons.inventory_2_outlined,
    this.secondaryLabel,
    this.secondaryIcon,
  });

  final String title;
  final String receiptLabel;
  final String? receiptMeta;
  final List<StockSuccessLine> lines;
  final String? emptyMessage;
  final String primaryLabel;
  final IconData primaryIcon;
  final String? secondaryLabel;
  final IconData? secondaryIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: Insets.lg),
            child: Center(child: SyncStatusPill()),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              Insets.lg, Insets.sm, Insets.lg, Insets.xxl),
          child: StockBody(
            maxWidth: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: _SuccessBadge()),
                const SizedBox(height: Insets.xxl),
                Text(title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium!
                        .copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: Insets.md),
                Text(
                  'Saved on this device. It will sync to your other devices '
                  'automatically.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge!
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: Insets.xxxl),
                _Receipt(
                  label: receiptLabel,
                  meta: receiptMeta,
                  lines: lines,
                  emptyMessage: emptyMessage,
                ),
                const SizedBox(height: Insets.xxxl),
                FilledButton.icon(
                  onPressed: () =>
                      Navigator.pop(context, StockSuccessAction.primary),
                  icon: Icon(primaryIcon),
                  label: Text(primaryLabel),
                ),
                if (secondaryLabel != null) ...[
                  const SizedBox(height: Insets.md),
                  OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, StockSuccessAction.secondary),
                    icon: Icon(secondaryIcon ?? Icons.arrow_back_rounded),
                    label: Text(secondaryLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Concentric emerald rings around a big check (Stitch hero).
class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = StockMeshTokens.of(context);
    return SizedBox(
      width: 176,
      height: 176,
      child: Stack(alignment: Alignment.center, children: [
        Container(
          decoration: BoxDecoration(
              shape: BoxShape.circle, color: tokens.successContainer),
        ),
        Container(
          width: 136,
          height: 136,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.inversePrimary.withValues(alpha: 0.35)),
        ),
        Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.primary,
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.3),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Icon(Icons.check_rounded, color: scheme.onPrimary, size: 56),
        ),
        Positioned(
          top: 14,
          right: 18,
          child: _Dot(size: 14, color: scheme.inversePrimary),
        ),
        Positioned(
          bottom: 40,
          left: 4,
          child: _Dot(size: 20, color: tokens.infoChip),
        ),
      ]),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      );
}

class _Receipt extends StatelessWidget {
  const _Receipt({
    required this.label,
    required this.meta,
    required this.lines,
    required this.emptyMessage,
  });

  final String label;
  final String? meta;
  final List<StockSuccessLine> lines;
  final String? emptyMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    return StockPanel(
      padding: const EdgeInsets.symmetric(
          horizontal: Insets.xxl, vertical: Insets.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: CapsLabel(label)),
            if (meta != null)
              Flexible(
                child: Text(meta!,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium!
                        .copyWith(color: scheme.onSurfaceVariant)),
              ),
          ]),
          const SizedBox(height: Insets.md),
          const Divider(),
          if (lines.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Insets.lg),
              child: Text(emptyMessage ?? '',
                  style: theme.textTheme.bodyLarge!
                      .copyWith(color: scheme.onSurfaceVariant)),
            ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: Insets.lg),
              child: Row(children: [
                IconChip(
                  line.delta >= 0
                      ? Icons.north_east_rounded
                      : Icons.south_east_rounded,
                  color: line.delta >= 0 ? tokens.success : scheme.error,
                  size: 20,
                ),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(line.name,
                          style: theme.textTheme.titleSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      if (line.detail != null)
                        Text(line.detail!,
                            style: theme.textTheme.bodySmall!
                                .copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: Insets.md),
                Text(
                  '${line.delta > 0 ? '+' : ''}${formatQty(line.delta)}'
                  '${line.unit == null ? '' : ' ${line.unit}'}',
                  style: theme.textTheme.titleMedium!.copyWith(
                    color: line.delta >= 0 ? tokens.success : scheme.error,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}
