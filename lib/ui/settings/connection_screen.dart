import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/daos/app_state_dao.dart';
import '../../data/providers.dart';
import '../../sync/sync_status.dart';
import '../../sync/transport/ws_transport.dart';
import '../../theme/app_theme.dart';
import '../widgets/sync_status_pill.dart';
import 'settings_kit.dart';

final _localIpProvider = FutureProvider<String?>((ref) => WsServer.localIpv4());

final _hubIpProvider = StreamProvider<String?>((ref) =>
    ref.watch(databaseProvider).appStateDao.watch(StateKeys.hubLastKnownIp));

/// Settings → Connection. Hub: server status + this phone's address.
/// Client: where the Hub was last seen, manual IP entry (discovery
/// fallback §5), and the OEM task-killer troubleshooting text (§9).
class ConnectionScreen extends ConsumerWidget {
  const ConnectionScreen({super.key});

  Future<void> _editIp(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController(
        text: ref.read(_hubIpProvider).valueOrNull ?? '');
    final entered = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hub IP address'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'e.g. 192.168.43.1'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (entered != null && entered.isNotEmpty) {
      await ref
          .read(databaseProvider)
          .appStateDao
          .set(StateKeys.hubLastKnownIp, entered);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Saved — the app will try this address on reconnect')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    final bootstrap = ref.watch(bootstrapProvider).valueOrNull;
    final isHub = bootstrap?.isHub ?? false;
    final pill = ref.watch(syncPillProvider);
    final pending = ref.watch(pendingCountProvider).valueOrNull ?? 0;
    final hubIp = ref.watch(_hubIpProvider).valueOrNull;
    final pendingText = pending > 0
        ? '$pending change${pending == 1 ? '' : 's'} waiting to sync — selling still works'
        : 'Everything is synced';

    final ipTile = SettingsTile(
      onTap: () => _editIp(context, ref),
      icon: Icons.edit_location_alt_outlined,
      title: 'Hub IP address',
      subtitleWidget: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          hubIp ?? 'Not set — tap to enter manually',
          style: theme.textTheme.bodySmall!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: tabularFigures),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Connection'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: Insets.lg),
            child: Center(child: SyncStatusPill()),
          ),
        ],
      ),
      body: SettingsBody(
        children: [
          if (isHub) ...[
            SettingsGroup(title: 'Hub server', children: [
              SettingsTile(
                icon: Icons.dns_rounded,
                title: 'Hub server',
                subtitle: 'Listening on port 47800',
                trailing: StatusChip(
                  label: 'Running',
                  foreground: tokens.onSuccessContainer,
                  background: tokens.successContainer,
                ),
              ),
              SettingsTile(
                icon: Icons.wifi_rounded,
                title: 'This phone\'s address',
                subtitleWidget: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    ref.watch(_localIpProvider).valueOrNull ??
                        'No Wi-Fi address found',
                    style: theme.textTheme.bodySmall!.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: tabularFigures),
                  ),
                ),
              ),
              SettingsTile(
                icon: Icons.devices_rounded,
                title: 'Connected devices',
                trailing: Text(
                  '${ref.watch(connectedDeviceCountProvider)}',
                  style: theme.textTheme.titleMedium!
                      .copyWith(fontFeatures: tabularFigures),
                ),
              ),
            ]),
          ] else if (pill == SyncPillState.offline) ...[
            _HubNotFoundCard(
              pendingText: pendingText,
              hubIp: hubIp,
              onEnterIp: () => _editIp(context, ref),
            ),
            const SizedBox(height: Insets.xxl),
          ] else ...[
            SettingsGroup(title: 'Status', children: [
              SettingsTile(
                leading: SettingsIconTile(
                  pill == SyncPillState.live
                      ? Icons.check_circle_rounded
                      : Icons.sync_rounded,
                  color: pill == SyncPillState.live
                      ? tokens.success
                      : tokens.warning,
                  background: pill == SyncPillState.live
                      ? tokens.successContainer
                      : tokens.warningContainer,
                ),
                title: pill == SyncPillState.live
                    ? 'Connected to the Hub'
                    : 'Syncing…',
                subtitle: pendingText,
              ),
              ipTile,
            ]),
            const SettingsCaption('Hub unreachable?'),
            const _TroubleshootingTips(),
            const SizedBox(height: Insets.xxl),
          ],
          SettingsNotice(
            icon: Icons.lock_outline_rounded,
            tone: NoticeTone.success,
            message: 'All data stays inside your shop\'s network. StockMesh '
                'never uses the internet.',
          ),
        ],
      ),
    );
  }
}

