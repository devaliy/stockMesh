import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import 'onboarding_chrome.dart';
import 'pending_registration.dart';

/// Landing screen on a device that isn't set up yet: Sign Up (new
/// business, makes this phone the Hub), join an existing business, or
/// restore from a backup.
///
/// Visuals combine the Stitch onboarding exports (offline-first, local
/// sync, role selection) into one screen so the choices stay on the first
/// screen a fresh install shows.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  @override
  void initState() {
    super.initState();
    // Resume an interrupted registration whose code is still valid.
    Future.microtask(() async {
      final pending = await PendingRegistration.load(
        ref.read(databaseProvider),
      );
      if (pending != null && mounted) context.push('/onboarding/register/otp');
    });
  }

  @override
  Widget build(BuildContext context) {
    final intro = const _Intro();
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OptionCard(
          icon: Icons.hub_rounded,
          title: 'Sign Up',
          subtitle: 'Create a new business. This phone becomes the main phone.',
          onTap: () => context.push('/onboarding/register'),
        ),
        const SizedBox(height: Insets.lg),
        _OptionCard(
          icon: Icons.person_add_alt_rounded,
          accent: _Accent.secondary,
          title: 'Join an existing business',
          subtitle: 'Scan the pairing code on the main phone.',
          onTap: () => context.push('/onboarding/join'),
        ),
        const SizedBox(height: Insets.md),
        TextButton.icon(
          onPressed: () => context.push('/onboarding/restore'),
          icon: const Icon(Icons.restore_rounded),
          label: const Text('Restore a business from backup'),
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                Insets.xxl,
                Insets.lg,
                Insets.xxl,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BrandWordmark(),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= kWideBreakpoint;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(Insets.xxl),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (c.maxHeight - Insets.xxl * 2).clamp(
                          0,
                          double.infinity,
                        ),
                      ),
                      child: Center(
                        child: wide
                            ? ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 1080,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(child: intro),
                                    const SizedBox(width: 48),
                                    SizedBox(width: 460, child: options),
                                  ],
                                ),
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: kFormMaxWidth,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    intro,
                                    const SizedBox(height: Insets.xxl),
                                    options,
                                  ],
                                ),
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _HubIllustration(),
        const SizedBox(height: Insets.xxl),
        Text(
          'Ready to grow?',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineLarge,
        ),
        const SizedBox(height: Insets.sm),
        Text(
          'Inventory and sales for your shop. Works offline, syncs between your phones over Wi-Fi.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Insets.xl),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: Insets.sm,
          runSpacing: Insets.sm,
          children: [
            InfoPill(
              icon: Icons.shield_rounded,
              label: 'Data stays on your phones',
            ),
            InfoPill(icon: Icons.wifi_rounded, label: 'Local Wi-Fi sync'),
          ],
        ),
      ],
    );
  }
}

/// Icon-built take on the local-sync illustration: the main phone in Hub
/// mode with other devices syncing to it.
class _HubIllustration extends StatelessWidget {
  const _HubIllustration();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AspectRatio(
      aspectRatio: 16 / 10,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Corners.xxl),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.surfaceContainerLow, scheme.surfaceContainer],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final h = c.maxHeight;
            final w = c.maxWidth;
            return Stack(
              children: [
                Positioned(
                  left: w * 0.08,
                  top: h * 0.14,
                  child: _Satellite(
                    icon: Icons.smartphone_rounded,
                    size: h * 0.3,
                  ),
                ),
                Positioned(
                  left: w * 0.05,
                  bottom: h * 0.1,
                  child: _Satellite(
                    icon: Icons.smartphone_rounded,
                    size: h * 0.24,
                  ),
                ),
                Positioned(
                  right: w * 0.07,
                  top: h * 0.2,
                  child: _Satellite(icon: Icons.tablet_rounded, size: h * 0.34),
                ),
                Center(
                  child: Container(
                    width: h * 0.48,
                    height: h * 0.76,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(h * 0.09),
                      border: Border.all(color: scheme.onSurface, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: scheme.shadow.withValues(alpha: 0.1),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.router_rounded,
                          color: scheme.primary,
                          size: h * 0.16,
                        ),
                        SizedBox(height: h * 0.03),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Insets.md,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'HUB',
                            style: theme.textTheme.labelSmall!.copyWith(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: w * 0.06,
                  bottom: h * 0.08,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Insets.md,
                      vertical: Insets.sm,
                    ),
                    decoration: BoxDecoration(
                      color: StockMeshTokens.of(context).infoChip,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: scheme.shadow.withValues(alpha: 0.06),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: Insets.sm),
                        Text(
                          'Syncs over Wi-Fi',
                          style: theme.textTheme.labelMedium!.copyWith(
                            color: StockMeshTokens.of(context).onInfoChip,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Satellite extends StatelessWidget {
  const _Satellite({required this.icon, required this.size});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size * 0.8,
      height: size,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(Corners.lg),
        border: Border.all(color: scheme.outlineVariant, width: 2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Icon(icon, size: size * 0.26, color: scheme.onSurfaceVariant),
          Icon(Icons.sync_rounded, size: size * 0.2, color: scheme.primary),
        ],
      ),
    );
  }
}

enum _Accent { primary, secondary }

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent = _Accent.primary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final _Accent accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final (tileBg, tileFg) = switch (accent) {
      _Accent.primary => (tokens.successContainer, scheme.primary),
      _Accent.secondary => (tokens.infoChip, scheme.secondary),
    };
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.xl),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Insets.xxl),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: tileBg,
                  borderRadius: BorderRadius.circular(Corners.md),
                ),
                child: Icon(icon, color: tileFg),
              ),
              const SizedBox(width: Insets.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: Insets.xs),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Insets.sm),
              Padding(
                padding: const EdgeInsets.only(top: Insets.md),
                child: Icon(Icons.chevron_right_rounded, color: scheme.outline),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
