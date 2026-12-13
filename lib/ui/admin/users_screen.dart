import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/access_policy.dart';
import '../../domain/models/staff_role.dart';
import '../../security/pin_hasher.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_kit.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';

final _staffListProvider = StreamProvider.autoDispose<List<StaffData>>(
    (ref) => ref.watch(databaseProvider).staffDao.watchListed());

/// Manage Users (SRS §2.4.11): role, PIN, stores and access checklist.
class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(_staffListProvider).valueOrNull ?? const <StaffData>[];
    final canCreate = ref.watch(canProvider(Permission.createEmployee));
    final q = _query.toLowerCase();
    final shown = all
        .where((s) =>
            s.fullName.toLowerCase().contains(q) ||
            (s.email ?? '').toLowerCase().contains(q) ||
            (s.phone ?? '').contains(q))
        .toList();
    void open([StaffData? s]) => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => UserForm(existing: s)));

    return Scaffold(
      appBar: AppBar(title: const Text('Users')),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: open,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Add user'))
          : null,
      body: LayoutBuilder(builder: (context, constraints) {
        final side = settingsSidePadding(constraints.maxWidth);
        return Column(children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: side - Insets.lg),
            child: SearchField(onChanged: (v) => setState(() => _query = v.trim())),
          ),
          Expanded(
            child: shown.isEmpty
                ? (all.isEmpty
                    ? const EmptyState(icon: Icons.people_outline, title: 'No users')
                    : NoResults(_query))
                : SettingsBody(bottomPadding: 96, children: [
                    SettingsGroup(title: 'Staff', children: [
                      for (final s in shown)
                        SettingsTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                Theme.of(context).colorScheme.surfaceContainerHigh,
                            foregroundColor: Theme.of(context).colorScheme.primary,
                            child: Text(s.fullName[0].toUpperCase()),
                          ),
                          title: s.fullName,
                          subtitle:
                              '${StaffRole.fromWire(s.role).label}${s.isActive ? '' : ' · Inactive'}',
                          onTap: () => open(s),
                        ),
                    ]),
                  ]),
          ),
        ]);
      }),
    );
  }
}

class UserForm extends ConsumerStatefulWidget {
  const UserForm({super.key, this.existing});

  final StaffData? existing;

  @override
  ConsumerState<UserForm> createState() => _UserFormState();
}

class _UserFormState extends ConsumerState<UserForm> {
  final _key = GlobalKey<FormState>();
  late final StaffData? _e = widget.existing;
  late final _name = TextEditingController(text: _e?.fullName);
  late final _email = TextEditingController(text: _e?.email);
  late final _phone = TextEditingController(text: _e?.phone);
  late final _address = TextEditingController(text: _e?.address);
  final _pin = TextEditingController();
  final _pinConfirm = TextEditingController();
  late StaffRole _role =
      _e == null ? StaffRole.cashier : StaffRole.fromWire(_e.role);
  late Set<Permission> _perms = _e == null
      ? defaultPermissionsFor(StaffRole.cashier)
      : {...StaffAccess(_e).permissions};
  late Set<String> _stores = _e == null ? <String>{} : {...StaffAccess(_e).storeIds};
  late bool _active = _e?.isActive ?? true;
  bool _saving = false;

