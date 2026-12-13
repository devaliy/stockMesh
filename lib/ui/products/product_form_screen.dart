import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids.dart';
import '../../data/ref/ref_registry.dart';
import '../../core/money.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/ref_actions.dart';
import '../widgets/scanner_page.dart';
import 'product_widgets.dart';

final _categoriesProvider = StreamProvider.autoDispose<List<Category>>(
  (ref) => ref
      .watch(databaseProvider)
      .referenceDao
      .watchCategories()
      .map((all) => all.where((c) => c.isActive).toList()),
);

/// Add / edit product. Saved through the reference-data service, so it syncs
/// from whichever phone made the change.
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  final String? productId;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _sku = TextEditingController();
  final _barcode = TextEditingController();
  final _costPrice = TextEditingController();
  final _sellingPrice = TextEditingController();
  final _threshold = TextEditingController(text: '0');
  String _unit = 'pcs';
  String? _categoryId;
  Product? _existing;
  bool _loading = false;
  bool _loaded = false;

  static const _units = ['pcs', 'carton', 'kg', 'litre'];

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    final product = await ref
        .read(databaseProvider)
        .productsDao
        .getById(widget.productId!);
    if (product == null || !mounted) return;
    _name.text = product.name;
    _sku.text = product.sku ?? '';
    _barcode.text = product.barcode ?? '';
    _costPrice.text = product.costPrice == 0
        ? ''
        : formatKobo(product.costPrice, symbol: '');
    _sellingPrice.text = product.sellingPrice == 0
        ? ''
        : formatKobo(product.sellingPrice, symbol: '');
    _threshold.text = product.lowStockThreshold.toString();
    setState(() {
      _existing = product;
      _categoryId = product.categoryId;
      _unit = product.unit;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _barcode.dispose();
    _costPrice.dispose();
    _sellingPrice.dispose();
    _threshold.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final db = ref.read(databaseProvider);
    final id = widget.productId ?? newId();
    final name = _name.text.trim();
    final barcode = _barcode.text.trim();
    final sku = _sku.text.trim();

    // Uniqueness among active products (checked locally; the Hub keeps the
    // last write if two phones race offline).
    for (final other in await db.productsDao.getActive()) {
      if (other.id == id) continue;
      String? clash;
      if (other.name.toLowerCase() == name.toLowerCase()) {
        clash = 'A product named "$name" already exists.';
      } else if (barcode.isNotEmpty && other.barcode == barcode) {
        clash = 'That barcode belongs to ${other.name}.';
      } else if (sku.isNotEmpty && other.sku == sku) {
        clash = 'That SKU belongs to ${other.name}.';
      }
      if (clash != null) {
        if (mounted) showSnack(context, clash, error: true);
        return;
      }
    }

    setState(() => _loading = true);
    final row = Product(
      id: id,
      name: name,
      sku: sku.isEmpty ? null : sku,
      barcode: barcode.isEmpty ? null : barcode,
      unit: _unit,
      categoryId: _categoryId,
      costPrice: parseToKobo(_costPrice.text) ?? 0,
      sellingPrice: parseToKobo(_sellingPrice.text) ?? 0,
      lowStockThreshold: int.tryParse(_threshold.text.trim()) ?? 0,
      isActive: true,
      refVersion: _existing?.refVersion ?? 0,
      updatedAt: 0,
    );
    if (!mounted) return;
    final ok = await saveRef(
      context,
      ref,
      entity: RefEntityName.product,
      id: id,
      data: row.toJson(),
      success: _isEdit ? 'Product updated' : '$name added',
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) context.pop();
  }

  String? _priceValidator(String? v, {required bool required}) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return required ? 'Required' : null;
    if (parseToKobo(text) == null) return 'Enter a valid amount';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final currency = ref.watch(currencyProvider);
    final categories =
        ref.watch(_categoriesProvider).valueOrNull ?? const <Category>[];
    if (_isEdit && !_loaded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit product')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    const gap = SizedBox(height: Insets.lg);
    const hGap = SizedBox(width: Insets.lg);

    final category = DropdownButtonFormField<String?>(
      initialValue: categories.any((c) => c.id == _categoryId)
          ? _categoryId
          : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Category'),
      items: [
        const DropdownMenuItem(value: null, child: Text('No category')),
        for (final c in categories)
          DropdownMenuItem(
            value: c.id,
            child: Text(c.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => _categoryId = v),
    );
    final unit = DropdownButtonFormField<String>(
      initialValue: _unit,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Unit'),
      items: [
        for (final u in _units) DropdownMenuItem(value: u, child: Text(u)),
      ],
      onChanged: (v) => setState(() => _unit = v ?? 'pcs'),
    );

    final general = SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'General information',
            icon: Icons.label_outline_rounded,
          ),
          gap,
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Product name',
              hintText: 'e.g. Peak Milk 400g',
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _barcode,
                  decoration: const InputDecoration(
                    labelText: 'Barcode',
                    hintText: 'Scan or enter code',
                  ),
                ),
              ),
              const SizedBox(width: Insets.sm),
              Tooltip(
                message: 'Scan barcode',
                child: Material(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(Corners.lg),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Corners.lg),
                    onTap: () async {
                      final code = await ScannerPage.scan(context);
                      if (code != null) _barcode.text = code;
                    },
                    child: SizedBox.square(
                      dimension: Insets.ctaHeight,
                      child: Icon(
                        Icons.barcode_reader,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          gap,
          TextFormField(
            controller: _sku,
            decoration: const InputDecoration(labelText: 'SKU (optional)'),
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: category),
              hGap,
              Expanded(child: unit),
            ],
          ),
        ],
      ),
    );

    final pricing = SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'Pricing & inventory',
            icon: Icons.payments_outlined,
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _costPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontFeatures: tabularFigures),
                  decoration: InputDecoration(
                    labelText: 'Cost price ($currency)',
                    hintText: '0.00',
                  ),
                  validator: (v) => _priceValidator(v, required: false),
                ),
              ),
              hGap,
              Expanded(
                child: TextFormField(
                  controller: _sellingPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontFeatures: tabularFigures),
                  decoration: InputDecoration(
                    labelText: 'Selling price ($currency)',
                    hintText: '0.00',
                  ),
                  validator: (v) => _priceValidator(v, required: true),
                ),
              ),
            ],
          ),
          gap,
          TextFormField(
            controller: _threshold,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontFeatures: tabularFigures),
            decoration: InputDecoration(
              labelText: 'Low stock threshold',
              helperText: 'Warn when stock falls to this level (0 = off)',
              suffixIcon: Icon(
                Icons.warning_amber_rounded,
                color: StockMeshTokens.of(context).warning,
              ),
            ),
            validator: (v) {
              final n = int.tryParse(v?.trim() ?? '');
              if (n == null || n < 0) return 'Enter a whole number';
              return null;
            },
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit product' : 'Add product')),
      body: Form(
        key: _formKey,
        child: ContentWidth(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Insets.lg,
              Insets.sm,
              Insets.lg,
              Insets.xxl,
            ),
            children: [
              general,
              gap,
              pricing,
              const SizedBox(height: Insets.md),
              Text(
                'Product changes sync to every paired phone automatically.',
                style: theme.textTheme.bodySmall!.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Insets.lg,
                Insets.sm,
                Insets.lg,
                Insets.lg,
              ),
              child: FilledButton.icon(
                onPressed: _loading ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  _loading
                      ? 'Saving…'
                      : _isEdit
                      ? 'Save changes'
                      : 'Add product',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
