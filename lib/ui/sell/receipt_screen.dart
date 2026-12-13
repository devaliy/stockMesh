import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../domain/models/event_type.dart';
import '../../domain/models/staff_role.dart';
import '../../domain/receipt.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/file_export.dart';
import 'sell_widgets.dart';

final _receiptEventsProvider = StreamProvider.autoDispose
    .family<List<StockEvent>, String>(
      (ref, id) => ref.watch(databaseProvider).eventsDao.watchByReceipt(id),
    );

final reversedIdsProvider = StreamProvider.autoDispose<Set<String>>(
  (ref) => ref.watch(databaseProvider).eventsDao.watchReversedReceiptIds(),
);

final _dateFmt = DateFormat('d MMM yyyy, h:mm a');

/// A sale or purchase receipt: view, share as text, reverse.
/// (Receipt printing is out of scope per the SRS; sharing covers WhatsApp,
/// SMS and email.)
class ReceiptScreen extends ConsumerWidget {
  const ReceiptScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(_receiptEventsProvider(receiptId));
    return events.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (rows) {
        final header = rows.where(
          (e) =>
              e.eventType == StockEventType.saleReceipt.wire ||
              e.eventType == StockEventType.purchaseReceipt.wire,
        );
        final payload = header.isEmpty
            ? null
            : ReceiptPayload.decode(header.first.payload);
        if (header.isEmpty || payload == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Receipt')),
            body: const Center(child: Text('Receipt not found.')),
          );
        }
        return _ReceiptView(header: header.first, payload: payload);
      },
    );
  }
}

class _ReceiptView extends ConsumerWidget {
  const _ReceiptView({required this.header, required this.payload});

  final StockEvent header;
  final ReceiptPayload payload;

  bool get isSale => header.eventType == StockEventType.saleReceipt.wire;

  String _asText(
    String business,
    String currency,
    String? party,
    String? staff,
    bool reversed,
  ) {
    String m(int v) => formatKobo(v, symbol: currency);
    final b = StringBuffer()
      ..writeln(business)
      ..writeln(isSale ? 'SALES RECEIPT' : 'PURCHASE RECEIPT')
      ..writeln(
        _dateFmt.format(DateTime.fromMillisecondsSinceEpoch(header.createdAt)),
      )
      ..writeln(
        'No: ${header.receiptId!.substring(header.receiptId!.length - 8).toUpperCase()}',
      );
    if (party != null) b.writeln('${isSale ? 'Customer' : 'Supplier'}: $party');
    if (staff != null) b.writeln('Served by: $staff');
    b.writeln('------------------------');
    for (final l in payload.lines) {
      b.writeln(
        '${l.name}\n  ${l.quantity} x ${m(l.unitPrice)} = ${m(l.total)}',
      );
    }
    b
      ..writeln('------------------------')
      ..writeln('Subtotal: ${m(payload.totals.subtotal)}');
    if (payload.totals.discount > 0) {
      b.writeln('Discount: -${m(payload.totals.discount)}');
    }
    for (final t in payload.totals.taxes) {
      b.writeln('${t.name}: ${m(t.amount)}');
    }
    b.writeln('TOTAL: ${m(payload.totals.total)}');
    for (final t in payload.tenders) {
      b.writeln('Paid (${t.method.label}): ${m(t.amount)}');
    }
    if (payload.balance > 0) b.writeln('Balance due: ${m(payload.balance)}');
    if (reversed) b.writeln('*** REVERSED ***');
    b.writeln('\nThank you!');
    return b.toString();
  }

