import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../sync/engine.dart';
import '../../sync/sync_status.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_kit.dart';
import '../widgets/empty_state.dart';
import '../widgets/sync_status_pill.dart';

final _devicesProvider = StreamProvider<List<Device>>(
    (ref) => ref.watch(databaseProvider).devicesDao.watchAll());

/// Paired phones (main phone only): online status, pairing, removal.
class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  Future<void> _revoke(
      BuildContext context, WidgetRef ref, Device device) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${device.displayName}?'),
        content: const Text(
            'The phone will be disconnected and wiped of business data the '
            'next time it tries to sync. Sales it recorded remain in the '
            'books. To bring it back, pair it again with a new QR code.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove device'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await ref.read(databaseProvider).devicesDao.revoke(device.deviceId);
    // Kick the live session so the revocation bites immediately.
    ref.read(syncEngineProvider).hubServer?.kick(device.deviceId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${device.displayName} removed')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(_devicesProvider);
    final online = ref.watch(onlineDevicesProvider);
    final ownId = ref.watch(bootstrapProvider).valueOrNull?.deviceId;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Devices'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: Insets.lg),
            child: Center(child: SyncStatusPill()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/more/devices/pair'),
        icon: const Icon(Icons.qr_code_rounded),
        label: const Text('Add device'),
      ),
      body: devices.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Could not load devices',
            message: '$e'),
        data: (list) {
          final others =
              list.where((d) => d.deviceId != ownId).toList(growable: false);
          if (others.isEmpty) {
            return const EmptyState(
              icon: Icons.devices_other_rounded,
              title: 'No paired devices yet',
              message:
                  'Tap "Add device" and scan the QR code with the other phone.',
            );
          }
          final connected = ref.watch(connectedDeviceCountProvider);
          return LayoutBuilder(builder: (context, constraints) {
            final side = settingsSidePadding(constraints.maxWidth, maxWidth: double.infinity);
            return ListView(
              padding: EdgeInsets.fromLTRB(side, Insets.xxl, side, 96),
              children: [
                _NetworkRibbon(connected: connected),
                const SizedBox(height: Insets.xxl),
                for (final device in others) ...[
                  _DeviceCard(
                    device: device,
                    isOnline: online.contains(device.deviceId),
                    lastSeen: device.lastSeenAt == null
                        ? 'never'
                        : _relative(device.lastSeenAt!),
                    onRemove: () => _revoke(context, ref, device),
                  ),
                  const SizedBox(height: Insets.lg),
                ],
                const SizedBox(height: Insets.sm),
                _LinkDeviceCard(
                    onTap: () => context.push('/more/devices/pair')),
              ],
            );
          });
        },
      ),
    );
  }

  String _relative(int ms) {
    final delta = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(ms));
    if (delta.inMinutes < 1) return 'just now';
    if (delta.inHours < 1) return '${delta.inMinutes} min ago';
    if (delta.inDays < 1) return '${delta.inHours} h ago';
    return '${delta.inDays} d ago';
  }
}

/// "Hub running" ribbon at the top of the list (Stitch local-network card).
class _NetworkRibbon extends StatelessWidget {
  const _NetworkRibbon({required this.connected});

