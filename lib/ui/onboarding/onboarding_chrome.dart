import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';

/// Shared visual language for the onboarding / auth screens, taken from the
/// Stitch "hub_setup", "splash_screen" and onboarding exports: a wordmark
/// top bar, a big rounded card holding the form, uppercase field labels
/// above filled bottom-border inputs and a quiet "stored locally" ribbon.
/// Purely presentational — no state or behaviour lives here.

/// Max width of a single-column form (keeps desktop windows readable).
const double kFormMaxWidth = 520;

/// Width at which the setup card grows a brand panel beside the form.
const double kWideBreakpoint = 880;

/// The StockMesh wordmark: inventory icon + name in primary.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style =
        (compact ? theme.textTheme.titleLarge : theme.textTheme.headlineMedium)!
            .copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.inventory_2_rounded,
          color: theme.colorScheme.primary,
          size: compact ? 24 : 28,
        ),
        const SizedBox(width: Insets.md),
        Text('StockMesh', style: style),
      ],
    );
  }
}

/// White rounded tile with a soft ring, used for the app mark on splash and
/// login. [child] defaults to the inventory icon.
class BrandTile extends StatelessWidget {
  const BrandTile({super.key, this.size = 96, this.child});

  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(Insets.sm),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Corners.xxl),
          boxShadow: [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child:
            child ??
            Icon(
              Icons.inventory_2_outlined,
              size: size * 0.5,
              color: scheme.primary,
            ),
      ),
    );
  }
}

/// Small status-style pill (rounded full, outline) — e.g. "WORKS OFFLINE".
class InfoPill extends StatelessWidget {
  const InfoPill({
    super.key,
    required this.icon,
    required this.label,
    this.uppercase = false,
  });

  final IconData icon;
  final String label;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.lg,
        vertical: Insets.sm,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: Insets.sm),
          Text(
            uppercase ? label.toUpperCase() : label,
            style: theme.textTheme.labelMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: uppercase ? 1.6 : 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Scaffold for the onboarding / auth forms: wordmark top bar with an
/// optional leading button, and a scrollable body centred on wide screens.
class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    super.key,
    required this.body,
    this.leading,
    this.trailing,
    this.scrollable = true,
  });

  final Widget body;
  final Widget? leading;
  final Widget? trailing;

  /// When false, [body] gets the full remaining height (for screens that
  /// lay out their own Expanded/Spacer children).
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: leading == null,
        leading: leading,
        titleSpacing: leading == null ? Insets.lg : 0,
        title: const BrandWordmark(compact: true),
        actions: [
          ?trailing,
          const SizedBox(width: Insets.sm),
        ],
        shape: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
      ),
      body: SafeArea(
        child: scrollable
            ? LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Insets.lg,
                    vertical: Insets.xxl,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (c.maxHeight - Insets.xxl * 2).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    child: Center(child: body),
                  ),
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(Insets.lg),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kFormMaxWidth),
                    child: body,
                  ),
                ),
              ),
      ),
    );
  }
}

/// The large rounded card from the hub_setup export. On wide windows a
/// primary-coloured brand panel ([panelTitle]/[panelBody]) sits beside the
/// form, as in the export's desktop layout.
class SetupCard extends StatelessWidget {
  const SetupCard({
    super.key,
    required this.child,
    this.panelTitle,
    this.panelBody,
    this.panelIcon = Icons.storefront_rounded,
  });

  final Widget child;
  final String? panelTitle;
  final String? panelBody;
  final IconData panelIcon;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = panelTitle != null && c.maxWidth >= kWideBreakpoint;
        final compact = c.maxWidth < 440;
        final form = Padding(
          padding: EdgeInsets.all(compact ? Insets.xxl : 40),
          child: child,
        );
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 1040 : kFormMaxWidth),
          child: SurfaceCard(
            child: wide
                ? Stack(
                    children: [
                      Row(
                        children: [
                          const Spacer(),
                          SizedBox(width: kFormMaxWidth, child: form),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        right: kFormMaxWidth,
                        child: _BrandPanel(
                          icon: panelIcon,
                          title: panelTitle!,
                          body: panelBody,
                        ),
                      ),
                    ],
                  )
                : form,
          ),
        );
      },
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.icon, required this.title, this.body});

  final IconData icon;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ClipRect(
      child: Container(
        color: scheme.primaryContainer,
        padding: const EdgeInsets.all(48),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: -80,
              right: -80,
              child: _Glow(color: scheme.primary, size: 260),
            ),
            Positioned(
              bottom: -120,
              left: -120,
              child: _Glow(color: scheme.inversePrimary, size: 320),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 380,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 160,
                        height: 160,
                        decoration: BoxDecoration(
                          color: scheme.onPrimaryContainer.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(Corners.xxl),
                          border: Border.all(
                            color: scheme.onPrimaryContainer.withValues(
                              alpha: 0.2,
                            ),
                          ),
                        ),
                        child: Icon(
                          icon,
                          size: 80,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: Insets.xxxl),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineLarge!.copyWith(
                          color: scheme.onPrimary,
                        ),
                      ),
                      if (body != null) ...[
                        const SizedBox(height: Insets.lg),
                        Text(
                          body!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge!.copyWith(
                            color: scheme.onPrimaryContainer.withValues(
                              alpha: 0.9,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
        ),
      ),
    ),
  );
}