  Future<void> _reverse(BuildContext context, WidgetRef ref) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isSale ? 'Reverse this sale?' : 'Reverse this purchase?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isSale
                  ? 'The items go back into stock and any balance the customer owes for it is cancelled.'
                  : 'The items are taken back out of stock and any balance owed to the supplier for it is cancelled.',
            ),
            const SizedBox(height: Insets.md),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Reason'),
              maxLength: 120,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reverse'),
          ),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (ok != true || !context.mounted) return;
    if (text.isEmpty) {
      showSnack(context, 'Enter a reason for the reversal.', error: true);
      return;
    }
    final staff = ref.read(sessionProvider);
    final boot = ref.read(bootstrapProvider).valueOrNull;
    if (staff == null || boot == null) return;
    if (!isSale) {
      // Purchases can only be reversed while the stock is still there.
      for (final l in payload.lines) {
        final have = await ref
            .read(databaseProvider)
            .projectionDao
            .quantityOf(l.productId, payload.storeId);
        if (have < l.quantity) {
          if (context.mounted) {
            showSnack(
              context,
              'Only $have of ${l.name} left in stock; cannot reverse this purchase.',
              error: true,
            );
          }
          return;
        }
      }
    }
    final r = await ref
        .read(salesServiceProvider)
        .reverse(
          receiptId: header.receiptId!,
          reason: text,
          deviceId: boot.deviceId ?? 'unknown',
          staffRef: staff.staffRef,
        );
    if (context.mounted) reportResult(context, r, success: 'Reversed.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final currency = ref.watch(currencyProvider);
    final company = ref.watch(companyProvider).valueOrNull;
    final reversed = (ref.watch(reversedIdsProvider).valueOrNull ?? const {})
        .contains(header.receiptId);
    final party = header.partyId == null
        ? null
        : ref.watch(partiesByIdProvider).valueOrNull?[header.partyId]?.name;
    final staff = ref
        .watch(staffByRefProvider)
        .valueOrNull?[header.staffRef]
        ?.fullName;
    final stores = ref.watch(storesByIdProvider).valueOrNull ?? const {};
    final canReverse = ref.watch(
      canProvider(
        isSale ? Permission.reverseSales : Permission.reversePurchase,
      ),
    );
    String m(int v) => formatKobo(v, symbol: currency);

    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final receiptNo = header.receiptId!
        .substring(header.receiptId!.length - 8)
        .toUpperCase();
    final synced = header.hubSeq != null;

    Widget meta(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(isSale ? 'Sales receipt' : 'Purchase receipt'),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => shareText(
              context,
              _asText(
                company?.businessName ?? 'StockMesh',
                currency,
                party,
                staff,
                reversed,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Insets.lg),
        children: [
          Capped(
            maxWidth: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reversed) ...[
                  Container(
                    padding: const EdgeInsets.all(Insets.md),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(Corners.lg),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.undo_rounded,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: Insets.sm),
                        Expanded(
                          child: Text(
                            'This receipt has been reversed.',
                            style: theme.textTheme.bodyMedium!.copyWith(
                              color: scheme.onErrorContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Insets.md),
                ],
                SellCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header: business, receipt number, sync state.
                      Center(
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: reversed
                                ? scheme.errorContainer
                                : tokens.successContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            reversed
                                ? Icons.undo_rounded
                                : (isSale
                                      ? Icons.point_of_sale_rounded
                                      : Icons.inventory_2_outlined),
                            color: reversed
                                ? scheme.onErrorContainer
                                : tokens.onSuccessContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: Insets.md),
                      Text(
                        company?.businessName ?? '',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: Insets.xs),
                      Center(
                        child: MetaLabel(
                          '${isSale ? 'Sales' : 'Purchase'} receipt · No $receiptNo',
                        ),
                      ),
                      const SizedBox(height: Insets.sm),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Insets.sm,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: synced
                                ? tokens.successContainer
                                : tokens.offlineContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                synced
                                    ? Icons.cloud_done_outlined
                                    : Icons.cloud_upload_outlined,
                                size: 14,
                                color: synced
                                    ? tokens.onSuccessContainer
                                    : tokens.onOfflineContainer,
                              ),
                              const SizedBox(width: Insets.xs),
                              Text(
                                synced
                                    ? 'Synced'
                                    : 'Not yet synced to the main phone',
                                style: theme.textTheme.labelSmall!.copyWith(
                                  color: synced
                                      ? tokens.onSuccessContainer
                                      : tokens.onOfflineContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: Insets.xxxl),
                      meta(
                        Icons.schedule_rounded,
                        _dateFmt.format(
                          DateTime.fromMillisecondsSinceEpoch(header.createdAt),
                        ),
                      ),
                      meta(
                        Icons.storefront_outlined,
                        'Store: ${stores[payload.storeId]?.name ?? '—'}',
                      ),
                      if (party != null)
                        meta(
                          isSale
                              ? Icons.person_outline_rounded
                              : Icons.local_shipping_outlined,
                          '${isSale ? 'Customer' : 'Supplier'}: $party',
                        ),
                      if (staff != null)
                        meta(Icons.badge_outlined, 'By: $staff'),
                      const Divider(height: Insets.xxxl),
                      for (final l in payload.lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Insets.xs,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l.name,
                                      style: theme.textTheme.bodyLarge!
                                          .copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                    Text(
                                      '${l.quantity} × ${m(l.unitPrice)}',
                                      style: theme.textTheme.bodySmall!
                                          .copyWith(
                                            color: scheme.onSurfaceVariant,
                                            fontFeatures: tabularFigures,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: Insets.md),
                              Text(
                                m(l.total),
                                style: theme.textTheme.bodyLarge!.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: Insets.xxl),
                      AmountRow('Subtotal', m(payload.totals.subtotal)),
                      if (payload.totals.discount > 0)
                        AmountRow('Discount', '−${m(payload.totals.discount)}'),
                      for (final t in payload.totals.taxes)
                        AmountRow(t.name, m(t.amount)),
                      const SizedBox(height: Insets.xs),
                      AmountRow(
                        'Total',
                        m(payload.totals.total),
                        emphasis: true,
                        valueColor: reversed ? scheme.onSurfaceVariant : null,
                      ),
                      const Divider(height: Insets.xxl),
                      AmountRow('Payment', payload.paymentType.label),
                      for (final t in payload.tenders)
                        AmountRow('  ${t.method.label}', m(t.amount)),
                      if (payload.balance > 0)
                        AmountRow(
                          'Balance owed',
                          m(payload.balance),
                          valueColor: tokens.warning,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Insets.xxl),
                if (canReverse && !reversed)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(
                        color: scheme.error.withValues(alpha: 0.5),
                      ),
                      minimumSize: const Size.fromHeight(Insets.ctaHeight),
                    ),
                    icon: const Icon(Icons.undo_rounded),
                    label: Text(isSale ? 'Reverse sale' : 'Reverse purchase'),
                    onPressed: () => _reverse(context, ref),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
