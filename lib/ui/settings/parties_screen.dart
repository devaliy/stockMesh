import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/empty_state.dart';
import '../ledger/ledger_widgets.dart';
import '../widgets/location_fields.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';

enum PartyKind {
  customer('CUSTOMER', 'Customer', 'Customers'),
  supplier('SUPPLIER', 'Supplier', 'Suppliers');

  const PartyKind(this.wire, this.label, this.plural);
  final String wire;
  final String label;
  final String plural;
}

final _partiesProvider = StreamProvider.autoDispose.family<List<Party>, String>(
    (ref, kind) => ref
        .watch(databaseProvider)
        .referenceDao
        .watchParties(kind)
        .map((all) => all.where((p) => p.isActive).toList()));

/// Customers or suppliers: list, search, add (manually or from the phone's
/// contacts), edit, delete.
class PartiesScreen extends ConsumerStatefulWidget {
  const PartiesScreen({super.key, required this.kind});

  final PartyKind kind;

  @override
  ConsumerState<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends ConsumerState<PartiesScreen> {
  String _query = '';

  Future<void> _open(List<Party> all, {Party? existing, Party? draft}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PartyForm(
          kind: widget.kind, all: all, existing: existing, draft: draft),
    ));
  }

  Future<void> _fromContacts(List<Party> all) async {
    Contact? c;
    try {
      final granted = await FlutterContacts.permissions.request(PermissionType.read);
      c = await FlutterContacts.native.showPicker(
        properties: granted == PermissionStatus.granted ||
                granted == PermissionStatus.limited
            ? {ContactProperty.phone, ContactProperty.email}
            : null,
      );
    } catch (_) {
      if (mounted) {
        showSnack(context, 'Could not open contacts on this phone.', error: true);
      }
      return;
    }
    if (c == null || !mounted) return;
    await _open(all,
        draft: Party(
          id: '',
          kind: widget.kind.wire,
          name: c.displayName ?? '',
          phone: c.phones.isEmpty ? null : Validators.normalizePhone(c.phones.first.number),
          email: c.emails.isEmpty ? null : c.emails.first.address,
          isActive: true,
          refVersion: 0,
          updatedAt: 0,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(_partiesProvider(widget.kind.wire)).valueOrNull ??
        const <Party>[];
    final q = _query.toLowerCase();
    final shown = all
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            (p.phone ?? '').contains(q) ||
            (p.email ?? '').toLowerCase().contains(q))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.kind.plural),
        actions: [
          if (AppPlatform.hasContacts)
          IconButton(
            tooltip: 'Add from contacts',
            icon: const Icon(Icons.contacts_outlined),
            onPressed: () => _fromContacts(all),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(all),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: Text('Add ${widget.kind.label.toLowerCase()}'),
      ),
      body: CappedWidth(
        child: Column(children: [
          SearchField(
              hint: 'Search name, phone or email',
              onChanged: (v) => setState(() => _query = v.trim())),
          Expanded(
            child: all.isEmpty
                ? EmptyState(
                    icon: Icons.people_outline,
                    title: 'No ${widget.kind.plural.toLowerCase()} yet',
                    message: 'Add one, or import from your contacts.')
                : shown.isEmpty
                    ? NoResults(_query)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                            Insets.lg, Insets.sm, Insets.lg, 96),
                        itemCount: shown.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: Insets.sm),
                        itemBuilder: (context, i) {
                          final p = shown[i];
                          final theme = Theme.of(context);
                          final contact = [p.phone, p.email]
                              .whereType<String>()
                              .where((s) => s.isNotEmpty)
                              .join(' · ');
                          return Card(
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: PartyAvatar(
                                name: p.name,
                                color: widget.kind == PartyKind.customer
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.secondary,
                              ),
                              title: Text(p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyLarge!
                                      .copyWith(fontWeight: FontWeight.w600)),
                              subtitle: Text(contact,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall!.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant)),
                              trailing: Icon(Icons.chevron_right_rounded,
                                  color: theme.colorScheme.onSurfaceVariant),
                              onTap: () => _open(all, existing: p),
                            ),
                          );
                        },
                      ),
          ),
        ]),
      ),
    );
  }
}

class PartyForm extends ConsumerStatefulWidget {
  const PartyForm({
    super.key,
    required this.kind,
    required this.all,
    this.existing,
    this.draft,
  });

  final PartyKind kind;
  final List<Party> all;
  final Party? existing;
  final Party? draft;

