import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../account/account_api.dart';
import '../../core/ids.dart';
import '../../data/providers.dart';
import '../../security/pin_hasher.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/logo_picker.dart';
import '../widgets/validators.dart';
import 'onboarding_chrome.dart';
import 'pending_registration.dart';

/// Registration form (SRS §2.1). Fields validate as you type / leave them;
/// Sign Up stays disabled until everything is valid, the PINs match and the
/// terms are accepted (FR-REG-03/04). Submitting needs internet, only to
/// email the verification code (FR-REG-05).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _business = TextEditingController();
  final _store = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _terms = false;
  String? _logo;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _first,
      _last,
      _business,
      _store,
      _email,
      _phone,
      _pin,
      _confirm,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _allValid =>
      Validators.personName(_first.text, label: 'First name') == null &&
      Validators.personName(_last.text, label: 'Last name') == null &&
      Validators.text(_business.text, label: 'Business name') == null &&
      Validators.text(_store.text, label: 'Store name') == null &&
      Validators.email(_email.text) == null &&
      Validators.phone(_phone.text) == null &&
      Validators.pin(_pin.text) == null &&
      _pin.text == _confirm.text &&
      _terms;

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false) || !_allValid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await ref.read(connectivityProvider).hasInternet()) {
        setState(
          () => _error =
              'An internet connection is required to verify your email. Please connect and try again.',
        );
        return;
      }
      final deviceId = newId();
      final email = _email.text.trim().toLowerCase();
      final ticket = await ref
          .read(accountApiProvider)
          .startRegistration(
            RegistrationRequest(
              firstName: _first.text.trim(),
              lastName: _last.text.trim(),
              businessName: _business.text.trim(),
              storeName: _store.text.trim(),
              email: email,
              phone: Validators.normalizePhone(_phone.text),
              deviceId: deviceId,
            ),
          );
      await PendingRegistration(
        deviceId: deviceId,
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        businessName: _business.text.trim(),
        storeName: _store.text.trim(),
        email: email,
        phone: Validators.normalizePhone(_phone.text),
        pinHash: PinHasher.hash(_pin.text),
        ticket: ticket,
        logoBase64: _logo,
      ).save(ref.read(databaseProvider));
      if (mounted) context.push('/onboarding/register/otp');
    } on AccountApiException catch (e) {
      // Form data is preserved on every failure.
      setState(() => _error = describeAccountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    void touch(String _) => setState(() {});
    final nameRow = [
      LabeledField(
        label: 'First name *',
        child: TextFormField(
          controller: _first,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g. Ada',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
          validator: (v) => Validators.personName(v, label: 'First name'),
          onChanged: touch,
        ),
      ),
      LabeledField(
        label: 'Last name *',
        child: TextFormField(
          controller: _last,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Obi'),
          validator: (v) => Validators.personName(v, label: 'Last name'),
          onChanged: touch,
        ),
      ),
    ];
    final pinRow = [
      LabeledField(
        label: 'Owner PIN *',
        child: SetupPinField(
          controller: _pin,
          validator: Validators.pin,
          onChanged: touch,
        ),
      ),
      LabeledField(
        label: 'Confirm PIN *',
        child: SetupPinField(
          controller: _confirm,
          validator: (v) => v != _pin.text ? 'PINs do not match.' : null,
          onChanged: touch,
        ),
      ),
    ];

    return OnboardingScaffold(
      body: SetupCard(
        panelTitle: 'Your inventory journey starts here.',
        panelBody:
            'StockMesh manages your stock with offline-first reliability. '
            'This phone becomes the main phone (Hub) for your business.',
        child: SetupFormTheme(
          child: Form(
            key: _form,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SetupHeader(
                  title: 'Sign Up',
                  subtitle:
                      'Set up your business profile to begin tracking inventory.',
                ),
                _pair(nameRow),
                LabeledField(
                  label: 'Business name *',
                  child: TextFormField(
                    controller: _business,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Downtown Boutique',
                      prefixIcon: Icon(Icons.business_rounded),
                    ),
                    validator: (v) =>
                        Validators.text(v, label: 'Business name'),
                    onChanged: touch,
                  ),
                ),
                LabeledField(
                  label: 'Store name *',
                  child: TextFormField(
                    controller: _store,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Main shop',
                      prefixIcon: Icon(Icons.storefront_rounded),
                      helperText: 'This will serve as your sales point.',
                    ),
                    validator: (v) => Validators.text(v, label: 'Store name'),
                    onChanged: touch,
                  ),
                ),
                LabeledField(
                  label: 'Email address *',
                  child: TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      hintText: 'you@example.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: Validators.email,
                    onChanged: touch,
                  ),
                ),
                LabeledField(
                  label: 'Phone number *',
                  child: TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      hintText: '+234 801 234 5678',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: Validators.phone,
                    onChanged: touch,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: Insets.xl),
                  child: LogoPicker(
                    value: _logo,
                    onChanged: (v) => setState(() => _logo = v),
                  ),
                ),
                _pair(pinRow),
                CheckboxListTile(
                  value: _terms,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('I accept the Terms & Conditions'),
                  subtitle: _terms ? null : const Text('Required to sign up'),
                  onChanged: (v) => setState(() => _terms = v ?? false),
                ),
                if (_error != null) ...[
                  const SizedBox(height: Insets.md),
                  ErrorBanner(_error!),
                ],
                const SizedBox(height: Insets.xxl),
                PrimaryButton(
                  label: 'Sign Up',
                  busy: _busy,
                  onPressed: _allValid ? _submit : null,
                ),
                const SizedBox(height: Insets.xxl),
                const InfoRibbon(
                  text:
                      'Your business data is stored on this phone. Internet is '
                      'only needed to verify your email.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Two fields side by side when there is room, stacked on narrow phones.
  Widget _pair(List<Widget> fields) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 360
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: fields,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: fields[0]),
              const SizedBox(width: Insets.lg),
              Expanded(child: fields[1]),
            ],
          ),
  );
}
