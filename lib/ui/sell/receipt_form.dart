import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../core/result.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../domain/models/business_settings.dart';
import '../../domain/models/staff_role.dart';
import '../../domain/receipt.dart';
import '../../domain/sales_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/product_picker.dart';
import 'cart_controller.dart';
import 'sell_widgets.dart';

final _activeTaxesProvider = StreamProvider.autoDispose<List<Tax>>(
  (ref) => ref
      .watch(databaseProvider)
      .referenceDao
      .watchTaxes()
      .map((all) => all.where((t) => t.isActive).toList()),
);

final _partiesProvider = StreamProvider.autoDispose.family<List<Party>, String>(
  (ref, kind) => ref
      .watch(databaseProvider)
      .referenceDao
      .watchParties(kind)
      .map((all) => all.where((p) => p.isActive).toList()),
);

/// Review-and-pay screen shared by Checkout (sale) and Purchase.
class ReceiptForm extends ConsumerStatefulWidget {
  const ReceiptForm({super.key, required this.isSale, required this.storeId});

  final bool isSale;
  final String storeId;

  @override
  ConsumerState<ReceiptForm> createState() => _ReceiptFormState();
}

class _ReceiptFormState extends ConsumerState<ReceiptForm> {
  String? _partyId;
  final _discount = TextEditingController();
  final _splitCash = TextEditingController();
  final _splitCard = TextEditingController();
  final _partNow = TextEditingController();
  PaymentType? _payment;
  PaymentType _partMethod = PaymentType.cash;
  Set<String>? _taxIds; // null = all active taxes (first build)
  bool _saving = false;

  NotifierProvider<CartController, List<CartItem>> get _cart =>
      widget.isSale ? cartProvider : purchaseCartProvider;

  @override
  void dispose() {
    for (final c in [_discount, _splitCash, _splitCard, _partNow]) {
      c.dispose();
    }
    super.dispose();
  }

  int _kobo(TextEditingController c) => parseToKobo(c.text) ?? 0;