  @override
  ConsumerState<PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends ConsumerState<PartyForm> {
  final _key = GlobalKey<FormState>();
  late final Party? _seed = widget.existing ?? widget.draft;
  late final _name = TextEditingController(text: _seed?.name);
  late final _phone = TextEditingController(text: _seed?.phone);
  late final _email = TextEditingController(text: _seed?.email);
  late final _address = TextEditingController(text: _seed?.address);
  late LocationValue _location = LocationValue(
      country: _seed?.country, state: _seed?.state, city: _seed?.city);
  late bool _more = (_seed?.address ?? _seed?.country ?? '').isNotEmpty;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _nullIfEmpty(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final phone = _phone.text.trim().isEmpty
        ? null
        : Validators.normalizePhone(_phone.text);
    final id = widget.existing?.id ?? newRefId();
    final clash = widget.all.where((p) =>
        p.id != id &&
        (p.name.toLowerCase() == _name.text.trim().toLowerCase() ||
            (phone != null && p.phone == phone)));
    if (clash.isNotEmpty) {
      showSnack(context,
          '${clash.first.name} already has this name or phone number.',
          error: true);
      return;
    }
    setState(() => _saving = true);
    final row = Party(
      id: id,
      kind: widget.kind.wire,
      name: _name.text.trim(),
      phone: phone,
      email: _nullIfEmpty(_email.text)?.toLowerCase(),
      address: _more ? _nullIfEmpty(_address.text) : widget.existing?.address,
      country: _more ? _location.country : widget.existing?.country,
      state: _more ? _location.state : widget.existing?.state,
      city: _more ? _location.city : widget.existing?.city,
      isActive: true,
      refVersion: widget.existing?.refVersion ?? 0,
      updatedAt: 0,
    );
    final ok = await saveRef(context, ref,
        entity: RefEntityName.party,
        id: id,
        data: row.toJson(),
        success: widget.existing == null
            ? '${widget.kind.label} added'
            : '${widget.kind.label} updated');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final p = widget.existing!;
    final balance = await ref.read(databaseProvider).eventsDao.partyBalance(p.id);
    if (!mounted) return;
    if (balance != 0) {
      showSnack(context,
          '${p.name} still has an outstanding balance. Settle it before deleting.',
          error: true);
      return;
    }
    final ok = await confirmAction(context,
        title: 'Delete ${p.name}?',
        message: 'Past receipts keep their name.');
    if (!ok || !mounted) return;
    final done = await saveRef(context, ref,
        entity: RefEntityName.party,
        id: p.id,
        data: p.toJson()..['isActive'] = false,
        success: '${widget.kind.label} deleted');
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing
            ? 'Edit ${widget.kind.label.toLowerCase()}'
            : 'Add ${widget.kind.label.toLowerCase()}'),
        actions: [
          if (editing)
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final theme = Theme.of(context);
        final side = cappedSidePadding(c.maxWidth);
        Widget group(String title, IconData icon, List<Widget> fields) => Card(
              child: Padding(
                padding: const EdgeInsets.all(Insets.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Icon(icon, size: 20, color: theme.colorScheme.primary),
                      const SizedBox(width: Insets.sm),
                      Text(title, style: theme.textTheme.titleSmall),
                    ]),
                    const SizedBox(height: Insets.lg),
                    ...fields,
                  ],
                ),
              ),
            );
        return Form(
          key: _key,
          child: ListView(
            padding: EdgeInsets.fromLTRB(side, Insets.lg, side, Insets.xxl),
            children: [
              group('${widget.kind.label} details', Icons.badge_outlined, [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name *'),
                  validator: (v) => Validators.text(v, label: 'Name', max: 80),
                ),
                const SizedBox(height: Insets.md),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Phone number', hintText: '+234 801 234 5678'),
                  validator: (v) => Validators.phone(v, required: false),
                ),
                const SizedBox(height: Insets.md),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: (v) => Validators.email(v, required: false),
                ),
                if (!_more) ...[
                  const SizedBox(height: Insets.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _more = true),
                      icon: const Icon(Icons.add),
                      label: const Text('Add more details'),
                    ),
                  ),
                ],
              ]),
              if (_more) ...[
                const SizedBox(height: Insets.lg),
                group('Address', Icons.place_outlined, [
                  TextFormField(
                    controller: _address,
                    decoration: const InputDecoration(labelText: 'Address'),
                    validator: (v) => Validators.address(v, required: false),
                  ),
                  const SizedBox(height: Insets.md),
                  LocationFields(
                    value: _location,
                    onChanged: (v) => setState(() => _location = v),
                  ),
                ]),
              ],
              const SizedBox(height: Insets.xxl),
              PrimaryButton(label: 'Save', busy: _saving, onPressed: _save),
            ],
          ),
        );
      }),
    );
  }
}
