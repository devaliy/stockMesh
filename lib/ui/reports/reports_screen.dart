import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/providers.dart';
import '../../domain/models/staff_role.dart';
import '../../domain/reporting_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/file_export.dart';
import '../../theme/app_theme.dart';
import '../widgets/sync_status_pill.dart';
import 'report_charts.dart';

/// Selected report range as [fromMs, toMs).
class ReportRange {
  const ReportRange(this.fromMs, this.toMs, this.label);

  final int fromMs;
  final int toMs;
  final String label;

  static ReportRange today() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    return ReportRange(start.millisecondsSinceEpoch,
        start.add(const Duration(days: 1)).millisecondsSinceEpoch, 'Today');
  }

  static ReportRange days(int n, String label) {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    final start = end.subtract(Duration(days: n));
    return ReportRange(
        start.millisecondsSinceEpoch, end.millisecondsSinceEpoch, label);
  }
}

final reportRangeProvider =
    StateProvider<ReportRange>((ref) => ReportRange.today());

final _summaryProvider = StreamProvider<SalesSummary>((ref) {
  final range = ref.watch(reportRangeProvider);
  return ref
      .watch(reportingServiceProvider)
      .watchSalesSummary(range.fromMs, range.toMs);
});

final _topProductsProvider = StreamProvider<List<ProductSales>>((ref) {
  final range = ref.watch(reportRangeProvider);
  return ref
      .watch(reportingServiceProvider)
      .watchTopProducts(range.fromMs, range.toMs);
});

final _staffSalesProvider = StreamProvider<List<StaffSales>>((ref) {
  final range = ref.watch(reportRangeProvider);
  return ref
      .watch(reportingServiceProvider)
      .watchStaffSales(range.fromMs, range.toMs);
});

final _lowStockProvider = StreamProvider<List<LowStockItem>>(
    (ref) => ref.watch(reportingServiceProvider).watchLowStock());

final _stockValueProvider = StreamProvider<int>(
    (ref) => ref.watch(reportingServiceProvider).watchStockValueKobo());

/// One day of the sales-trend chart.
typedef _TrendDay = ({DateTime day, int revenueKobo});

/// Net sales per day for the trend chart: one bar per day of the selected
/// range (the last 7 days when the range is Today). Each day is the same
/// [ReportingService.watchSalesSummary] figure as the headline tile; it
/// recomputes whenever the headline summary changes.
final _trendProvider = FutureProvider<List<_TrendDay>>((ref) async {
  final range = ref.watch(reportRangeProvider);
  ref.watch(_summaryProvider);
  final reports = ref.watch(reportingServiceProvider);
  final end = DateTime.fromMillisecondsSinceEpoch(range.toMs);
  final span =
      ((range.toMs - range.fromMs) / Duration.millisecondsPerDay).round();
  final n = span <= 1 ? 7 : span;
  final days = [
    for (var i = 0; i < n; i++)
      DateTime(end.year, end.month, end.day - n + i),
  ];
  final sums = await Future.wait([
    for (final d in days)
      reports
          .watchSalesSummary(d.millisecondsSinceEpoch,
              DateTime(d.year, d.month, d.day + 1).millisecondsSinceEpoch)
          .first,
  ]);
  return [
    for (final (i, d) in days.indexed) (day: d, revenueKobo: sums[i].revenueKobo),
  ];
});

const double _maxContentWidth = double.infinity;
const double _wideBreakpoint = 840;

