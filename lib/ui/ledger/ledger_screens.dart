import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../domain/models/business_settings.dart';
import '../../domain/models/event_type.dart';
import '../../domain/models/staff_role.dart';
import '../../domain/receipt.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import 'ledger_widgets.dart';

final _balancesProvider = StreamProvider.autoDispose<Map<String, int>>(
    (ref) => ref.watch(databaseProvider).eventsDao.watchPartyBalances());

final _partyEventsProvider = StreamProvider.autoDispose
    .family<List<StockEvent>, String>(
        (ref, id) => ref.watch(databaseProvider).eventsDao.watchForParty(id));

/// Debtors (customers who owe us) or Creditors (suppliers we owe).
class LedgerScreen extends ConsumerStatefulWidget {
  const LedgerScreen({super.key, required this.customers});

  final bool customers;

  @override
  ConsumerState<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends ConsumerState<LedgerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final balances = ref.watch(_balancesProvider).valueOrNull ?? const {};
    final parties = ref.watch(partiesByIdProvider).valueOrNull ?? const {};
    final currency = ref.watch(currencyProvider);
    final kind = widget.customers ? 'CUSTOMER' : 'SUPPLIER';
    final rows = [
      for (final e in balances.entries)
        if (e.value > 0 && parties[e.key]?.kind == kind) (parties[e.key]!, e.value)
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final shown = rows
        .where((r) => r.$1.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    final total = rows.fold(0, (a, r) => a + r.$2);

    final theme = Theme.of(context);
    final accent =
        widget.customers ? theme.colorScheme.primary : theme.colorScheme.error;
    final noun = widget.customers ? 'customer' : 'supplier';

    return Scaffold(
      appBar: AppBar(title: Text(widget.customers ? 'Debtors' : 'Creditors')),
      body: CappedWidth(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Insets.lg, Insets.lg, Insets.lg, Insets.sm),
            child: BalanceHeroCard(
              label: widget.customers ? 'Owed to you' : 'You owe',
              value: formatKobo(total, symbol: currency),
              color: accent,
              trailing:
                  '${formatQty(rows.length)} $noun${rows.length == 1 ? '' : 's'}',
            ),
          ),
          SearchField(onChanged: (v) => setState(() => _query = v.trim())),
          Expanded(
            child: rows.isEmpty
                ? EmptyState(
                    icon: Icons.account_balance_wallet_outlined,
                    title: widget.customers ? 'No one owes you' : 'You owe no suppliers',
                    message: widget.customers
                        ? 'Credit and part-payment sales to customers show here.'
                        : 'Credit and part-payment purchases show here.')
                : shown.isEmpty
                    ? NoResults(_query)
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                            Insets.lg, Insets.sm, Insets.lg, Insets.xxl),
                        children: [
                          RowsCard(children: [
                            for (final (p, bal) in shown)
                              ListTile(
                                leading: PartyAvatar(name: p.name, color: accent),
                                title: Text(p.name,
                                    style: theme.textTheme.bodyLarge!
                                        .copyWith(fontWeight: FontWeight.w600)),
                                subtitle: p.phone == null ? null : Text(p.phone!),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(formatKobo(bal, symbol: currency),
                                        style: theme.textTheme.titleSmall!.copyWith(
                                            color: accent,
                                            fontFeatures: tabularFigures)),
                                    const SizedBox(width: Insets.xs),
                                    Icon(Icons.chevron_right_rounded,
                                        color: theme.colorScheme.onSurfaceVariant),
                                  ],
                                ),
                                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                    builder: (_) => PartyLedgerScreen(
                                        party: p, customers: widget.customers))),
                              ),
                          ]),
                        ],
                      ),
          ),
        ]),
      ),
    );
  }
}

/// One party: balance, history, and Record Receipt / Record Payment.
class PartyLedgerScreen extends ConsumerWidget {
  const PartyLedgerScreen({super.key, required this.party, required this.customers});

  final Party party;
  final bool customers;