  bool get _isOwner => _e?.role == StaffRole.owner.wire;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _address, _pin, _pinConfirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    if (!_isOwner && _stores.isEmpty) {
      showSnack(context, 'Assign at least one store.', error: true);
      return;
    }
    final auth = ref.read(authServiceProvider);
    final pin = _pin.text;
    if (pin.isNotEmpty &&
        await auth.isPinTaken(pin, exceptStaffRef: _e?.staffRef)) {
      if (mounted) {
        showSnack(context, 'That PIN is already in use. Choose another.', error: true);
      }
      return;
    }
    final email = _email.text.trim().toLowerCase();
    if (email.isNotEmpty) {
      final clash = (await ref.read(databaseProvider).staffDao.getActive()).any(
          (s) => s.staffRef != _e?.staffRef && (s.email ?? '').toLowerCase() == email);
      if (clash) {
        if (mounted) showSnack(context, 'Another user has this email.', error: true);
        return;
      }
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final row = StaffData(
      staffRef: _e?.staffRef ?? newRefId(),
      fullName: _name.text.trim(),
      email: email.isEmpty ? null : email,
      phone: _phone.text.trim().isEmpty ? null : Validators.normalizePhone(_phone.text),
      address: _address.text.trim().isEmpty ? null : _address.text.trim(),
      role: _role.wire,
      pinHash: pin.isEmpty ? _e!.pinHash : PinHasher.hash(pin),
      permissions: _isOwner ? _e!.permissions : StaffAccess.encodePermissions(_perms),
      storeIds: _isOwner ? _e!.storeIds : StaffAccess.encodeList(_stores),
      isActive: _active,
      isDeleted: false,
      refVersion: _e?.refVersion ?? 0,
      updatedAt: 0,
    );
    final ok = await saveRef(context, ref,
        entity: RefEntityName.staff,
        id: row.staffRef,
        data: row.toJson(),
        success: _e == null ? 'User added' : 'User updated');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmAction(context,
        title: 'Delete ${_e!.fullName}?',
        message: 'They will no longer be able to log in. Their past sales keep their name.');
    if (!ok || !mounted) return;
    final done = await saveRef(context, ref,
        entity: RefEntityName.staff,
        id: _e.staffRef,
        data: _e.toJson()
          ..['isDeleted'] = true
          ..['isActive'] = false,
        success: 'User deleted');
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(accessProvider);
    final isSelf = _e != null && me?.staffRef == _e.staffRef;
    final stores = (ref.watch(storesProvider).valueOrNull ?? const <Store>[])
        .where((s) => s.isActive)
        .toList();
    final canEdit = _e == null
        ? (me?.can(Permission.createEmployee) ?? false)
        : (me?.can(Permission.editEmployee) ?? false) && !_isOwner && !isSelf;
    final canDelete = _e != null &&
        !_isOwner &&
        !isSelf &&
        (me?.can(Permission.deleteEmployee) ?? false);
    final roles = [
      if (me?.isOwner ?? false) StaffRole.admin,
      if (_role == StaffRole.admin && !(me?.isOwner ?? false)) StaffRole.admin,
      StaffRole.cashier,
      StaffRole.stockTaker,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_e == null ? 'Add user' : _e.fullName),
        actions: [
          if (canDelete)
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _key,
        child: SettingsBody(
          children: [
            if (_isOwner || isSelf) ...[
              const SettingsNotice(
                icon: Icons.info_outline_rounded,
                message: 'Change your own PIN and email in More → My account.',
              ),
              const SizedBox(height: Insets.xxl),
            ],
            SettingsFormSection(title: 'Profile', children: [
              TextFormField(
                controller: _name,
                enabled: canEdit,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name *'),
                validator: (v) => Validators.personName(v, label: 'Full name'),
              ),
              TextFormField(
                controller: _email,
                enabled: canEdit,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) => Validators.email(v, required: false),
              ),
              TextFormField(
                controller: _phone,
                enabled: canEdit,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone number'),
                validator: (v) => Validators.phone(v, required: false),
              ),
              TextFormField(
                controller: _address,
                enabled: canEdit,
                decoration: const InputDecoration(labelText: 'Address'),
                validator: (v) => Validators.address(v, required: false),
              ),
            ]),
            if (!_isOwner) ...[
              SettingsFormSection(title: 'Role & PIN', children: [
                DropdownButtonFormField<StaffRole>(
                  initialValue: roles.contains(_role) ? _role : null,
                  decoration: const InputDecoration(labelText: 'Role *'),
                  items: [
                    for (final r in roles) DropdownMenuItem(value: r, child: Text(r.label)),
                  ],
                  onChanged: canEdit
                      ? (r) => setState(() {
                            _role = r!;
                            _perms = defaultPermissionsFor(r);
                          })
                      : null,
                ),
                PinField(
                  controller: _pin,
                  enabled: canEdit,
                  label: _e == null ? 'PIN *' : 'New PIN (leave blank to keep)',
                  validator: (v) =>
                      (_e != null && (v ?? '').isEmpty) ? null : Validators.pin(v),
                ),
                PinField(
                  controller: _pinConfirm,
                  enabled: canEdit,
                  label: 'Confirm PIN',
                  validator: (v) => v != _pin.text ? 'PINs do not match.' : null,
                ),
              ]),
              SettingsGroup(title: 'Status', children: [
                SettingsSwitchTile(
                  icon: Icons.verified_user_outlined,
                  title: 'Active',
                  subtitle: 'Inactive users cannot log in',
                  value: _active,
                  onChanged: canEdit ? (v) => setState(() => _active = v) : null,
                ),
              ]),
              SettingsGroup(title: 'Stores', children: [
                for (final s in stores)
                  CheckboxListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                    secondary: SettingsIconTile(
                        s.isSellingPoint ? Icons.storefront : Icons.warehouse_outlined),
                    title: Text(s.name),
                    value: _stores.contains(s.id),
                    onChanged: canEdit
                        ? (on) => setState(() =>
                            on! ? _stores.add(s.id) : _stores.remove(s.id))
                        : null,
                  ),
              ]),
              SettingsGroup(title: 'Access', children: [
                for (final m in PermissionModule.values)
                  ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                    shape: const Border(),
                    collapsedShape: const Border(),
                    leading: const SettingsIconTile(Icons.shield_outlined),
                    title: Text(m.label),
                    subtitle: Text(
                      '${Permission.inModule(m).where(_perms.contains).length} of ${Permission.inModule(m).length}',
                      style: const TextStyle(fontFeatures: tabularFigures),
                    ),
                    children: [
                      for (final p in Permission.inModule(m))
                        CheckboxListTile(
                          dense: true,
                          title: Text(p.label),
                          value: _perms.contains(p),
                          onChanged: canEdit &&
                                  // Only the Owner may hand out Change Email.
                                  (p != Permission.changeEmail || (me?.isOwner ?? false))
                              ? (on) => setState(() => on! ? _perms.add(p) : _perms.remove(p))
                              : null,
                        ),
                    ],
                  ),
              ]),
            ],
            if (canEdit) PrimaryButton(label: 'Save', busy: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
