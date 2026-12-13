import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Shared building blocks for the Settings area, following the Stitch
/// `settings` export: grouped white cards with a primary uppercase caption,
/// rows with a tinted 40px icon tile, hairline dividers inset by 16.

/// Max content width for settings pages (Stitch `max-w-2xl`).
const double kSettingsMaxWidth = 960;

/// Horizontal padding that keeps content centred and capped at [maxWidth]
/// while leaving the 16px screen margin on phones.
double settingsSidePadding(double width, {double maxWidth = kSettingsMaxWidth}) {
  final extra = (width - maxWidth) / 2;
  return extra > Insets.lg ? extra : Insets.lg;
}

/// Scrollable page body: centred, width-capped list with screen margins.
class SettingsBody extends StatelessWidget {
  const SettingsBody({
    super.key,
    required this.children,
    this.maxWidth = kSettingsMaxWidth,
    this.bottomPadding = Insets.xxxl,
  });

  final List<Widget> children;
  final double maxWidth;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final side =
              settingsSidePadding(constraints.maxWidth, maxWidth: maxWidth);
          return ListView(
            padding: EdgeInsets.fromLTRB(side, Insets.lg, side, bottomPadding),
            children: children,
          );
        },
      );
}

/// Caption above a settings card: label-sm, primary, uppercase, tracked.
class SettingsCaption extends StatelessWidget {
  const SettingsCaption(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.sm, 0, Insets.sm, Insets.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: theme.textTheme.labelSmall!.copyWith(
                color: theme.colorScheme.primary,
                letterSpacing: 1.2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// White, hairline-bordered card (level-1 elevation) used for every group.
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Corners.lg),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: color ?? scheme.surfaceContainerLowest,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.lg),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A captioned card of rows separated by inset dividers. Renders nothing
/// when [children] is empty. Adds the 24px gap below itself.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    this.title,
    required this.children,
    this.captionTrailing,
    this.divided = true,
  });

  final String? title;
  final List<Widget> children;
  final Widget? captionTrailing;
  final bool divided;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0 && divided) {
        rows.add(const Divider(indent: Insets.lg, endIndent: Insets.lg));
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            SettingsCaption(title!, trailing: captionTrailing),
          SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
        ],
      ),
    );
  }
}

/// 40px rounded tile holding a row's icon (surface-container-high, primary).
class SettingsIconTile extends StatelessWidget {
  const SettingsIconTile(this.icon,
      {super.key, this.color, this.background, this.size = 40});

  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Corners.md),
      ),
      child: Icon(icon, size: size * 0.55, color: color ?? scheme.primary),
    );
  }
}

/// One settings row: icon tile, title + optional subtitle, trailing widget
/// (defaults to a chevron when tappable).
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.showChevron = true,
    this.enabled = true,
  });

  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final bool showChevron;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleColor = destructive ? scheme.error : scheme.onSurface;
    final lead = leading ??
        (icon == null
            ? null
            : SettingsIconTile(
                icon!,
                color: destructive ? scheme.error : null,
                background: destructive ? scheme.errorContainer : null,
              ));
    final trail = trailing ??
        (onTap != null && showChevron
            ? Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant)
            : null);

    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Insets.lg, vertical: Insets.md),
            child: Row(
              children: [
                if (lead != null) ...[lead, const SizedBox(width: Insets.lg)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          style: theme.textTheme.bodyLarge!
                              .copyWith(color: titleColor)),
                      if (subtitleWidget != null)
                        subtitleWidget!
                      else if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall!.copyWith(
                              color: scheme.onSurfaceVariant,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (trail != null) ...[
                  const SizedBox(width: Insets.sm),
                  trail,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [SettingsTile] with a trailing switch; tapping the row toggles it.
class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SettingsTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      );
}

enum NoticeTone { info, success, warning, error }

/// Notification-style card (Stitch `notifications`): coloured accent bar on
/// the left, round tinted icon, title and body.
class SettingsNotice extends StatelessWidget {
  const SettingsNotice({
    super.key,
    required this.icon,
    this.title,
    required this.message,
    this.tone = NoticeTone.info,
    this.action,
  });

  final IconData icon;
  final String? title;
  final String message;
  final NoticeTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final (Color accent, Color iconBg, Color iconFg) = switch (tone) {
      NoticeTone.info => (scheme.secondary, tokens.infoChip, scheme.secondary),
      NoticeTone.success =>
        (tokens.success, tokens.successContainer, tokens.success),
      NoticeTone.warning =>
        (tokens.warning, tokens.warningContainer, tokens.warning),
      NoticeTone.error => (scheme.error, scheme.errorContainer, scheme.error),
    };
    return SettingsCard(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(Insets.xl - 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration:
                          BoxDecoration(color: iconBg, shape: BoxShape.circle),
                      child: Icon(icon, color: iconFg, size: 22),
                    ),
                    const SizedBox(width: Insets.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (title != null) ...[
                            Text(title!, style: theme.textTheme.titleSmall),
                            const SizedBox(height: Insets.xs),
                          ],
                          Text(
                            message,
                            style: theme.textTheme.bodyMedium!.copyWith(
                                color: scheme.onSurfaceVariant, height: 1.5),
                          ),
                          if (action != null) ...[
                            const SizedBox(height: Insets.sm),
                            action!,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small rounded status chip with a dot, e.g. ONLINE / OFFLINE / RUNNING.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.dot = true,
  });

  final String label;
  final Color foreground;
  final Color background;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
            horizontal: Insets.sm, vertical: Insets.xs),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(Corners.md),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot) ...[
              Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: foreground, shape: BoxShape.circle),
              ),
              const SizedBox(width: Insets.xs + 2),
            ],
            Text(
              label.toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      );
}

/// Form section: captioned card with 20px padding and 12px field gaps.
class SettingsFormSection extends StatelessWidget {
  const SettingsFormSection({
    super.key,
    this.title,
    required this.children,
  });

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) spaced.add(const SizedBox(height: Insets.md));
      spaced.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) SettingsCaption(title!),
          SettingsCard(
            padding: const EdgeInsets.all(Insets.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: spaced,
            ),
          ),
        ],
      ),
    );
  }
}