  final int connected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(Insets.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Corners.lg),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_tethering_rounded, color: scheme.primary),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Local network active', style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  connected == 0
                      ? 'No devices connected right now'
                      : '$connected device${connected == 1 ? '' : 's'} connected now',
                  style: theme.textTheme.labelSmall!.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: tabularFigures),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.isOnline,
    required this.lastSeen,
    required this.onRemove,
  });

  final Device device;
  final bool isOnline;
  final String lastSeen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = StockMeshTokens.of(context);
    final isStockTaker = device.role == 'STOCKTAKER';
    final active = isOnline && !device.isRevoked;
    final muted = scheme.onSurfaceVariant;
    final metaStyle = theme.textTheme.labelSmall!
        .copyWith(color: muted, fontFeatures: tabularFigures);

    final StatusChip chip;
    if (device.isRevoked) {
      chip = StatusChip(
          label: 'Removed',
          foreground: scheme.onErrorContainer,
          background: scheme.errorContainer);
    } else if (isOnline) {
      chip = StatusChip(
          label: 'Online',
          foreground: tokens.success,
          background: tokens.success.withValues(alpha: 0.1));
    } else {
      chip = StatusChip(
          label: 'Offline',
          foreground: muted,
          background: scheme.surfaceContainerHighest);
    }

    return Opacity(
      opacity: active || device.isRevoked ? 1 : 0.85,
      child: SettingsCard(
        padding: const EdgeInsets.fromLTRB(Insets.xl, Insets.xl, Insets.sm, Insets.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: active
                        ? scheme.primaryContainer.withValues(alpha: 0.1)
                        : scheme.surfaceContainerHigh,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isStockTaker
                        ? Icons.fact_check_outlined
                        : Icons.smartphone_rounded,
                    size: 28,
                    color: active ? scheme.primary : scheme.outline,
                  ),
                ),
                const SizedBox(width: Insets.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(device.displayName,
                          style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                          'Role: ${isStockTaker ? 'Stock-taker' : 'Attendant'}',
                          style: metaStyle),
                      const SizedBox(height: Insets.sm),
                      chip,
                    ],
                  ),
                ),
                if (!device.isRevoked)
                  PopupMenuButton<void>(
                    tooltip: 'Device options',
                    icon: const Icon(Icons.more_vert_rounded),
                    itemBuilder: (_) => [
                      PopupMenuItem<void>(
                        onTap: onRemove,
                        child: Row(
                          children: [
                            Icon(Icons.link_off_rounded, color: scheme.error),
                            const SizedBox(width: Insets.md),
                            Text('Remove device',
                                style: TextStyle(color: scheme.error)),
                          ],
                        ),
                      ),
                    ],
                  )
                else
                  const SizedBox(width: Insets.md),
              ],
            ),
            const SizedBox(height: Insets.lg),
            Padding(
              padding: const EdgeInsets.only(right: Insets.md),
              child: Divider(color: scheme.outlineVariant.withValues(alpha: 0.3)),
            ),
            const SizedBox(height: Insets.md),
            Row(
              children: [
                Icon(
                  device.isRevoked
                      ? Icons.block_rounded
                      : isOnline
                          ? Icons.wifi_rounded
                          : Icons.wifi_off_rounded,
                  size: 20,
                  color: device.isRevoked
                      ? scheme.error
                      : isOnline
                          ? scheme.primary
                          : muted,
                ),
                const SizedBox(width: Insets.sm),
                Text(
                    device.isRevoked
                        ? 'Removed'
                        : isOnline
                            ? 'Connected'
                            : 'Not connected',
                    style: metaStyle),
                const SizedBox(width: Insets.xxl),
                Icon(Icons.history_rounded, size: 20, color: muted),
                const SizedBox(width: Insets.sm),
                Flexible(
                  child: Text(
                    isOnline && !device.isRevoked
                        ? 'Online now'
                        : 'Last seen $lastSeen',
                    style: metaStyle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dashed "Link new device" call-to-action at the end of the list.
class _LinkDeviceCard extends StatelessWidget {
  const _LinkDeviceCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return CustomPaint(
      foregroundPainter: _DashedBorderPainter(
          color: scheme.primary.withValues(alpha: 0.25),
          radius: Corners.xl),
      child: Material(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(Corners.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Insets.xxl),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_circle_rounded,
                      size: 32, color: scheme.primary),
                ),
                const SizedBox(height: Insets.md),
                Text('Link new device', style: theme.textTheme.titleMedium),
                const SizedBox(height: Insets.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Text(
                    'Show a QR code here and scan it with the other phone '
                    'to add it to this shop.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium!
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1), Radius.circular(radius)));
    const dash = 6.0, gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}