  Future<void> _record(BuildContext context, WidgetRef ref, int balance) async {
    final result = await showModalBottomSheet<(int, PaymentType, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaymentSheet(balance: balance, customers: customers),
    );
    if (result == null || !context.mounted) return;
    final staff = ref.read(sessionProvider);
    final boot = ref.read(bootstrapProvider).valueOrNull;
    if (staff == null || boot == null) return;
    final r = await ref.read(salesServiceProvider).recordPartyPayment(
          isCustomer: customers,
          partyId: party.id,
          amount: result.$1,
          method: result.$2,
          note: result.$3.isEmpty ? null : result.$3,
          deviceId: boot.deviceId ?? 'unknown',
          staffRef: staff.staffRef,
        );
    if (context.mounted) {
      reportResult(context, r,
          success: customers ? 'Receipt recorded' : 'Payment recorded');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final events = ref.watch(_partyEventsProvider(party.id)).valueOrNull ?? const [];
    final currency = ref.watch(currencyProvider);
    final balance = events.fold(0, (a, e) => a + (e.amount ?? 0));
    final canRecord = ref.watch(canProvider(
        customers ? Permission.recordReceipt : Permission.recordPayment));
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    String m(int v) => formatKobo(v, symbol: currency);

    String describe(StockEvent e) {
      final type = StockEventType.fromWire(e.eventType);
      return switch (type) {
        StockEventType.saleReceipt => 'Sale on credit',
        StockEventType.purchaseReceipt => 'Purchase on credit',
        StockEventType.saleReversal => 'Sale reversed',
        StockEventType.purchaseReversal => 'Purchase reversed',
        StockEventType.debtorReceipt =>
          'Payment received (${PaymentPayload.decode(e.payload)?.method.label ?? ''})',
        StockEventType.creditorPayment =>
          'Payment made (${PaymentPayload.decode(e.payload)?.method.label ?? ''})',
        _ => e.eventType,
      };
    }

    IconData iconFor(StockEvent e) =>
        switch (StockEventType.fromWire(e.eventType)) {
          StockEventType.saleReceipt ||
          StockEventType.purchaseReceipt =>
            Icons.receipt_long_outlined,
          StockEventType.saleReversal ||
          StockEventType.purchaseReversal =>
            Icons.undo_rounded,
          StockEventType.debtorReceipt ||
          StockEventType.creditorPayment =>
            Icons.payments_outlined,
          _ => Icons.swap_horiz_rounded,
        };

    final accent = customers ? theme.colorScheme.primary : theme.colorScheme.error;
    final history = events.where((e) => (e.amount ?? 0) != 0).toList();

    final balanceColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Insets.xl),
            child: Row(children: [
              PartyAvatar(name: party.name, color: accent, size: 48),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(party.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium),
                    Text(
                      [customers ? 'Customer' : 'Supplier', party.phone]
                          .whereType<String>()
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      style: theme.textTheme.bodySmall!
                          .copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: Insets.lg),
        BalanceHeroCard(
          label: customers ? 'Owes you' : 'You owe',
          value: m(balance < 0 ? 0 : balance),
          color: accent,
          footer: balance < 0
              ? (customers
                  ? 'In credit by ${m(-balance)}'
                  : 'Supplier owes you ${m(-balance)}')
              : null,
        ),
        if (canRecord && balance > 0) ...[
          const SizedBox(height: Insets.lg),
          PrimaryButton(
            label: customers ? 'Record receipt' : 'Record payment',
            icon: Icons.payments_outlined,
            onPressed: () => _record(context, ref, balance),
          ),
        ],
      ],
    );

    final historyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Insets.md),
          child: Text('History', style: theme.textTheme.titleMedium),
        ),
        if (history.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Insets.xl),
              child: Text('No credit activity yet.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium!
                      .copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
          )
        else
          RowsCard(children: [
            for (final e in history)
              Builder(builder: (context) {
                final tap = e.eventType == StockEventType.saleReceipt.wire ||
                        e.eventType == StockEventType.purchaseReceipt.wire
                    ? () => context.push(
                        '${customers ? '/sell' : '/stock'}/receipt/${e.receiptId}')
                    : null;
                final down = e.amount! < 0;
                return ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(Corners.md),
                    ),
                    child: Icon(iconFor(e),
                        color: down
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant),
                  ),
                  title: Text(describe(e),
                      style: theme.textTheme.bodyMedium!
                          .copyWith(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      fmt.format(DateTime.fromMillisecondsSinceEpoch(e.createdAt)),
                      style: theme.textTheme.bodySmall!
                          .copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${e.amount! > 0 ? '+' : '−'}${m(e.amount!.abs())}',
                        style: theme.textTheme.titleSmall!.copyWith(
                            color: down
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                            fontFeatures: tabularFigures),
                      ),
                      if (tap != null) ...[
                        const SizedBox(width: Insets.xs),
                        Icon(Icons.chevron_right_rounded,
                            color: theme.colorScheme.onSurfaceVariant),
                      ],
                    ],
                  ),
                  onTap: tap,
                );
              }),
          ]),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: Text(party.name)),
      body: LayoutBuilder(builder: (context, c) {
        final side = cappedSidePadding(c.maxWidth);
        final wide = c.maxWidth >= 840;
        return ListView(
          padding: EdgeInsets.fromLTRB(side, Insets.lg, side, Insets.xxl),
          children: [
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 2, child: balanceColumn),
                const SizedBox(width: Insets.xxl),
                Expanded(flex: 3, child: historyColumn),
              ])
            else ...[
              balanceColumn,
              const SizedBox(height: Insets.xxl),
              historyColumn,
            ],
          ],
        );
      }),
    );
  }
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.balance, required this.customers});

  final int balance;
  final bool customers;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  PaymentType _method = PaymentType.cash;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amount = parseToKobo(_amount.text) ?? 0;
    final valid = amount > 0 && amount <= widget.balance;
    return Padding(
      padding: EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg,
          MediaQuery.viewInsetsOf(context).bottom + Insets.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.customers ? 'Record receipt' : 'Record payment',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: Insets.xs),
          Text('Outstanding: ${formatKobo(widget.balance)}',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontFeatures: tabularFigures)),
          const SizedBox(height: Insets.lg),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount',
              errorText: amount > widget.balance
                  ? 'More than the outstanding balance'
                  : null,
              suffixIcon: TextButton(
                onPressed: () => setState(() =>
                    _amount.text = (widget.balance / 100).toStringAsFixed(2)),
                child: const Text('Full'),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Insets.md),
          SegmentedButton<PaymentType>(
            segments: [
              for (final t in PaymentType.tenders)
                ButtonSegment(value: t, label: Text(t.label)),
            ],
            selected: {_method},
            onSelectionChanged: (s) => setState(() => _method = s.first),
          ),
          const SizedBox(height: Insets.md),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          const SizedBox(height: Insets.lg),
          PrimaryButton(
            label: 'Save',
            onPressed: valid
                ? () => Navigator.pop(context, (amount, _method, _note.text.trim()))
                : null,
          ),
        ],
      ),
    );
  }
}
