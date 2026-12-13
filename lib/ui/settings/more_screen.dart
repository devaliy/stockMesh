import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/models/staff_role.dart';
import '../../theme/app_theme.dart';
import '../widgets/sync_status_pill.dart';
import 'settings_kit.dart';

/// Settings & administration hub. Each entry is shown only to staff whose
/// role / access allows it.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessProvider);
    final isHub = ref.watch(bootstrapProvider).valueOrNull?.isHub ?? false;
    final me = ref.watch(sessionProvider);
    final businessName =
        ref.watch(companyProvider).valueOrNull?.businessName ?? '';
    if (access == null || me == null) return const SizedBox.shrink();
    bool can(Permission p) => access.can(p);

    Widget tile(IconData icon, String title, String route, {String? subtitle}) =>
        SettingsTile(
          icon: icon,
          title: title,
          subtitle: subtitle,
          onTap: () => context.push(route),
        );

    final settings = <Widget>[
      if (access.isOwner) tile(Icons.business_outlined, 'Company Info', '/more/company'),
      tile(Icons.person_outline, 'My Account', '/more/account'),
      if (access.isAdminOrOwner)
        tile(Icons.category_outlined, 'Inventory Category', '/more/categories'),
      if (access.role != StaffRole.stockTaker)
        tile(Icons.people_outline, 'Customers', '/more/customers'),
      if (access.isAdminOrOwner || can(Permission.createPurchase))
        tile(Icons.local_shipping_outlined, 'Suppliers', '/more/suppliers'),
      if (can(Permission.paymentType))
        tile(Icons.payments_outlined, 'Payment Types', '/more/payment-types'),
      if (can(Permission.tax)) tile(Icons.percent_rounded, 'Tax', '/more/taxes'),
      if (access.isAdminOrOwner || can(Permission.notification))
        tile(Icons.tune_rounded, 'Preferences & alerts', '/more/preferences'),
    ];

    final admin = <Widget>[
      if (can(Permission.createStore) ||
          can(Permission.editStore) ||
          can(Permission.deleteStore))
        tile(Icons.store_mall_directory_outlined, 'Manage Stores', '/more/stores'),
      if (can(Permission.createEmployee) ||
          can(Permission.editEmployee) ||
          can(Permission.deleteEmployee))
        tile(Icons.badge_outlined, 'Manage Users', '/more/users'),
    ];

    final money = <Widget>[
      if (can(Permission.viewDebtors))
        tile(Icons.call_received_rounded, 'Debtors', '/more/debtors',
            subtitle: 'Customers who owe you'),
      if (can(Permission.viewCreditors))
        tile(Icons.call_made_rounded, 'Creditors', '/more/creditors',
            subtitle: 'Suppliers you owe'),
    ];

    final device = <Widget>[
      if (isHub && access.isAdminOrOwner)
        tile(Icons.devices_other_outlined, 'Devices', '/more/devices',
            subtitle: 'Pair or remove phones'),
      tile(Icons.wifi_tethering_rounded, 'Connection', '/more/connection'),
      if (isHub && access.isOwner)
        tile(Icons.backup_outlined, 'Backup & restore', '/more/backup'),
    ];

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('More'),
        actions: const [
          Padding(padding: EdgeInsets.only(right: Insets.lg), child: SyncStatusPill())
        ],
      ),
      body: SettingsBody(
        children: [
          _ProfileBanner(
            title: businessName.isEmpty ? me.fullName : businessName,
            subtitle: businessName.isEmpty
                ? access.role.label
                : '${me.fullName} · ${access.role.label}',
            initial: me.fullName.isEmpty ? '?' : me.fullName[0].toUpperCase(),
          ),
          const SizedBox(height: Insets.xxl),
          SettingsGroup(title: 'Settings', children: settings),
          SettingsGroup(title: 'Administration', children: admin),
          SettingsGroup(title: 'Debtors & creditors', children: money),
          SettingsGroup(title: 'This device', children: device),
          SettingsGroup(title: 'Session', children: [
            SettingsTile(
              icon: Icons.switch_account_outlined,
              title: 'Switch User',
              subtitle: 'Hand this device to another staff member',
              showChevron: false,
              onTap: () => ref.read(sessionProvider.notifier).signOut(),
            ),
          ]),
          const SizedBox(height: Insets.sm),
          Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(Corners.xl),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Icon(Icons.inventory_2_outlined,
                    size: 34, color: scheme.primary),
              ),
              const SizedBox(height: Insets.lg),
              Text('StockMesh', style: theme.textTheme.titleMedium),
              const SizedBox(height: Insets.xs),
              Text(
                'Offline-first inventory & point of sale',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall!
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: Insets.xxl),
          SizedBox(
            height: Insets.ctaHeight,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.errorContainer,
                foregroundColor: scheme.onErrorContainer,
                textStyle: theme.textTheme.bodyLarge!
                    .copyWith(fontFamily: 'Inter'),
              ),
              onPressed: () => ref.read(sessionProvider.notifier).signOut(),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Log out'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Green header card (Stitch settings banner) with a faint dot pattern.
class _ProfileBanner extends StatelessWidget {
  const _ProfileBanner({
    required this.title,
    required this.subtitle,
    required this.initial,
  });

  final String title;
  final String subtitle;
  final String initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = scheme.onPrimaryContainer;
    return Container(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(Corners.lg),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _DotPatternPainter(fg.withValues(alpha: 0.1)),
        child: Padding(
          padding: const EdgeInsets.all(Insets.xxl),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium!.copyWith(color: fg)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: theme.textTheme.labelSmall!
                            .copyWith(color: fg.withValues(alpha: 0.9))),
                  ],
                ),
              ),
              const SizedBox(width: Insets.lg),
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Text(initial,
                    style: theme.textTheme.titleMedium!.copyWith(color: fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DotPatternPainter extends CustomPainter {
  _DotPatternPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 24.0;
    for (var y = 2.0; y < size.height; y += step) {
      for (var x = 2.0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotPatternPainter old) => old.color != color;
}