/// Reports dashboard (needs View Reports): net sales, top products, low
/// stock, per-staff sales; CSV export needs Export Reports.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _exportCsv(BuildContext context, WidgetRef ref, String kind) async {
    final range = ref.read(reportRangeProvider);
    final reports = ref.read(reportingServiceProvider);
    final csv = switch (kind) {
      'stock' => await reports.stockCsv(),
      'staff' => await reports.staffCsv(range.fromMs, range.toMs),
      _ => await reports.salesCsv(range.fromMs, range.toMs),
    };
    final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
    if (!context.mounted) return;
    await exportFile(context,
        bytes: Uint8List.fromList(utf8.encode(csv)),
        fileName: 'stockmesh-$kind-$stamp.csv',
        mimeType: 'text/csv',
        subject: 'StockMesh $kind export (${range.label})');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final currency = ref.watch(currencyProvider);
    final range = ref.watch(reportRangeProvider);
    final summaryAsync = ref.watch(_summaryProvider);
    final summary = summaryAsync.valueOrNull ?? SalesSummary.empty;
    final topProducts = ref.watch(_topProductsProvider).valueOrNull ?? const [];
    final staffSales = ref.watch(_staffSalesProvider).valueOrNull ?? const [];
    final lowStock = ref.watch(_lowStockProvider).valueOrNull ?? const [];
    final stockValue = ref.watch(_stockValueProvider).valueOrNull;
    final trend = ref.watch(_trendProvider).valueOrNull;
    final canView = ref.watch(canProvider(Permission.viewReports));
    final canExport = ref.watch(canProvider(Permission.exportReports));
    final canSell = ref.watch(canProvider(Permission.makeSales));
    if (!canView) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Reports are not enabled for you',
          message: 'Ask the Owner or an Admin for the View Reports access.',
        ),
      );
    }

    final noSales = summaryAsync.hasValue &&
        summary.receiptCount == 0 &&
        summary.reversedKobo == 0 &&
        topProducts.isEmpty;
    String money(int v) => formatKobo(v, symbol: currency);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          if (canExport)
            PopupMenuButton<String>(
              icon: const Icon(Icons.ios_share_rounded),
              tooltip: 'Export CSV',
              onSelected: (k) => _exportCsv(context, ref, k),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'sales', child: Text('Sales (CSV)')),
                PopupMenuItem(value: 'staff', child: Text('Staff sales (CSV)')),
                PopupMenuItem(value: 'stock', child: Text('Current stock (CSV)')),
              ],
            ),
          const Padding(
            padding: EdgeInsets.only(right: Insets.lg),
            child: Center(child: SyncStatusPill()),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= _wideBreakpoint;
        final side = math.max(
            Insets.lg, (constraints.maxWidth - _maxContentWidth) / 2 + Insets.lg);
        const gap = SizedBox(width: Insets.lg, height: Insets.lg);

        Widget pair(Widget a, Widget b, {int flexA = 1, int flexB = 1}) => wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: flexA, child: a),
                gap,
                Expanded(flex: flexB, child: b),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [a, gap, b]);

        final breakdown = [
          if (summary.taxKobo > 0) 'Tax ${money(summary.taxKobo)}',
          if (summary.discountKobo > 0)
            'Discounts ${money(summary.discountKobo)}',
          if (summary.creditKobo > 0) 'On credit ${money(summary.creditKobo)}',
          if (summary.reversedKobo > 0)
            'Reversed ${money(summary.reversedKobo)}',
        ].join(' · ');

        final kpis = [
          _KpiTile(
            label: '${range.label.toUpperCase()} SALES',
            value: money(summary.revenueKobo),
            color: theme.colorScheme.primary,
            footer: breakdown.isEmpty ? null : breakdown,
          ),
          _KpiTile(
            label: 'ITEMS SOLD',
            value: formatQty(summary.unitsSold),
            color: theme.colorScheme.tertiary,
            trailing:
                '${formatQty(summary.receiptCount)} sale${summary.receiptCount == 1 ? '' : 's'}',
          ),
          _KpiTile(
            label: 'INVENTORY VALUE',
            value: stockValue == null ? '—' : money(stockValue),
            color: theme.colorScheme.onSurface,
            trailing: 'At cost',
          ),
        ];

        final lowStockCard = _LowStockCard(items: lowStock);

        return ListView(
          padding: EdgeInsets.fromLTRB(side, Insets.lg, side, Insets.xxxl),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final option in [
                    ReportRange.today(),
                    ReportRange.days(7, 'Last 7 days'),
                    ReportRange.days(30, 'Last 30 days'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: Insets.sm),
                      child: ChoiceChip(
                        label: Text(option.label),
                        selected: range.label == option.label,
                        onSelected: (_) => ref
                            .read(reportRangeProvider.notifier)
                            .state = option,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Insets.lg),
            if (noSales) ...[
              _NoSalesHero(
                rangeLabel: range.label,
                onStartSelling: canSell ? () => context.go('/sell') : null,
              ),
              if (lowStock.isNotEmpty) ...[
                const SizedBox(height: Insets.xxl),
                lowStockCard,
              ],
            ] else ...[
              if (wide)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, k) in kpis.indexed) ...[
                        if (i > 0) gap,
                        Expanded(child: k),
                      ],
                    ],
                  ),
                )
              else
                for (final (i, k) in kpis.indexed) ...[
                  if (i > 0) gap,
                  k,
                ],
              const SizedBox(height: Insets.xxl),
              pair(
                _TrendCard(trend: trend, rangeLabel: range.label, money: money),
                _StaffCard(staff: staffSales, money: money),
                flexA: 2,
              ),
              const SizedBox(height: Insets.xxl),
              pair(
                _TopProductsCard(products: topProducts, money: money),
                lowStockCard,
              ),
            ],
          ],
        );
      }),
    );
  }
}

