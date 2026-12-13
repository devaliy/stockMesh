import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/auth_service.dart';
import '../../domain/models/staff_role.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';
import 'email_change_flow.dart';
import 'settings_kit.dart';

/// The signed-in user's own profile: Change PIN, Change Email.
class MyAccountScreen extends ConsumerWidget {
  const MyAccountScreen({super.key});

  Future<void> _changeEmail(BuildContext context, WidgetRef ref) async {
    final me = ref.read(sessionProvider)!;
    if (AuthService.isOwner(me)) return startOwnerEmailChange(context, ref);
    final email = await promptText(context,
        title: 'Change email',
        label: 'Email address',
        initial: me.email,
        keyboardType: TextInputType.emailAddress,
        validator: Validators.email);
    if (email == null || !context.mounted) return;
    await saveRef(context, ref,
        entity: RefEntityName.staff,
        id: me.staffRef,
        data: me.toJson()..['email'] = email.toLowerCase(),
        success: 'Email updated');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider);
    final stores = ref.watch(storesByIdProvider).valueOrNull ?? const {};
    final access = ref.watch(accessProvider);
    if (me == null) return const Scaffold();
    final role = StaffRole.fromWire(me.role);
    final storeNames = access!.isOwner
        ? 'All stores'
        : access.storeIds.map((id) => stores[id]?.name ?? '').where((s) => s.isNotEmpty).join(', ');

    return Scaffold(
      appBar: AppBar(title: const Text('My account')),
      body: SettingsBody(
        children: [
          SettingsCard(
            padding: const EdgeInsets.all(Insets.xl),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
                  child: Text(me.fullName[0].toUpperCase(),
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          color: Theme.of(context).colorScheme.onPrimaryContainer)),
                ),
                const SizedBox(width: Insets.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(me.fullName, style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(role.label,
                          style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.xxl),
          SettingsGroup(title: 'Profile', children: [
            SettingsTile(
                icon: Icons.email_outlined,
                title: 'Email',
                subtitle: me.email ?? 'Not set',
                trailing: access.can(Permission.changeEmail)
                    ? TextButton(
                        onPressed: () => _changeEmail(context, ref),
                        child: const Text('Change'))
                    : null),
            SettingsTile(
                icon: Icons.phone_outlined,
                title: 'Phone',
                subtitle: me.phone ?? 'Not set'),
            SettingsTile(
                icon: Icons.store_outlined,
                title: 'Stores',
                subtitle: storeNames.isEmpty ? 'None assigned' : storeNames),
          ]),
          SettingsGroup(title: 'Security', children: [
            if (access.can(Permission.changePin))
              SettingsTile(
                icon: Icons.lock_person_outlined,
                title: 'Change PIN',
                subtitle: 'Your 4-digit sign-in code',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const _ChangePinPage())),
              ),
          ]),
        ],
      ),
    );
  }
}

class _ChangePinPage extends ConsumerStatefulWidget {
  const _ChangePinPage();

  @override
  ConsumerState<_ChangePinPage> createState() => _ChangePinPageState();
}

class _ChangePinPageState extends ConsumerState<_ChangePinPage> {
  final _key = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _oldError;

  @override
  void dispose() {
    for (final c in [_old, _new, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _oldError = null);
    if (!_key.currentState!.validate()) return;
    final me = ref.read(sessionProvider);
    if (me == null) return;
    final auth = ref.read(authServiceProvider);
    setState(() => _saving = true);
    final err = await auth.verifyOldPin(me, _old.text);
    if (err != null) {
      if (mounted) setState(() {
        _saving = false;
        _oldError = err;
      });
      return;
    }
    final r = await auth.setPin(target: me, newPin: _new.text, actor: me);
    if (!mounted) return;
    setState(() => _saving = false);
    if (reportResult(context, r, success: 'PIN changed')) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Change PIN')),
        body: Form(
          key: _key,
          child: SettingsBody(
            children: [
              SettingsFormSection(title: 'Change PIN', children: [
                PinField(
                    controller: _old,
                    label: 'Current PIN',
                    validator: Validators.pin),
                if (_oldError != null)
                  Text(_oldError!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                PinField(controller: _new, label: 'New PIN', validator: Validators.pin),
                PinField(
                  controller: _confirm,
                  label: 'Confirm new PIN',
                  validator: (v) => v != _new.text ? 'PINs do not match.' : null,
                ),
              ]),
              PrimaryButton(label: 'Change PIN', busy: _saving, onPressed: _submit),
            ],
          ),
        ),
      );
}
