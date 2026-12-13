import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../account/mock_account_api.dart';
import '../../data/providers.dart';
import '../../domain/business_setup_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/otp_view.dart';
import 'onboarding_chrome.dart';
import 'pending_registration.dart';

/// Verifies the registration email (FR-REG-06..15). On success the business
/// is created on this device, which becomes the Hub, and the user lands on
/// the Login screen.
class RegisterOtpScreen extends ConsumerStatefulWidget {
  const RegisterOtpScreen({super.key});

  @override
  ConsumerState<RegisterOtpScreen> createState() => _RegisterOtpScreenState();
}

class _RegisterOtpScreenState extends ConsumerState<RegisterOtpScreen> {
  PendingRegistration? _pending;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final p = await PendingRegistration.load(ref.read(databaseProvider));
      if (!mounted) return;
      if (p == null) {
        context.go('/onboarding/register');
        return;
      }
      setState(() {
        _pending = p;
        _loading = false;
      });
    });
  }

  Future<void> _verify(String code) async {
    final p = _pending!;
    final db = ref.read(databaseProvider);
    final accountId = await ref
        .read(accountApiProvider)
        .verifyRegistration(p.ticket.requestId, code);
    await ref
        .read(businessSetupProvider)
        .createBusiness(
          NewBusiness(
            accountId: accountId,
            firstName: p.firstName,
            lastName: p.lastName,
            businessName: p.businessName,
            storeName: p.storeName,
            email: p.email,
            phone: p.phone,
            pinHash: p.pinHash,
            logoBase64: p.logoBase64,
          ),
          deviceId: p.deviceId,
        );
    await PendingRegistration.clear(db);
    ref.invalidate(bootstrapProvider); // router moves to /login
  }

  Future<void> _cancel() async {
    await PendingRegistration.clear(ref.read(databaseProvider));
    if (mounted) context.go('/onboarding');
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(accountApiProvider);
    return OnboardingScaffold(
      leading: IconButton(
        tooltip: 'Cancel sign up',
        icon: const Icon(Icons.close_rounded),
        onPressed: _cancel,
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(Insets.xxxl),
              child: CircularProgressIndicator(),
            )
          : SetupCard(
              child: SetupFormTheme(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SetupHeader(
                      icon: Icons.mark_email_read_outlined,
                      title: 'Verify your email',
                    ),
                    OtpView(
                      initialTicket: _pending!.ticket,
                      demoCode: api is MockAccountApi ? api.demoCode : null,
                      onSubmit: _verify,
                      onResend: () =>
                          api.resendRegistrationOtp(_pending!.ticket.requestId),
                      onTicketChanged: (t) {
                        _pending = _pending!.withTicket(t);
                        _pending!.save(ref.read(databaseProvider));
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
