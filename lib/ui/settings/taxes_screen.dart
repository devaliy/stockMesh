import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';
import 'settings_kit.dart';

final _taxesProvider = StreamProvider.autoDispose<List<Tax>>((ref) => ref
    .watch(databaseProvider)
    .referenceDao
    .watchTaxes()
    .map((all) => all.where((t) => t.isActive).toList()));

/// Taxes offered at checkout. Receipts snapshot the rate, so editing or
/// deleting a tax never changes past sales.
class TaxesScreen extends ConsumerWidget {
  const TaxesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, List<Tax> all,
      [Tax? existing]) async {
    final result = await showDialog<(String, int)>(
      context: context,
      builder: (_) => _TaxDialog(all: all, existing: existing),
    );
    if (result == null || !context.mounted) return;
    final row = Tax(
      id: existing?.id ?? newRefId(),
      name: result.$1,
      rateBp: result.$2,
      isActive: true,
      refVersion: existing?.refVersion ?? 0,
      updatedAt: 0,
    );
    await saveRef(context, ref,
        entity: RefEntityName.tax,
        id: row.id,
        data: row.toJson(),
        success: existing == null ? 'Tax added' : 'Tax updated');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(_taxesProvider).valueOrNull ?? const <Tax>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Taxes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref, all),
        icon: const Icon(Icons.add),
        label: const Text('Add tax'),
      ),
      body: all.isEmpty
          ? const EmptyState(
              icon: Icons.percent_rounded,
              title: 'No taxes',
              message: 'Add VAT or other taxes to apply them at checkout.')
          : SettingsBody(bottomPadding: 96, children: [
              SettingsGroup(title: 'Taxes at checkout', children: [
                for (final t in all)
                  SettingsTile(
                    icon: Icons.percent_rounded,
                    title: t.name,
                    subtitleWidget: Text(
                      '${Validators.formatBp(t.rateBp)}%',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontFeatures: tabularFigures),
                    ),
                    onTap: () => _edit(context, ref, all, t),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete',
                      onPressed: () async {
                        final ok = await confirmAction(context,
                            title: 'Delete ${t.name}?',
                            message: 'Past receipts keep the tax they were charged.');
                        if (!ok || !context.mounted) return;
                        await saveRef(context, ref,
                            entity: RefEntityName.tax,
                            id: t.id,
                            data: t.toJson()..['isActive'] = false,
                            success: 'Tax deleted');
                      },
                    ),
                  ),
              ]),
              SettingsNotice(
                icon: Icons.receipt_long_outlined,
                message: 'Receipts keep the rate they were charged, so editing '
                    'or deleting a tax never changes past sales.',
              ),
            ]),
    );
  }
}

class _TaxDialog extends StatefulWidget {
  const _TaxDialog({required this.all, this.existing});

  final List<Tax> all;
  final Tax? existing;

  @override
  State<_TaxDialog> createState() => _TaxDialogState();
}

class _TaxDialogState extends State<_TaxDialog> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _rate = TextEditingController(
      text: widget.existing == null ? '' : Validators.formatBp(widget.existing!.rateBp));

  @override
  void dispose() {
    _name.dispose();
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? 'Add tax' : 'Edit tax'),
        content: Form(
          key: _key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tax name'),
              validator: (v) {
                final err = Validators.text(v, label: 'Tax name', max: 30);
                if (err != null) return err;
                final clash = widget.all.any((t) =>
                    t.id != widget.existing?.id &&
                    t.name.toLowerCase() == v!.trim().toLowerCase());
                return clash ? 'A tax with this name exists.' : null;
              },
            ),
            const SizedBox(height: Insets.md),
            TextFormField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Rate', suffixText: '%'),
              validator: (v) {
                final bp = Validators.parsePercentBp(v ?? '');
                if (bp == null || bp == 0) {
                  return 'Enter a rate above 0 and up to 100, e.g. 7.5';
                }
                return null;
              },
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (!_key.currentState!.validate()) return;
              Navigator.pop(context,
                  (_name.text.trim(), Validators.parsePercentBp(_rate.text)!));
            },
            child: const Text('Save'),
          ),
        ],
      );
}
