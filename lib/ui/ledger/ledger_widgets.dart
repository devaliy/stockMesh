import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Widest the content column grows on desktop windows.
const double kLedgerMaxWidth = double.infinity;

/// Horizontal padding that keeps content inside [kLedgerMaxWidth] while the
/// scrollable itself stays full width (so the wheel works anywhere).
double cappedSidePadding(double width, {double max = kLedgerMaxWidth}) =>
    math.max(Insets.lg, (width - max) / 2 + Insets.lg);

/// Centres [child] in a column at most [max] wide.
class CappedWidth extends StatelessWidget {
  const CappedWidth({super.key, required this.child, this.max = kLedgerMaxWidth});

  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: max),
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}

/// Rounded-square initial badge for a customer or supplier.
class PartyAvatar extends StatelessWidget {
  const PartyAvatar({super.key, required this.name, this.color, this.size = 40});

  final String name;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Corners.md),
      ),
      child: Text(
        name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
        style: theme.textTheme.titleSmall!.copyWith(color: c),
      ),
    );
  }
}

/// Stitch "large numeric" card: caps label, big tabular figure, accent rule.
class BalanceHeroCard extends StatelessWidget {
  const BalanceHeroCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.trailing,
    this.footer,
  });

  final String label;
  final String value;
  final Color color;
  final String? trailing;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(),
                style: theme.textTheme.labelSmall!
                    .copyWith(color: muted, letterSpacing: 1)),
            const SizedBox(height: Insets.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: theme.textTheme.displaySmall!
                            .copyWith(color: color)),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: Insets.sm),
                  Padding(
                    padding: const EdgeInsets.only(bottom: Insets.xs),
                    child: Text(trailing!,
                        style: theme.textTheme.labelMedium!.copyWith(
                            color: muted, fontFeatures: tabularFigures)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: Insets.md),
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(Corners.sm),
              ),
            ),
            if (footer != null) ...[
              const SizedBox(height: Insets.md),
              Text(footer!,
                  style: theme.textTheme.bodySmall!
                      .copyWith(color: muted, fontFeatures: tabularFigures)),
            ],
          ],
        ),
      ),
    );
  }
}

/// A white card holding list rows separated by hairlines.
class RowsCard extends StatelessWidget {
  const RowsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, c) in children.indexed) ...[
              if (i > 0) const Divider(indent: Insets.lg, endIndent: Insets.lg),
              c,
            ],
          ],
        ),
      );
}
