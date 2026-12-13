import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'onboarding_chrome.dart';

/// Boot splash while bootstrapProvider loads (router redirects away as soon
/// as app_state is read — this is visible for milliseconds).
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topRight,
            radius: 1.2,
            colors: [
              scheme.primary.withValues(alpha: 0.08),
              scheme.surface.withValues(alpha: 0),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Insets.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(width: double.infinity),
                const Spacer(),
                const BrandTile(),
                const SizedBox(height: Insets.xxl),
                Text(
                  'StockMesh',
                  style: theme.textTheme.headlineLarge!.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Insets.md),
                SizedBox(
                  width: 128,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      color: scheme.primary,
                      backgroundColor: scheme.surfaceContainerHigh,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  'Offline inventory for your shop',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge!.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Insets.lg),
                const InfoPill(
                  icon: Icons.cloud_off_rounded,
                  label: 'Works offline',
                  uppercase: true,
                ),
                const SizedBox(height: Insets.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
