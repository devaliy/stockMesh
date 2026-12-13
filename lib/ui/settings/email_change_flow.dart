import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../account/account_api.dart';
import '../../account/mock_account_api.dart';
import '../../data/providers.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/models/business_settings.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/otp_view.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';

/// Owner email change (SRS §2.4.2): new address → OTP to that address →
/// on success the company email and the Owner's own email both change.
/// Needs internet; everything else in the app works offline.
Future<void> startOwnerEmailChange(BuildContext context, WidgetRef ref) async {
  final company = ref.read(companyProvider).valueOrNull;
  final newEmail = await promptText(
    context,
    title: 'Change email',
    label: 'New email address',
    keyboardType: TextInputType.emailAddress,
    saveLabel: 'Send code',
    validator: (v) {
      final err = Validators.email(v);
      if (err != null) return err;
      if (v!.trim().toLowerCase() == company?.email.toLowerCase()) {
        return 'This is already your email address.';
      }
      return null;
    },
  );
  if (newEmail == null || !context.mounted) return;

  if (!await ref.read(connectivityProvider).hasInternet()) {
    if (context.mounted) {
      showSnack(context,
          'Changing your email needs an internet connection. Connect and try again.',
          error: true);
    }
    return;
  }
  final account = await ref
      .read(databaseProvider)
      .referenceDao
      .setting(SettingKeys.account);
  final accountId = account?['accountId'] as String?;
  if (accountId == null) {
    if (context.mounted) {
      showSnack(context, 'Account details have not synced to this phone yet.',
          error: true);
    }
    return;
  }
  final api = ref.read(accountApiProvider);
  final OtpTicket ticket;
  try {
    ticket = await api.startEmailChange(
        accountId: accountId, newEmail: newEmail.toLowerCase());
  } on AccountApiException catch (e) {
    if (context.mounted) showSnack(context, describeAccountError(e), error: true);
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => _EmailOtpPage(ticket: ticket, newEmail: newEmail.toLowerCase()),
  ));
}

class _EmailOtpPage extends ConsumerWidget {
  const _EmailOtpPage({required this.ticket, required this.newEmail});

  final OtpTicket ticket;
  final String newEmail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(accountApiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Verify new email')),
      body: ListView(
        padding: const EdgeInsets.all(Insets.lg),
        children: [
          OtpView(
            initialTicket: ticket,
            demoCode: api is MockAccountApi ? api.demoCode : null,
            onResend: () => api.resendEmailChangeOtp(ticket.requestId),
            onSubmit: (code) async {
              await api.verifyEmailChange(ticket.requestId, code);
              if (!context.mounted) return;
              final company =
                  ref.read(companyProvider).valueOrNull ?? const CompanyInfo(businessName: '', email: '');
              await saveSetting(context, ref, SettingKeys.company,
                  company.copyWith(email: newEmail).toJson());
              final me = ref.read(sessionProvider);
              if (me != null && context.mounted) {
                await saveRef(context, ref,
                    entity: RefEntityName.staff,
                    id: me.staffRef,
                    data: me.toJson()..['email'] = newEmail);
              }
              if (context.mounted) {
                showSnack(context, 'Email changed to $newEmail');
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
    );
  }
}