/// The four troubleshooting steps, as tip cards (two columns when wide).
class _TroubleshootingTips extends StatelessWidget {
  const _TroubleshootingTips();

  static const _tips = <(IconData, String, String)>[
    (
      Icons.wifi_find_rounded,
      'Same Wi-Fi',
      'Make sure both phones are on the same Wi-Fi or the Hub\'s hotspot.',
    ),
    (
      Icons.phone_android_rounded,
      'Keep the Hub app open',
      'Open StockMesh on the main phone — its screen can be off, but the '
          'app must not be force-closed.',
    ),
    (
      Icons.battery_saver_rounded,
      'Battery settings',
      'Some phones (Xiaomi, Oppo, Vivo, Huawei, Tecno, Infinix) aggressively '
          'kill background apps. On the main phone, open its battery settings '
          'and set StockMesh to "No restrictions" / "Don\'t optimize", and '
          'lock the app in the recent-apps list.',
    ),
    (
      Icons.pin_outlined,
      'Enter the address',
      'As a last resort, read the Wi-Fi IP on the main phone '
          '(More → Connection) and type it in here.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget tip((IconData, String, String) t) => Container(
          padding: const EdgeInsets.all(Insets.lg),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(Corners.xl),
            border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(t.$1, color: scheme.primary),
              const SizedBox(width: Insets.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.$2,
                        style: theme.textTheme.labelSmall!.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(t.$3,
                        style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 13, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
        );

    return LayoutBuilder(builder: (context, c) {
      final twoCol = c.maxWidth >= 560;
      if (!twoCol) {
        return Column(children: [
          for (var i = 0; i < _tips.length; i++) ...[
            if (i > 0) const SizedBox(height: Insets.md),
            tip(_tips[i]),
          ],
        ]);
      }
      final w = (c.maxWidth - Insets.md) / 2;
      return Wrap(
        spacing: Insets.md,
        runSpacing: Insets.md,
        children: [for (final t in _tips) SizedBox(width: w, child: tip(t))],
      );
    });
  }
}

/// Client cannot reach the Hub (Stitch `offline_hub_not_found`): large card
/// with a disconnected badge, explanation, tips and the manual-IP action.
class _HubNotFoundCard extends StatelessWidget {
  const _HubNotFoundCard({
    required this.pendingText,
    required this.hubIp,
    required this.onEnterIp,
  });

  final String pendingText;
  final String? hubIp;
  final VoidCallback onEnterIp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(Insets.xxl),
      child: Column(
        children: [
          SizedBox(
            width: 144,
            height: 144,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.errorContainer.withValues(alpha: 0.35),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.router_outlined,
                        size: 64, color: scheme.onSurfaceVariant),
                  ),
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Transform.rotate(
                    angle: 0.2,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: scheme.error,
                        borderRadius: BorderRadius.circular(Corners.xl),
                        boxShadow: [
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: 0.15),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(Icons.portable_wifi_off_rounded,
                          color: scheme.onError, size: 26),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.xxl),
          Text('Hub unreachable',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium),
          const SizedBox(height: Insets.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              'This phone can\'t find the main phone right now. Make sure it '
              'is nearby and on the same Wi-Fi. You can keep selling — '
              'changes sync automatically once the Hub is back.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge!.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.85)),
            ),
          ),
          const SizedBox(height: Insets.xxl),
          const _TroubleshootingTips(),
          const SizedBox(height: Insets.xxl),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
              onPressed: onEnterIp,
              icon: const Icon(Icons.edit_location_alt_outlined),
              label: Text(hubIp == null
                  ? 'Enter Hub IP address'
                  : 'Change Hub IP address'),
            ),
          ),
          const SizedBox(height: Insets.xxl),
          const Divider(),
          const SizedBox(height: Insets.lg),
          DefaultTextStyle.merge(
            style: theme.textTheme.labelSmall!.copyWith(
                color: scheme.onSurfaceVariant, fontFeatures: tabularFigures),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Insets.lg,
              runSpacing: Insets.sm,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          color: scheme.error, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: Insets.sm),
                    Flexible(child: Text(pendingText)),
                  ],
                ),
                Text('Last known Hub: ${hubIp ?? 'not set'}'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