  Future<void> _editPrice(CartItem item) async {
    final currency = ref.read(currencyProvider);
    final ctl = TextEditingController(
      text: (item.unitPrice / 100).toStringAsFixed(2),
    );
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Price for ${item.product.name}'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(prefixText: '$currency '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, parseToKobo(ctl.text)),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (value != null && value >= 0) {
      ref.read(_cart.notifier).setPrice(item.product.id, value);
    }
  }

  PaymentChoice? _choice(int total) {
    switch (_payment) {
      case null:
        return null;
      case PaymentType.cash || PaymentType.card:
        return PaymentChoice.full(_payment!);
      case PaymentType.credit:
        return const PaymentChoice.credit();
      case PaymentType.split:
        return PaymentChoice.split([
          if (_kobo(_splitCash) > 0)
            Tender(PaymentType.cash, _kobo(_splitCash)),
          if (_kobo(_splitCard) > 0)
            Tender(PaymentType.card, _kobo(_splitCard)),
        ]);
      case PaymentType.part:
        return PaymentChoice.part(
          amountNow: _kobo(_partNow),
          method: _partMethod,
        );
    }
  }

  Future<void> _submit(List<(String, String, int)> taxRates, int total) async {
    final staff = ref.read(sessionProvider);
    final boot = ref.read(bootstrapProvider).valueOrNull;
    final choice = _choice(total);
    if (staff == null || boot == null) return;
    if (choice == null) {
      showSnack(context, 'Choose a payment type.', error: true);
      return;
    }
    setState(() => _saving = true);
    final sales = ref.read(salesServiceProvider);
    final lines = ref.read(_cart.notifier).toLines();
    final Result<String> r = widget.isSale
        ? await sales.recordSale(
            storeId: widget.storeId,
            lines: lines,
            discount: _kobo(_discount),
            taxRates: taxRates,
            payment: choice,
            customerId: _partyId,
            deviceId: boot.deviceId ?? 'unknown',
            staffRef: staff.staffRef,
          )
        : await sales.recordPurchase(
            storeId: widget.storeId,
            lines: lines,
            taxRates: taxRates,
            payment: choice,
            supplierId: _partyId,
            deviceId: boot.deviceId ?? 'unknown',
            staffRef: staff.staffRef,
          );
    if (!mounted) return;
    setState(() => _saving = false);
    r.when(
      ok: (id) {
        ref.read(_cart.notifier).clear();
        final base = widget.isSale ? '/sell' : '/stock';
        context.go('$base/receipt/$id');
      },
      err: (m) => showSnack(context, m, error: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = ref.watch(_cart);
    final currency = ref.watch(currencyProvider);
    final config =
        ref.watch(paymentTypesProvider).valueOrNull ??
        PaymentTypesConfig.defaults;
    final enabled = PaymentType.values
        .where(
          (p) => (widget.isSale ? config.sales : config.purchases).contains(p),
        )
        .toList();
    _payment ??= enabled.length == 1 ? enabled.first : null;
    if (_payment != null && !enabled.contains(_payment)) _payment = null;

    final taxes = ref.watch(_activeTaxesProvider).valueOrNull ?? const <Tax>[];
    final selectedTaxIds = _taxIds ?? {for (final t in taxes) t.id};
    final taxRates = [
      for (final t in taxes)
        if (selectedTaxIds.contains(t.id)) (t.id, t.name, t.rateBp),
    ];
    final parties =
        ref
            .watch(_partiesProvider(widget.isSale ? 'CUSTOMER' : 'SUPPLIER'))
            .valueOrNull ??
        const <Party>[];
    final canPrice =
        !widget.isSale || ref.watch(canProvider(Permission.editPrice));
    final canDiscount =
        widget.isSale && ref.watch(canProvider(Permission.editDiscount));

    final totals = ReceiptTotals.compute(
      lines: [for (final i in items) i.toLine()],
      discount: canDiscount ? _kobo(_discount) : 0,
      taxRates: taxRates,
    );
    String money(int v) => formatKobo(v, symbol: currency);
    final partyWord = widget.isSale ? 'Customer' : 'Supplier';

    if (items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.isSale ? 'Checkout' : 'Purchase')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(Insets.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.shopping_cart_outlined,
                  size: 44,
                  color: theme.colorScheme.outline,
                ),
                const SizedBox(height: Insets.md),
                Text(
                  'Nothing to pay for yet.',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final scheme = theme.colorScheme;
    final cartCtl = ref.read(_cart.notifier);

    InputDecoration moneyField(String label) =>
        InputDecoration(labelText: label, prefixText: '$currency ');

    final itemsCard = SellCard(
      title: 'Items',
      action: Text(
        '${formatQty(cartCount(items))} total',
        style: theme.textTheme.labelSmall!.copyWith(
          color: scheme.onSurfaceVariant,
          fontFeatures: tabularFigures,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        Insets.xl,
        Insets.xl,
        Insets.lg,
        Insets.md,
      ),
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(height: Insets.lg),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Insets.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.product.name,
                          style: theme.textTheme.bodyLarge!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        InkWell(
                          onTap: canPrice ? () => _editPrice(item) : null,
                          borderRadius: BorderRadius.circular(Corners.sm),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${money(item.unitPrice)} each',
                                  style: theme.textTheme.bodyMedium!.copyWith(
                                    color: canPrice
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                    fontFeatures: tabularFigures,
                                  ),
                                ),
                                if (canPrice) ...[
                                  const SizedBox(width: Insets.xs),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: scheme.primary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Text(
                          money(item.lineTotal),
                          style: theme.textTheme.titleSmall!.copyWith(
                            fontFeatures: tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Insets.sm),
                  QtyStepper(
                    quantity: item.quantity,
                    onIncrement: () => cartCtl.changeQty(item.product.id, 1),
                    onDecrement: () => item.quantity <= 1
                        ? cartCtl.remove(item.product.id)
                        : cartCtl.changeQty(item.product.id, -1),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    final detailsCard = SellCard(
      title: widget.isSale ? 'Customer & discount' : 'Supplier',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String?>(
            initialValue: _partyId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: '$partyWord (optional)',
              prefixIcon: Icon(
                widget.isSale
                    ? Icons.person_outline_rounded
                    : Icons.local_shipping_outlined,
              ),
            ),
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(widget.isSale ? 'Walk-in customer' : 'No supplier'),
              ),
              for (final p in parties)
                DropdownMenuItem(value: p.id, child: Text(p.name)),
            ],
            onChanged: (v) => setState(() => _partyId = v),
          ),
          if (canDiscount) ...[
            const SizedBox(height: Insets.md),
            TextField(
              controller: _discount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: moneyField('Discount'),
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (taxes.isNotEmpty) ...[
            const SizedBox(height: Insets.lg),
            const MetaLabel('Taxes'),
            const SizedBox(height: Insets.sm),
            Wrap(
              spacing: Insets.sm,
              runSpacing: Insets.sm,
              children: [
                for (final t in taxes)
                  FilterChip(
                    label: Text(
                      '${t.name} ${(t.rateBp / 100).toStringAsFixed(t.rateBp % 100 == 0 ? 0 : 2)}%',
                    ),
                    selected: selectedTaxIds.contains(t.id),
                    onSelected: (on) => setState(() {
                      final next = {...selectedTaxIds};
                      on ? next.add(t.id) : next.remove(t.id);
                      _taxIds = next;
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    final paymentCard = SellCard(
      title: 'Payment',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 360 ? 2 : 1;
              final w = (box.maxWidth - Insets.sm * (cols - 1)) / cols;
              return Wrap(
                spacing: Insets.sm,
                runSpacing: Insets.sm,
                children: [
                  for (final p in enabled)
                    SizedBox(
                      width: w,
                      child: _PaymentTile(
                        type: p,
                        selected: _payment == p,
                        onTap: () => setState(() => _payment = p),
                      ),
                    ),
                ],
              );
            },
          ),
          if (_payment == PaymentType.split) ...[
            const SizedBox(height: Insets.lg),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _splitCash,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: moneyField('Cash'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: TextField(
                    controller: _splitCard,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: moneyField('Card'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Insets.sm),
            AmountRow(
              'Remaining',
              money(totals.total - _kobo(_splitCash) - _kobo(_splitCard)),
            ),
          ],
          if (_payment == PaymentType.part) ...[
            const SizedBox(height: Insets.lg),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _partNow,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: moneyField('Amount paid now'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: Insets.md),
                DropdownButton<PaymentType>(
                  value: _partMethod,
                  items: [
                    for (final m in PaymentType.tenders)
                      DropdownMenuItem(value: m, child: Text(m.label)),
                  ],
                  onChanged: (m) => setState(() => _partMethod = m!),
                ),
              ],
            ),
            const SizedBox(height: Insets.sm),
            AmountRow('Balance owed', money(totals.total - _kobo(_partNow))),
          ],
          if ((_payment == PaymentType.credit ||
                  _payment == PaymentType.part) &&
              _partyId == null)
            Padding(
              padding: const EdgeInsets.only(top: Insets.md),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: scheme.error,
                  ),
                  const SizedBox(width: Insets.sm),
                  Expanded(
                    child: Text(
                      'Choose a ${partyWord.toLowerCase()} for ${_payment!.label}.',
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final summaryCard = SellCard(
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AmountRow('Subtotal', money(totals.subtotal)),
          if (totals.discount > 0)
            AmountRow('Discount', '−${money(totals.discount)}'),
          for (final t in totals.taxes) AmountRow(t.name, money(t.amount)),
          const Divider(height: Insets.xl),
          AmountRow('Total', money(totals.total), emphasis: true),
        ],
      ),
    );

    final submit = ConfirmButton(
      label: widget.isSale ? 'Complete sale' : 'Record purchase',
      amount: money(totals.total),
      icon: widget.isSale
          ? Icons.point_of_sale_rounded
          : Icons.inventory_2_outlined,
      busy: _saving,
      onPressed: () => _submit(taxRates, totals.total),
    );

    const gap = SizedBox(height: Insets.lg);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSale ? 'Checkout' : 'Review purchase'),
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 900) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(Insets.lg),
                    children: [itemsCard],
                  ),
                ),
                SizedBox(
                  width: 440,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      0,
                      Insets.lg,
                      Insets.lg,
                      Insets.lg,
                    ),
                    children: [
                      detailsCard,
                      gap,
                      paymentCard,
                      gap,
                      summaryCard,
                      gap,
                      submit,
                    ],
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Insets.lg),
            children: [
              itemsCard,
              gap,
              detailsCard,
              gap,
              paymentCard,
              gap,
              summaryCard,
            ],
          );
        },
      ),
      bottomNavigationBar: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 900
            ? const SizedBox.shrink()
            : SellActionBar(child: submit),
      ),
    );
  }
}

/// Selectable payment-type tile (icon + label), replacing plain chips.
class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final PaymentType type;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (type) {
    PaymentType.cash => Icons.payments_outlined,
    PaymentType.card => Icons.credit_card_rounded,
    PaymentType.credit => Icons.account_balance_wallet_outlined,
    PaymentType.split => Icons.call_split_rounded,
    PaymentType.part => Icons.pie_chart_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.primary : scheme.onSurface;
    return Material(
      color: selected
          ? scheme.primary.withValues(alpha: 0.08)
          : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.lg),
        side: BorderSide(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.5),
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Insets.md,
              vertical: Insets.sm,
            ),
            child: Row(
              children: [
                Icon(_icon, color: fg),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Text(
                    type.label,
                    style: theme.textTheme.titleSmall!.copyWith(color: fg),
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 20,
                    color: scheme.primary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
