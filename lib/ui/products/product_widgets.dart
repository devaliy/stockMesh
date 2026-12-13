import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Page content width: unbounded, so lists and grids fill wide windows.
const double kContentMaxWidth = double.infinity;

/// Centres [child] and caps it at [maxWidth] so wide windows keep a readable
/// measure while phones get the full width.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = kContentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Level-1 card from the Stitch exports: white surface, 16 radius, hairline
/// outline-variant border and a very soft shadow.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Insets.xl),
    this.color,
    this.onTap,
    this.bordered = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(Corners.xl);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: color ?? scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: bordered
              ? BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Icon + title header used to split cards into sections
/// ("General Information", "Inventory History", …).
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    required this.icon,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: Insets.sm),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Square tile standing in for a product photo (the app stores no images):
/// the product's initials on a tinted surface.
class ProductThumb extends StatelessWidget {
  const ProductThumb({super.key, required this.name, this.size = 64});

  final String name;
  final double size;

  String get _initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final letters = words.take(2).map((w) => w.characters.first.toUpperCase());
    return letters.isEmpty ? '?' : letters.join();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Corners.lg),
      ),
      child: Text(
        _initials,
        style: theme.textTheme.titleMedium!.copyWith(
          color: theme.colorScheme.primary,
          fontSize: size * 0.3,
        ),
      ),
    );
  }
}

/// Small rectangular tag: "LOW STOCK", "12 in stock", …
class Tag extends StatelessWidget {
  const Tag({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
    this.uppercase = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.sm,
        vertical: Insets.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(Corners.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: Insets.xs),
          ],
          Text(
            uppercase ? label.toUpperCase() : label,
            style:
                (uppercase
                        ? theme.textTheme.labelSmall!.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          )
                        : theme.textTheme.labelSmall!)
                    .copyWith(color: foreground, fontFeatures: tabularFigures),
          ),
        ],
      ),
    );
  }
}

/// Amber "LOW STOCK" tag (warning token, never red — low stock is not an
/// error).
class LowStockTag extends StatelessWidget {
  const LowStockTag({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = StockMeshTokens.of(context);
    return Tag(
      label: 'Low stock',
      uppercase: true,
      background: tokens.warningContainer,
      foreground: tokens.onWarningContainer,
    );
  }
}
