import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';

/// Active stores the signed-in user is assigned to (the Owner: all).
final myStoresProvider = Provider.autoDispose<List<Store>>((ref) {
  final access = ref.watch(accessProvider);
  final stores = ref.watch(storesProvider).valueOrNull ?? const <Store>[];
  return stores
      .where((s) => s.isActive && (access?.operatesAt(s.id) ?? false))
      .toList();
});

/// Store picker in the Stitch input style: soft filled field with a
/// storefront icon. Disabled (null [onChanged]) shows as locked.
class StoreDropdown extends StatelessWidget {
  const StoreDropdown({
    super.key,
    required this.stores,
    required this.value,
    required this.onChanged,
    this.label = 'Store',
  });

  final List<Store> stores;
  final String? value;
  final ValueChanged<String?>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locked = onChanged == null;
    return DropdownButtonFormField<String>(
      initialValue: stores.any((s) => s.id == value) ? value : null,
      isExpanded: true,
      borderRadius: BorderRadius.circular(Corners.lg),
      dropdownColor: scheme.surfaceContainerLowest,
      icon: Icon(locked ? Icons.lock_outline_rounded : Icons.expand_more_rounded,
          size: locked ? 18 : 24),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        prefixIcon: Icon(Icons.storefront_outlined, color: scheme.onSurfaceVariant),
      ),
      items: [
        for (final s in stores)
          DropdownMenuItem(
              value: s.id,
              child: Text(
                s.isSellingPoint ? '${s.name} (selling point)' : s.name,
                overflow: TextOverflow.ellipsis,
              )),
      ],
      onChanged: onChanged,
    );
  }
}
