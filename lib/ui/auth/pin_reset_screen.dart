import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../account/account_api.dart';
import '../../account/mock_account_api.dart';
import '../../data/db/daos/app_state_dao.dart';
import '../../data/providers.dart';
import '../../domain/models/business_settings.dart';
import '../../theme/app_theme.dart';
import '../onboarding/onboarding_chrome.dart';
import '../widgets/common.dart';
import '../widgets/otp_view.dart';
import '../widgets/validators.dart';

/// Owner PIN reset via email OTP (SRS §2.3).
///
/// Security note: whether the new PIN equals the current one is checked
/// only AFTER the OTP is verified. Checking it beforehand (as the SRS
/// orders it) would let anyone at the device find the Owner's PIN by trying
/// "new" PINs until told "choose a different PIN".
class PinResetScreen extends ConsumerStatefulWidget {
  const PinResetScreen({super.key});

  @override
  ConsumerState<PinResetScreen> createState() => _PinResetScreenState();
}

class _PinResetScreenState extends ConsumerState<PinResetScreen> {
  final _email = TextEditingController();
  final _newPin = TextEditingController();
  final _confirm = TextEditingController();
  OtpTicket? _ticket;
  bool _verified = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_resume);
  }

  @override
  void dispose() {
    _email.dispose();
    _newPin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _resume() async {
    final raw = await ref
        .read(databaseProvider)
        .appStateDao
        .get(StateKeys.pendingPinReset);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final t = OtpTicket.fromJson(j['ticket'] as Map<String, dynamic>);
      if (DateTime.now().isBefore(t.expiresAt) && mounted) {
        setState(() {
          _email.text = j['email'] as String;
          _ticket = t;
        });
        return;
      }
    } catch (_) {}
    await _clearPending();
  }

  Future<void> _savePending(OtpTicket t) => ref
      .read(databaseProvider)
      .appStateDao
      .set(
        StateKeys.pendingPinReset,
        jsonEncode({'email': _email.text.trim(), 'ticket': t.toJson()}),
      );

  Future<void> _clearPending() =>
      ref.read(databaseProvider).appStateDao.remove(StateKeys.pendingPinReset);

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await ref.read(connectivityProvider).hasInternet()) {
        setState(
          () => _error =
              'An internet connection is required to reset your PIN. Please connect and try again.',
        );
        return;
      }
      final db = ref.read(databaseProvider);
      final company = CompanyInfo.fromJson(
        await db.referenceDao.setting(SettingKeys.company),
      );
      final email = _email.text.trim().toLowerCase();
      if (email != company.email.toLowerCase()) {
        setState(() => _error = "We couldn't find an account with that email.");
        return;
      }
      final account = await db.referenceDao.setting(SettingKeys.account);
      final ticket = await ref
          .read(accountApiProvider)
          .startPinReset(
            accountId: (account?['accountId'] as String?) ?? '',
            email: email,
          );
      await _savePending(ticket);
      setState(() => _ticket = ticket);
    } on AccountApiException catch (e) {
      setState(() => _error = describeAccountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _pinsValid =>
      Validators.pin(_newPin.text) == null && _newPin.text == _confirm.text;

  Future<void> _submit(String code) async {
    if (!_verified) {
      await ref
          .read(accountApiProvider)
          .verifyPinReset(_ticket!.requestId, code);
      _verified = true;
      await _clearPending();
    }
    final r = await ref.read(authServiceProvider).resetOwnerPin(_newPin.text);
    if (!mounted) return;
    r.when(
      ok: (_) {
        showSnack(context, 'Your PIN has been reset successfully.');
        context.go('/login');
      },
      err: (m) => setState(() => _error = m),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(accountApiProvider);
    final ticket = _ticket;
    void touch(String _) => setState(() => _error = null);

    final pinFields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_verified)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.lg),
            child: Row(
              children: [
                Icon(
                  Icons.verified_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    'Email verified. Choose your new PIN.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        LabeledField(
          label: 'New PIN',
          trailing: '4-digit numeric',
          child: SetupPinField(
            controller: _newPin,
            validator: Validators.pin,
            onChanged: touch,
          ),
        ),
        LabeledField(
          label: 'Confirm PIN',
          child: SetupPinField(
            controller: _confirm,
            validator: (v) => v != _newPin.text ? 'PINs do not match.' : null,
            onChanged: touch,
          ),
        ),
        if (_error != null) ErrorBanner(_error!),
      ],
    );

    return OnboardingScaffold(
      body: SetupCard(
        child: SetupFormTheme(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SetupHeader(
                icon: Icons.lock_reset_rounded,
                title: 'Reset PIN',
                subtitle: ticket == null
                    ? 'Enter the email address registered to this business. We will send you a code.'
                    : null,
              ),
              if (ticket == null) ...[
                LabeledField(
                  label: 'Email address',
                  child: TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                      hintText: 'you@example.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: Validators.email,
                    onChanged: touch,
                  ),
                ),
                if (_error != null) ...[
                  ErrorBanner(_error!),
                  const SizedBox(height: Insets.xl),
                ],
                PrimaryButton(
                  label: 'Send Code',
                  busy: _busy,
                  onPressed: Validators.email(_email.text) == null
                      ? _sendCode
                      : null,
                ),
                const SizedBox(height: Insets.xxl),
                const InfoRibbon(
                  icon: Icons.wifi_rounded,
                  text: 'Resetting the Owner PIN needs an internet connection.',
                ),
              ] else if (_verified) ...[
                pinFields,
                const SizedBox(height: Insets.xl),
                PrimaryButton(
                  label: 'Reset PIN',
                  onPressed: _pinsValid ? () => _submit('') : null,
                ),
              ] else
                OtpView(
                  initialTicket: ticket,
                  submitLabel: 'Reset PIN',
                  demoCode: api is MockAccountApi ? api.demoCode : null,
                  extraFields: pinFields,
                  canSubmitExtra: _pinsValid,
                  onSubmit: _submit,
                  onResend: () => api.resendPinResetOtp(ticket.requestId),
                  onTicketChanged: (t) {
                    _ticket = t;
                    _savePending(t);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
