import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// One bar of [TrendBarChart].
class TrendBar {
  const TrendBar({
    required this.label,
    required this.value,
    required this.tooltip,
    this.highlight = false,
  });

  /// Axis label under the bar (may be empty to thin out dense axes).
  final String label;
  final int value;
  final String tooltip;
  final bool highlight;
}

/// Vertical bar chart drawn with plain widgets (Stitch "Sales Trends"):
/// baseline + left axis rule, bars graded from a pale primary tint up to the
/// solid primary for the highlighted bar. Negative values draw as empty.
class TrendBarChart extends StatelessWidget {
  const TrendBarChart({super.key, required this.bars, this.height = 200});

  final List<TrendBar> bars;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxValue = bars.fold<int>(0, (m, b) => math.max(m, b.value));
    final dense = bars.length > 12;
    final axis = BorderSide(color: scheme.outlineVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
          decoration: BoxDecoration(border: Border(left: axis, bottom: axis)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, bar) in bars.indexed)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: dense ? 1 : Insets.xs),
                    child: Tooltip(
                      message: bar.tooltip,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: maxValue <= 0 || bar.value <= 0
                              ? 0.02
                              : math.max(0.02, bar.value / maxValue),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 40),
                            child: Container(
                              decoration: BoxDecoration(
                                color: bar.highlight
                                    ? scheme.primary
                                    : scheme.primaryContainer.withValues(
                                        alpha: 0.2 +
                                            0.6 * (i + 1) / bars.length),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(Corners.sm)),
                              ),
                            ),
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
          child: Row(
            children: [
              for (final bar in bars)
                Expanded(
                  child: Text(
                    bar.label,
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: bar.highlight
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: bar.highlight ? FontWeight.w600 : null,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One slice of [DonutChart].
class DonutSlice {
  const DonutSlice(this.value, this.color);
  final double value;
  final Color color;
}

/// Ring chart (Stitch "Category Mix"): a pale outer halo, coloured arcs and
/// a centred label.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.slices,
    required this.center,
    this.size = 168,
  });

  final List<DonutSlice> slices;
  final Widget center;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DonutPainter(
          slices: slices,
          halo: scheme.surfaceContainer,
          track: scheme.surfaceContainerHigh,
        ),
        child: Center(child: center),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.slices, required this.halo, required this.track});

  final List<DonutSlice> slices;
  final Color halo;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    const haloWidth = 12.0;
    const ringWidth = 20.0;
    canvas.drawCircle(
        c,
        outer - haloWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = haloWidth
          ..color = halo);
    final r = outer - haloWidth - ringWidth / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth;
    final total = slices.fold<double>(0, (a, s) => a + math.max(0, s.value));
    if (total <= 0) {
      canvas.drawCircle(c, r, ring..color = track);
      return;
    }
    var start = -math.pi / 2;
    for (final s in slices) {
      if (s.value <= 0) continue;
      final sweep = 2 * math.pi * s.value / total;
      canvas.drawArc(rect, start, sweep, false, ring..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.slices != slices || old.halo != halo || old.track != track;
}

/// Thin rounded progress track used to show a share of the leader.
class ShareBar extends StatelessWidget {
  const ShareBar({super.key, required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Corners.sm),
      child: LinearProgressIndicator(
        value: fraction.clamp(0.0, 1.0),
        minHeight: 4,
        color: color,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      ),
    );
  }
}

/// Dashed rounded-rectangle outline (Stitch empty-state illustration frame).
class DashedRRectPainter extends CustomPainter {
  DashedRRectPainter({required this.color, this.radius = Corners.xl});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}
