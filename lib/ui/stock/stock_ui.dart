import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Shared building blocks for the Stock screens, following the Stitch
/// "StockMesh Terminal" look: white bordered panels on the cool canvas,
/// tinted icon chips, small uppercase field labels.

/// Content is never wider than this on desktop.
const double kStockMaxWidth = double.infinity;

/// Centers [child] and caps it at [kStockMaxWidth].
class StockBody extends StatelessWidget {
  const StockBody({super.key, required this.child, this.maxWidth = kStockMaxWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}

/// White, bordered, rounded container (Stitch `rounded-2xl border
/// border-outline-variant bg-surface-container-lowest`).
class StockPanel extends StatelessWidget {
  const StockPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Insets.xl),
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(Corners.xl);
    return Material(
      color: color ?? scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Tinted square icon badge (`p-2 bg-primary-container/10 rounded-lg`).
class IconChip extends StatelessWidget {
  const IconChip(this.icon, {super.key, required this.color, this.size = 22});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Insets.sm),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(Corners.md),
        ),
        child: Icon(icon, color: color, size: size),
      );
}

/// Small field label above an input ("Adjustment Quantity").
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Insets.sm),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .labelMedium!
                .copyWith(fontWeight: FontWeight.w600)),
      );
}

/// Uppercase metric caption ("CURRENT STOCK", "TODAY'S SALES").
class CapsLabel extends StatelessWidget {
  const CapsLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(text.toUpperCase(),
        style: theme.textTheme.labelSmall!.copyWith(
            color: color ?? theme.colorScheme.onSurfaceVariant,
            letterSpacing: 1));
  }
}

/// Blue "SKU: …" chip used on product headers.
class SkuChip extends StatelessWidget {
  const SkuChip(this.sku, {super.key});
  final String sku;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.infoChip,
        borderRadius: BorderRadius.circular(Corners.sm),
      ),
      child: Text('SKU: $sku',
          style: theme.textTheme.labelSmall!.copyWith(color: tokens.onInfoChip)),
    );
  }
}

/// Lays [children] out in equal columns that wrap: [phoneColumns] under
/// 600 wide, otherwise as many as fit at [minTileWidth] (max [maxColumns]).
/// An odd trailing tile on phones spans the full row.
class ResponsiveTiles extends StatelessWidget {
  const ResponsiveTiles({
    super.key,
    required this.children,
    this.minTileWidth = 220,
    this.maxColumns = 5,
    this.phoneColumns = 2,
    this.spacing = Insets.md,
  });

  final List<Widget> children;
  final double minTileWidth;
  final int maxColumns;
  final int phoneColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final cols = w < 600
            ? phoneColumns
            : ((w + spacing) ~/ (minTileWidth + spacing))
                .clamp(1, maxColumns)
                .clamp(1, children.isEmpty ? 1 : children.length);
        final tileW = (w - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var i = 0; i < children.length; i++)
              SizedBox(
                width: w < 600 &&
                        i == children.length - 1 &&
                        children.length % cols != 0
                    ? w
                    : tileW,
                child: children[i],
              ),
          ],
        );
      });
}
