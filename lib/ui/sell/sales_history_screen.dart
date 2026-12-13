import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../domain/models/event_type.dart';
import '../../domain/receipt.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import '../../theme/app_theme.dart';
import '../widgets/product_picker.dart';
import 'receipt_screen.dart';
import 'sell_widgets.dart';

final _headersProvider = StreamProvider.autoDispose
    .family<List<StockEvent>, String>(
      (ref, type) =>
          ref.watch(databaseProvider).eventsDao.watchHeaders(type, limit: 500),
    );

/// Recent sales (or purchases), newest first, searchable by party or item.
class SalesHistoryScreen extends ConsumerStatefulWidget {
  const SalesHistoryScreen({super.key, required this.purchases});

  final bool purchases;

  @override
  ConsumerState<SalesHistoryScreen> createState() => _SalesHistoryState();
}

class _SalesHistoryState extends ConsumerState<SalesHistoryScreen> {
  String _query = '';
  static final _fmt = DateFormat('d MMM, h:mm a');

  @override
  Widget build(BuildContext context) {
    final type = widget.purchases
        ? StockEventType.purchaseReceipt.wire
        : StockEventType.saleReceipt.wire;
    final rows = ref.watch(_headersProvider(type));
    final reversed = ref.watch(reversedIdsProvider).valueOrNull ?? const {};
    final parties = ref.watch(partiesByIdProvider).valueOrNull ?? const {};
    final currency = ref.watch(currencyProvider);
    final base = widget.purchases ? '/stock' : '/sell';

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.purchases ? 'Purchases' : 'Sales history'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Insets.lg,
              Insets.sm,
              Insets.lg,
              Insets.md,
            ),
            child: Capped(
              maxWidth: double.infinity,
              child: PickerSearchField(
                hint: widget.purchases
                    ? 'Search supplier or item'
                    : 'Search customer or item',
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
              ),
            ),
          ),
          Expanded(
            child: rows.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (list) {
                final items =
                    [
                      for (final h in list)
                        (h, ReceiptPayload.decode(h.payload)),
                    ].where((e) {
                      if (_query.isEmpty) return true;
                      final p = e.$2;
                      final party =
                          parties[e.$1.partyId]?.name.toLowerCase() ?? '';
                      return party.contains(_query) ||
                          (p?.lines.any(
                                (l) => l.name.toLowerCase().contains(_query),
                              ) ??
                              false);
                    }).toList();
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: widget.purchases
                        ? 'No purchases yet'
                        : 'No sales yet',
                  );
                }
                if (items.isEmpty) return NoResults(_query);
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    Insets.lg,
                    0,
                    Insets.lg,
                    Insets.lg,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Insets.sm),
                  itemBuilder: (context, i) {
                    final (h, p) = items[i];
                    final isReversed = reversed.contains(h.receiptId);
                    final party = parties[h.partyId]?.name;
                    final count =
                        p?.lines.fold(0, (a, l) => a + l.quantity) ?? 0;
                    return Capped(
                      maxWidth: double.infinity,
                      child: Material(
                        color: scheme.surfaceContainerLowest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(Corners.lg),
                          side: BorderSide(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () =>
                              context.push('$base/receipt/${h.receiptId}'),
                          child: Padding(
                            padding: const EdgeInsets.all(Insets.lg),
                            child: Row(
                              children: [
                                Container(
                                  width: Insets.touchTarget,
                                  height: Insets.touchTarget,
                                  decoration: BoxDecoration(
                                    color: isReversed
                                        ? scheme.errorContainer
                                        : scheme.surfaceContainer,
                                    borderRadius: BorderRadius.circular(
                                      Corners.md,
                                    ),
                                  ),
                                  child: Icon(
                                    isReversed
                                        ? Icons.undo_rounded
                                        : (widget.purchases
                                              ? Icons.inventory_2_outlined
                                              : Icons.receipt_long_outlined),
                                    color: isReversed
                                        ? scheme.onErrorContainer
                                        : scheme.primary,
                                  ),
                                ),
                                const SizedBox(width: Insets.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        party ??
                                            (widget.purchases
                                                ? 'No supplier'
                                                : 'Walk-in customer'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyLarge!
                                            .copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      Text(
                                        '${_fmt.format(DateTime.fromMillisecondsSinceEpoch(h.createdAt))} · $count item${count == 1 ? '' : 's'}',
                                        style: theme.textTheme.labelSmall!
                                            .copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontFeatures: tabularFigures,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: Insets.md),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      formatKobo(
                                        p?.totals.total ?? 0,
                                        symbol: currency,
                                      ),
                                      style: theme.textTheme.titleSmall!
                                          .copyWith(
                                            color: isReversed
                                                ? scheme.onSurfaceVariant
                                                : scheme.primary,
                                            fontFeatures: tabularFigures,
                                            decoration: isReversed
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                    ),
                                    if (isReversed)
                                      MetaLabel(
                                        'Reversed',
                                        color: scheme.error,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