/// "Hub Setup"-style heading: large title + muted description.
class SetupHeader extends StatelessWidget {
  const SetupHeader({super.key, required this.title, this.subtitle, this.icon});

  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: StockMeshTokens.of(context).successContainer,
              borderRadius: BorderRadius.circular(Corners.lg),
            ),
            child: Icon(icon, color: theme.colorScheme.primary, size: 28),
          ),
          const SizedBox(height: Insets.xl),
        ],
        Text(title, style: theme.textTheme.headlineLarge),
        if (subtitle != null) ...[
          const SizedBox(height: Insets.sm),
          Text(
            subtitle!,
            style: theme.textTheme.bodyLarge!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: Insets.xxxl),
      ],
    );
  }
}

/// Uppercase label sitting above a field, with an optional right-hand hint
/// ("4-digit numeric").
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      letterSpacing: 1.2,
    );
    return Padding(
      padding: const EdgeInsets.only(left: Insets.xs, bottom: Insets.sm),
      child: Row(
        children: [
          Expanded(child: Text(text.toUpperCase(), style: style)),
          if (trailing != null)
            Text(
              trailing!,
              style: style.copyWith(
                letterSpacing: 0.6,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.6,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A labelled field: [FieldLabel] + the field, with standard spacing below.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.trailing,
  });

  final String label;
  final String? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Insets.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label, trailing: trailing),
        child,
      ],
    ),
  );
}

/// Applies the export's input look (filled surface-container-low, rounded
/// top, 2px bottom border that turns primary on focus) to every field below.
class SetupFormTheme extends StatelessWidget {
  const SetupFormTheme({super.key, required this.child});

  final Widget child;

  static InputDecorationThemeData decorationTheme(ThemeData theme) {
    final scheme = theme.colorScheme;
    const radius = BorderRadius.vertical(top: Radius.circular(Corners.lg));
    UnderlineInputBorder line(Color c) => UnderlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: c, width: 2),
    );
    return theme.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Insets.lg,
        vertical: Insets.lg,
      ),
      border: line(scheme.outlineVariant),
      enabledBorder: line(scheme.outlineVariant),
      disabledBorder: line(scheme.outlineVariant.withValues(alpha: 0.4)),
      focusedBorder: line(scheme.primary),
      errorBorder: line(scheme.error),
      focusedErrorBorder: line(scheme.error),
      prefixIconColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.focused)
            ? scheme.primary
            : scheme.onSurfaceVariant,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(inputDecorationTheme: decorationTheme(theme)),
      child: child,
    );
  }
}

/// The quiet info ribbon at the bottom of the setup card.
class InfoRibbon extends StatelessWidget {
  const InfoRibbon({
    super.key,
    required this.text,
    this.icon = Icons.verified_user_rounded,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.lg,
        vertical: Insets.md,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Corners.lg),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primaryContainer),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.labelMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Error banner in the error container colour.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(Insets.lg),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(Corners.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: scheme.onErrorContainer,
            size: 20,
          ),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium!.copyWith(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Masked 4-digit PIN input in the export's big centred style. Behaves
/// exactly like the shared PinField (digits only, max 4, obscured,
/// validates on interaction); the label goes above via [LabeledField].
class SetupPinField extends StatelessWidget {
  const SetupPinField({
    super.key,
    required this.controller,
    this.validator,
    this.onChanged,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextFormField(
      controller: controller,
      enabled: enabled,
      obscureText: true,
      obscuringCharacter: '●',
      keyboardType: TextInputType.number,
      maxLength: 4,
      textAlign: TextAlign.center,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: theme.textTheme.headlineSmall!.copyWith(
        letterSpacing: 10,
        fontFeatures: tabularFigures,
      ),
      decoration: InputDecoration(
        counterText: '',
        hintText: '••••',
        hintStyle: theme.textTheme.headlineSmall!.copyWith(
          letterSpacing: 10,
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
        ),
      ),
      validator: validator,
      onChanged: onChanged,
    );
  }
}

/// White 32px-radius card (a real [Material], so list tiles and ink inside
/// paint correctly) with the export's hairline border and soft shadow.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(32),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: scheme.surfaceContainerLowest,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );
  }
}