/// Stitch "large numeric" KPI card.
class _KpiTile extends StatelessWidget {
  const _KpiTile({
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
            Text(label,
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
                            color: color == theme.colorScheme.onSurface
                                ? muted
                                : color,
                            fontWeight: FontWeight.w700,
                            fontFeatures: tabularFigures)),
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

/// White card with a title row, Stitch analytics-section style.
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.icon,
    this.accent,
    this.trailing,
    this.borderColor,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Color? accent;
  final Widget? trailing;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      shape: borderColor == null
          ? null
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Corners.xl),
              side: BorderSide(color: borderColor!, width: 2),
            ),
      child: Padding(
        padding: const EdgeInsets.all(Insets.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              if (icon != null) ...[
                Icon(icon, color: accent ?? theme.colorScheme.primary),
                const SizedBox(width: Insets.sm),
              ],
              Expanded(
                child: Text(title,
                    style: theme.textTheme.titleMedium!
                        .copyWith(color: accent)),
              ),
              ?trailing,
            ]),
            const SizedBox(height: Insets.xl),
            child,
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: Insets.md, vertical: Insets.xs),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text,
          style: theme.textTheme.labelSmall!
              .copyWith(color: theme.colorScheme.onPrimary)),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.trend,
    required this.rangeLabel,
    required this.money,
  });

  final List<_TrendDay>? trend;
  final String rangeLabel;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final days = trend;
    final dense = (days?.length ?? 0) > 12;
    final tipFmt = DateFormat('EEE d MMM');
    return _SectionCard(
      title: 'Sales trend',
      trailing: _Pill(days == null || days.length <= 7
          ? 'Last 7 days'
          : rangeLabel),
      child: days == null
          ? const SizedBox(
              height: 224,
              child: Center(child: CircularProgressIndicator()),
            )
          : TrendBarChart(bars: [
              for (final (i, d) in days.indexed)
                TrendBar(
                  label: dense
                      ? (i == days.length - 1 || (days.length - 1 - i) % 5 == 0
                          ? DateFormat('d').format(d.day)
                          : '')
                      : DateFormat('EEE').format(d.day),
                  value: d.revenueKobo,
                  tooltip: '${tipFmt.format(d.day)}: ${money(d.revenueKobo)}',
                  highlight: i == days.length - 1,
                ),
            ]),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({required this.staff, required this.money});

  final List<StaffSales> staff;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    final palette = [
      theme.colorScheme.primary,
      theme.colorScheme.tertiary,
      theme.colorScheme.secondary,
      tokens.warning,
      theme.colorScheme.outline,
    ];
    Color colorAt(int i) => palette[math.min(i, palette.length - 1)];
    final positive =
        staff.fold<int>(0, (a, s) => a + math.max(0, s.revenueKobo));
    final receipts = staff.fold<int>(0, (a, s) => a + s.receiptCount);

    return _SectionCard(
      title: 'Sales by staff',
      child: staff.isEmpty
          ? const _NoData(message: 'No staff sales in this period.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: DonutChart(
                    slices: [
                      for (final (i, s) in staff.indexed)
                        DonutSlice(s.revenueKobo.toDouble(), colorAt(i)),
                    ],
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Sales',
                            style: theme.textTheme.labelSmall!.copyWith(
                                fontWeight: FontWeight.w700)),
                        Text(formatQty(receipts),
                            style: theme.textTheme.titleMedium!
                                .copyWith(fontFeatures: tabularFigures)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Insets.xl),
                for (final (i, s) in staff.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Insets.xs),
                    child: Row(children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: colorAt(i), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: Insets.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium),
                            Text(
                                '${formatQty(s.receiptCount)} sale${s.receiptCount == 1 ? '' : 's'}',
                                style: theme.textTheme.bodySmall!.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: tabularFigures)),
                          ],
                        ),
                      ),
                      const SizedBox(width: Insets.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(money(s.revenueKobo),
                              style: theme.textTheme.titleSmall!
                                  .copyWith(fontFeatures: tabularFigures)),
                          if (positive > 0)
                            Text(
                                '${(math.max(0, s.revenueKobo) * 100 / positive).round()}%',
                                style: theme.textTheme.bodySmall!.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: tabularFigures)),
                        ],
                      ),
                    ]),
                  ),
              ],
            ),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard({required this.products, required this.money});

  final List<ProductSales> products;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = products.isEmpty ? 0 : products.first.revenueKobo;
    return _SectionCard(
      title: 'Top performing products',
      icon: Icons.rocket_launch_outlined,
      child: products.isEmpty
          ? const _NoData(message: 'No sales in this period yet.')
          : Column(
              children: [
                for (final (index, item) in products.indexed) ...[
                  if (index > 0) const SizedBox(height: Insets.md),
                  Container(
                    padding: const EdgeInsets.all(Insets.md),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(Corners.md),
                    ),
                    child: Row(children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(Corners.md),
                        ),
                        child: Text('${index + 1}',
                            style: theme.textTheme.titleSmall),
                      ),
                      const SizedBox(width: Insets.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium!
                                        .copyWith(fontWeight: FontWeight.w600)),
                              ),
                              const SizedBox(width: Insets.sm),
                              Text(money(item.revenueKobo),
                                  style: theme.textTheme.titleSmall!.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: tabularFigures)),
                            ]),
                            Text('${formatQty(item.unitsSold)} sold',
                                style: theme.textTheme.bodySmall!.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: tabularFigures)),
                            const SizedBox(height: Insets.xs),
                            ShareBar(
                              fraction:
                                  top <= 0 ? 0 : item.revenueKobo / top,
                              color: theme.colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ],
              ],
            ),
    );
  }
}

