import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../domain/stock_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/product_picker.dart';
import 'stock_success.dart';
import 'stock_ui.dart';
import 'store_selector.dart';

/// Move stock from one store to another.
class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  String? _from;
  String? _to;
  final _lines = <String, (Product, int)>{};
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _bump(Product p, int stock, int delta) {
    final current = _lines[p.id]?.$2 ?? 0;
    final next = (current + delta).clamp(0, stock);
    setState(() {
      if (next == 0) {
        _lines.remove(p.id);
      } else {
        _lines[p.id] = (p, next);
      }
    });
    if (current + delta > stock) {
      showSnack(context, 'Only $stock of ${p.name} at this store.', error: true);
    }
  }

  Future<void> _submit() async {
    final staff = ref.read(sessionProvider);
    final boot = ref.read(bootstrapProvider).valueOrNull;
    if (staff == null || boot == null || _from == null || _to == null) return;
    setState(() => _saving = true);
    final r = await ref.read(stockServiceProvider).transfer(
          fromStoreId: _from!,
          toStoreId: _to!,
          lines: [for (final l in _lines.values) StockLine(l.$1.id, l.$2)],
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          deviceId: boot.deviceId ?? 'unknown',
          staffRef: staff.staffRef,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!reportResult(context, r)) return;
    final stores = {
      for (final s in ref.read(storesProvider).valueOrNull ?? const <Store>[])
        s.id: s.name
    };
    final fromName = stores[_from];
    final toName = stores[_to];
    await showStockSuccess(
      context,
      title: 'Stock transferred',
      receiptLabel: 'Transfer',
      receiptMeta: fromName == null || toName == null
          ? null
          : '$fromName → $toName',
      lines: [
        for (final l in _lines.values)
          StockSuccessLine(
            name: l.$1.name,
            delta: l.$2,
            unit: l.$1.unit,
            detail: toName == null ? null : 'Sent to $toName',
          ),
      ],
      primaryLabel: 'Back to Stock',
    );
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(myStoresProvider);
    final all = (ref.watch(storesProvider).valueOrNull ?? const <Store>[])
        .where((s) => s.isActive)
        .toList();
    _from ??= mine.isEmpty ? null : mine.first.id;
    final count = _lines.values.fold(0, (a, l) => a + l.$2);

    final fromField = StoreDropdown(
      label: 'From',
      stores: mine,
      value: _from,
      onChanged:
          _lines.isNotEmpty ? null : (v) => setState(() => _from = v),
    );
    final toField = StoreDropdown(
      label: 'To',
      stores: all.where((s) => s.id != _from).toList(),
      value: _to,
      onChanged: (v) => setState(() => _to = v),
    );
    final scheme = Theme.of(context).colorScheme;
    final arrow = Container(
      padding: const EdgeInsets.all(Insets.xs),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.arrow_forward_rounded, color: scheme.primary, size: 20),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Transfer stock')),
      body: StockBody(
        child: Column(children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
            child: StockPanel(
              padding: const EdgeInsets.all(Insets.lg),
              child: LayoutBuilder(
                builder: (context, c) => c.maxWidth < 520
                    ? Column(children: [
                        fromField,
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(vertical: Insets.sm),
                          child: RotatedBox(quarterTurns: 1, child: arrow),
                        ),
                        toField,
                      ])
                    : Row(children: [
                        Expanded(child: fromField),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: Insets.md),
                          child: arrow,
                        ),
                        Expanded(child: toField),
                      ]),
              ),
            ),
          ),
          if (all.length < 2)
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
              child: Row(children: [
                Icon(Icons.info_outline_rounded,
                    size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: Insets.sm),
                const Expanded(
                  child: Text(
                      'Add a second store (More → Stores) to transfer stock.'),
                ),
              ]),
            ),
          const SizedBox(height: Insets.sm),
          Expanded(
            child: ProductPicker(
              storeId: _from,
              bottomPadding: 160,
              onPick: (p) {},
              trailing: (p, stock) {
                final qty = _lines[p.id]?.$2 ?? 0;
                if (qty == 0) {
                  return IconButton.filledTonal(
                      onPressed: stock > 0 ? () => _bump(p, stock, 1) : null,
                      icon: const Icon(Icons.add_rounded));
                }
                return QtyStepper(
                    quantity: qty,
                    onIncrement: () => _bump(p, stock, 1),
                    onDecrement: () => _bump(p, stock, -1));
              },
            ),
          ),
        ]),
      ),
      bottomSheet: _lines.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Insets.lg),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                    controller: _note,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Note (optional)',
                      filled: true,
                      fillColor: scheme.surfaceContainerLow,
                      prefixIcon: const Icon(Icons.notes_rounded),
                    ),
                  ),
                  const SizedBox(height: Insets.md),
                  PrimaryButton(
                    label: _to == null
                        ? 'Choose where to send it'
                        : 'Transfer $count item${count == 1 ? '' : 's'}',
                    icon: _to == null ? null : Icons.swap_horiz_rounded,
                    busy: _saving,
                    onPressed: _to == null ? null : _submit,
                  ),
                ]),
              ),
            ),
    );
  }
}
