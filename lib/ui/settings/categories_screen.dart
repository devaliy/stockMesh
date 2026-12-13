import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';
import '../../theme/app_theme.dart';
import '../products/product_widgets.dart';

final _categoriesProvider = StreamProvider.autoDispose<List<Category>>(
  (ref) => ref
      .watch(databaseProvider)
      .referenceDao
      .watchCategories()
      .map((all) => all.where((c) => c.isActive).toList()),
);

/// Product categories (Owner/Admin). Deleting one clears it from its
/// products (FR-CATEGORY-06).
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _query = '';

  Future<void> _edit(List<Category> all, [Category? existing]) async {
    final name = await promptText(
      context,
      title: existing == null ? 'Add category' : 'Edit category',
      label: 'Category name',
      initial: existing?.name,
      validator: (v) {
        final err = Validators.text(v, label: 'Category name', max: 50);
        if (err != null) return err;
        final clash = all.any(
          (c) =>
              c.id != existing?.id &&
              c.name.toLowerCase() == v!.trim().toLowerCase(),
        );
        return clash ? 'That category already exists.' : null;
      },
    );
    if (name == null || !mounted) return;
    final row = Category(
      id: existing?.id ?? newRefId(),
      name: name,
      isActive: true,
      refVersion: existing?.refVersion ?? 0,
      updatedAt: 0,
    );
    await saveRef(
      context,
      ref,
      entity: RefEntityName.category,
      id: row.id,
      data: row.toJson(),
      success: existing == null ? 'Category added' : 'Category updated',
    );
  }

  Future<void> _delete(Category c) async {
    final ok = await confirmAction(
      context,
      title: 'Delete ${c.name}?',
      message: 'Products in this category will become uncategorised.',
    );
    if (!ok || !mounted) return;
    await saveRef(
      context,
      ref,
      entity: RefEntityName.category,
      id: c.id,
      data: c.toJson()..['isActive'] = false,
      success: 'Category deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final all =
        ref.watch(_categoriesProvider).valueOrNull ?? const <Category>[];
    final shown = all
        .where((c) => c.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(all),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: ContentWidth(
        maxWidth: 720,
        child: Column(
          children: [
            SearchField(onChanged: (v) => setState(() => _query = v.trim())),
            Expanded(
              child: all.isEmpty
                  ? const EmptyState(
                      icon: Icons.category_outlined,
                      title: 'No categories yet',
                      message: 'Group products to find them faster.',
                    )
                  : shown.isEmpty
                  ? NoResults(_query)
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Insets.lg,
                        Insets.sm,
                        Insets.lg,
                        96,
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: Insets.md),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Text(
                                  'Product categories',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Text(
                                shown.length == 1
                                    ? '1 category'
                                    : '${shown.length} categories',
                                style: theme.textTheme.labelSmall!.copyWith(
                                  color: scheme.outline,
                                  fontFeatures: tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SurfaceCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final (i, c) in shown.indexed) ...[
                                if (i > 0) const Divider(),
                                ListTile(
                                  contentPadding: const EdgeInsets.only(
                                    left: Insets.lg,
                                    right: Insets.sm,
                                  ),
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainer,
                                      borderRadius: BorderRadius.circular(
                                        Corners.md,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.label_outline_rounded,
                                      size: 20,
                                      color: scheme.primary,
                                    ),
                                  ),
                                  title: Text(
                                    c.name,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                  onTap: () => _edit(all, c),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: 'Delete',
                                    onPressed: () => _delete(c),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