class _LowStockCard extends StatelessWidget {
  const _LowStockCard({required this.items});

  final List<LowStockItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    return _SectionCard(
      title: 'Low stock alerts',
      icon: Icons.warning_rounded,
      accent: tokens.warning,
      borderColor: tokens.warning.withValues(alpha: 0.25),
      child: items.isEmpty
          ? const _NoData(message: 'Nothing is below its threshold.')
          : Column(
              children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) const SizedBox(height: Insets.md),
                  Material(
                    color: tokens.warningContainer.withValues(alpha: 0.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Corners.md),
                      side: BorderSide(color: tokens.warningContainer),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => context.go('/products/${item.productId}'),
                      child: Padding(
                        padding: const EdgeInsets.all(Insets.md),
                        child: Row(children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(Corners.md),
                            ),
                            child: Icon(Icons.inventory_2_outlined,
                                color: tokens.warning),
                          ),
                          const SizedBox(width: Insets.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium!
                                        .copyWith(fontWeight: FontWeight.w600)),
                                Text('${formatQty(item.quantity)} left',
                                    style: theme.textTheme.bodySmall!.copyWith(
                                        color: tokens.warning,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: tabularFigures)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: theme.colorScheme.onSurfaceVariant),
                        ]),
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// Stitch "No sales data" empty state for a range with no sales.
class _NoSalesHero extends StatelessWidget {
  const _NoSalesHero({required this.rangeLabel, required this.onStartSelling});

  final String rangeLabel;
  final VoidCallback? onStartSelling;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final when = switch (rangeLabel) {
      'Today' => 'today',
      _ => 'in the ${rangeLabel.toLowerCase()}',
    };

    Widget badge(IconData icon, Color color) => Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(Corners.xl),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
            boxShadow: [
              BoxShadow(
                color: scheme.shadow.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: color, size: 28),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              SizedBox(
                width: 260,
                height: 240,
                child: Stack(
                  children: [
                    Positioned(
                      left: 20,
                      top: 16,
                      right: 20,
                      bottom: 16,
                      child: Container(
                        padding: const EdgeInsets.all(Insets.xl),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(Corners.xxl),
                          border: Border.all(
                              color: scheme.outlineVariant.withValues(alpha: 0.4)),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.shadow.withValues(alpha: 0.06),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: CustomPaint(
                          painter: DashedRRectPainter(
                              color: scheme.tertiary.withValues(alpha: 0.4)),
                          child: Container(
                            decoration: BoxDecoration(
                              color: scheme.tertiary.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(Corners.xl),
                            ),
                            child: Icon(Icons.receipt_long_outlined,
                                size: 72,
                                color: scheme.tertiary.withValues(alpha: 0.6)),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                        right: 0,
                        top: 0,
                        child: badge(Icons.insights_rounded, scheme.tertiary)),
                    Positioned(
                        left: 0,
                        bottom: 32,
                        child: badge(Icons.payments_outlined, scheme.secondary)),
                  ],
                ),
              ),
              const SizedBox(height: Insets.xxl),
              Text('No sales recorded $when',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium),
              const SizedBox(height: Insets.md),
              Text(
                'Once you start selling products, your revenue and trends '
                'will appear here in real-time.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge!
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              if (onStartSelling != null) ...[
                const SizedBox(height: Insets.xxl),
                FilledButton(
                  onPressed: onStartSelling,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.point_of_sale_rounded),
                      SizedBox(width: Insets.sm),
                      Text('Start selling'),
                      SizedBox(width: Insets.sm),
                      Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.lg),
      child: Text(
        message,
        style: theme.textTheme.bodyMedium!
            .copyWith(color: theme.colorScheme.onSurfaceVariant),
        textAlign: TextAlign.center,
      ),
    );
  }
}
