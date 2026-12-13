import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/models/staff_role.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_kit.dart';
import '../widgets/common.dart';
import '../widgets/location_fields.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';

/// Stores / warehouses (SRS §2.4.10). The selling point created at
/// registration can be edited but never deleted.
class StoresScreen extends ConsumerWidget {
  const StoresScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stores = (ref.watch(storesProvider).valueOrNull ?? const <Store>[])
        .where((s) => s.isActive)
        .toList();
    final canCreate = ref.watch(canProvider(Permission.createStore));
    final canEdit = ref.watch(canProvider(Permission.editStore));
    void open([Store? s]) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StoreForm(all: stores, existing: s)));

    return Scaffold(
      appBar: AppBar(title: const Text('Stores')),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: open,
              icon: const Icon(Icons.add_business_outlined),
              label: const Text('Add store'))
          : null,
      body: SettingsBody(bottomPadding: 96, children: [
        SettingsGroup(title: 'Stores & warehouses', children: [
          for (final s in stores)
            SettingsTile(
              icon: s.isSellingPoint ? Icons.storefront : Icons.warehouse_outlined,
              title: s.name,
              subtitle: [
                if (s.isSellingPoint) 'Selling point',
                if ((s.city ?? '').isNotEmpty) s.city!,
                if ((s.phone ?? '').isNotEmpty) s.phone!,
              ].join(' · '),
              onTap: canEdit ? () => open(s) : null,
            ),
        ]),
      ]),
    );
  }
}

class StoreForm extends ConsumerStatefulWidget {
  const StoreForm({super.key, required this.all, this.existing});

  final List<Store> all;
  final Store? existing;

  @override
  ConsumerState<StoreForm> createState() => _StoreFormState();
}

class _StoreFormState extends ConsumerState<StoreForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _address = TextEditingController(text: widget.existing?.address);
  late LocationValue _loc = LocationValue(
      country: widget.existing?.country,
      state: widget.existing?.state,
      city: widget.existing?.city);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final e = widget.existing;
    final row = Store(
      id: e?.id ?? newRefId(),
      name: _name.text.trim(),
      phone: _phone.text.trim().isEmpty ? null : Validators.normalizePhone(_phone.text),
      address: _address.text.trim().isEmpty ? null : _address.text.trim(),
      country: _loc.country,
      state: _loc.state,
      city: _loc.city,
      isSellingPoint: e?.isSellingPoint ?? false,
      isActive: true,
      refVersion: e?.refVersion ?? 0,
      updatedAt: 0,
    );
    final ok = await saveRef(context, ref,
        entity: RefEntityName.store,
        id: row.id,
        data: row.toJson(),
        success: e == null ? 'Store added' : 'Store updated');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final s = widget.existing!;
    if (await ref.read(databaseProvider).projectionDao.storeHasStock(s.id)) {
      if (mounted) {
        showSnack(context,
            'Transfer or clear the remaining stock in ${s.name} before deleting it.',
            error: true);
      }
      return;
    }
    if (!mounted) return;
    final ok = await confirmAction(context,
        title: 'Delete ${s.name}?',
        message: 'Staff assigned only to this store will need another store.');
    if (!ok || !mounted) return;
    final done = await saveRef(context, ref,
        entity: RefEntityName.store,
        id: s.id,
        data: s.toJson()..['isActive'] = false,
        success: 'Store deleted');
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.existing;
    final canDelete = e != null &&
        !e.isSellingPoint &&
        ref.watch(canProvider(Permission.deleteStore));
    return Scaffold(
      appBar: AppBar(
        title: Text(e == null ? 'Add store' : 'Edit store'),
        actions: [
          if (canDelete)
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _key,
        child: SettingsBody(
          children: [
            if (e?.isSellingPoint ?? false) ...[
              const SettingsNotice(
                icon: Icons.storefront,
                message: 'This is your selling point: sales come out of this store. It cannot be deleted.',
              ),
              const SizedBox(height: Insets.xxl),
            ],
            SettingsFormSection(title: 'Store details', children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Store name *'),
                validator: (v) {
                  final err = Validators.text(v, label: 'Store name', max: 60);
                  if (err != null) return err;
                  final clash = widget.all.any((s) =>
                      s.id != e?.id && s.name.toLowerCase() == v!.trim().toLowerCase());
                  return clash ? 'A store with this name exists.' : null;
                },
              ),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone number'),
                validator: (v) => Validators.phone(v, required: false),
              ),
            ]),
            SettingsFormSection(title: 'Location', children: [
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Address'),
                validator: (v) => Validators.address(v, required: false),
              ),
              LocationFields(value: _loc, onChanged: (v) => setState(() => _loc = v)),
            ]),
            PrimaryButton(label: 'Save', busy: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
