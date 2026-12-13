import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/auth_service.dart';
import '../../sync/engine.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pin_pad.dart';
import '../onboarding/onboarding_chrome.dart';
import '../widgets/sync_status_pill.dart';

final _hasStaffProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(databaseProvider);
  return db.select(db.staff).watch().map((rows) => rows.isNotEmpty);
});

/// Offline PIN login (SRS §2.2). Every staff member signs in with their own
/// PIN, checked against the locally synced roster — no internet needed.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  DateTime? _lockedUntil;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Sync must run before anyone signs in: a freshly paired phone needs the
    // staff roster from the Hub.
    Future.microtask(() => ref.read(syncEngineProvider).ensureStarted());
    _refreshLock();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_lockedUntil != null && mounted) {
        setState(() {
          if (!DateTime.now().isBefore(_lockedUntil!)) _lockedUntil = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _refreshLock() async {
    final until = await ref.read(authServiceProvider).lockedUntil();
    if (mounted) setState(() => _lockedUntil = until);
  }

  Future<String?> _onPin(String pin) async {
    final outcome = await ref.read(authServiceProvider).login(pin);
    switch (outcome) {
      case LoginSuccess(:final staff):
        ref.read(sessionProvider.notifier).signIn(staff);
        return null;
      case LoginWrongPin(:final attemptsLeft):
        return attemptsLeft <= 2
            ? 'Incorrect PIN. Please try again. ($attemptsLeft left before lockout)'
            : 'Incorrect PIN. Please try again.';
      case LoginInactive():
        return 'This PIN is no longer active. Please contact your Owner.';
      case LoginLocked(:final until):
        setState(() => _lockedUntil = until);
        return null;
    }
  }

  void _forgotPin() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        Widget row(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: Insets.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(Corners.md),
                ),
                child: Icon(icon, color: theme.colorScheme.primary, size: 20),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
        return SafeArea(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kFormMaxWidth),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Insets.xxl,
                  0,
                  Insets.xxl,
                  Insets.xxl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Forgot your PIN?', style: theme.textTheme.titleLarge),
                    const SizedBox(height: Insets.xl),
                    row(
                      Icons.group_outlined,
                      'Staff',
                      'Ask your Owner or an Admin to reset your PIN in More → Manage Users.',
                    ),
                    row(
                      Icons.mail_outline_rounded,
                      'Owner',
                      'Reset your PIN with your registered email. This needs an internet connection.',
                    ),
                    const SizedBox(height: Insets.sm),
                    PrimaryButton(
                      label: "I'm the Owner — reset my PIN",
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.push('/login/reset-pin');
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final company = ref.watch(companyProvider).valueOrNull;
    final hasStaff = ref.watch(_hasStaffProvider).valueOrNull;
    final locked =
        _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

    if (hasStaff == false) return const _AwaitingFirstSync();

    return _AuthBackdrop(
      child: Column(
        children: [
          BrandTile(
            size: 80,
            child: company?.logoBase64 != null
                ? Image.memory(
                    base64Decode(company!.logoBase64!),
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                  )
                : null,
          ),
          const SizedBox(height: Insets.lg),
          Text(
            company?.businessName ?? 'StockMesh',
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Insets.sm),
          const SyncStatusPill(),
          const SizedBox(height: Insets.xxl),
          _AuthCard(
            child: Column(
              children: [
                PinPad(
                  title: 'Enter your PIN',
                  enabled: !locked,
                  disabledMessage: locked
                      ? 'Too many attempts. Try again in ${formatCountdown(_lockedUntil!.difference(DateTime.now()))}.'
                      : null,
                  onCompleted: _onPin,
                ),
                const SizedBox(height: Insets.sm),
                TextButton(
                  onPressed: _forgotPin,
                  child: const Text('Forgot PIN?'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.xl),
          const InfoPill(
            icon: Icons.lock_outline_rounded,
            label: 'PIN checked on this device',
          ),
        ],
      ),
    );
  }
}

/// Soft radial wash + centred, width-capped scrolling column, matching the
/// splash screen.
class _AuthBackdrop extends StatelessWidget {
  const _AuthBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topRight,
            radius: 1.2,
            colors: [
              scheme.primary.withValues(alpha: 0.07),
              scheme.surface.withValues(alpha: 0),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Insets.xxl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthCard extends StatelessWidget {
  const _AuthCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SurfaceCard(
      padding: const EdgeInsets.fromLTRB(
        Insets.lg,
        Insets.xxl,
        Insets.lg,
        Insets.md,
      ),
      child: child,
    ),
  );
}

/// Shown on a freshly paired phone until the staff roster arrives (SRS
/// "Unpaired device" scenario).
class _AwaitingFirstSync extends ConsumerWidget {
  const _AwaitingFirstSync();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isHub = ref.watch(bootstrapProvider).valueOrNull?.isHub ?? false;
    return _AuthBackdrop(
      child: _AuthCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Insets.sm,
            Insets.sm,
            Insets.sm,
            Insets.lg,
          ),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(Insets.lg),
                child: const CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(height: Insets.xl),
              Text(
                "This device isn't set up yet",
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Insets.sm),
              Text(
                isHub
                    ? 'No staff accounts were found on this device.'
                    : 'Downloading business data from the main phone. Keep this phone on the same Wi-Fi as the main phone.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Insets.lg),
              const SyncStatusPill(),
              const SizedBox(height: Insets.xxl),
              OutlinedButton.icon(
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'Start over?',
                    message:
                        'This removes this phone from the business so you can pair it again.',
                    confirmLabel: 'Start over',
                  );
                  if (!ok) return;
                  await ref.read(syncEngineProvider).shutdown();
                  await ref.read(databaseProvider).wipeAll();
                  ref.invalidate(bootstrapProvider);
                },
                icon: const Icon(Icons.link_off_rounded),
                label: const Text('Pair again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
