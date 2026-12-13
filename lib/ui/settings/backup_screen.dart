import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/db/daos/app_state_dao.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/file_export.dart';
import 'backup_flow.dart';
import 'settings_kit.dart';

final _lastBackupProvider = StreamProvider<int?>((ref) => ref
    .watch(databaseProvider)
    .appStateDao
    .watch(StateKeys.lastBackupAt)
    .map((v) => v == null ? null : int.tryParse(v)));

/// Backup & restore. Backup: password-encrypted file via the share sheet.
/// Restore: replaces everything on this phone and re-seats it as the Hub.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;

  Future<void> _backupNow() async {
    final password = await askBackupPassword(context, confirm: true);
    if (password == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(backupServiceProvider).createBackup(password);
      final stamp = DateFormat('yyyy-MM-dd-HHmm').format(DateTime.now());
      if (!mounted) return;
      await exportFile(context,
          bytes: bytes,
          fileName: 'stockmesh-backup-$stamp.smbk',
          mimeType: 'application/octet-stream',
          subject: 'StockMesh backup $stamp');
    } catch (e) {
      if (mounted) showSnack(context, 'Backup failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final ok = await confirmAction(context,
        title: 'Restore from backup?',
        message: 'Everything currently on this phone will be replaced by the '
            'backup, and this phone becomes the main phone. Other phones must '
            'be paired again afterwards.',
        confirmLabel: 'Replace everything');
    if (!ok || !mounted) return;
    await restoreFromFile(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StockMeshTokens.of(context);
    final lastBackup = ref.watch(_lastBackupProvider).valueOrNull;
    final isHub = ref.watch(bootstrapProvider).valueOrNull?.isHub ?? false;
    final overdue = lastBackup == null ||
        DateTime.now().millisecondsSinceEpoch - lastBackup >
            const Duration(days: 7).inMilliseconds;

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & restore')),
      body: SettingsBody(
        children: [
          if (overdue) ...[
            SettingsNotice(
              icon: Icons.warning_amber_rounded,
              tone: NoticeTone.warning,
              title: lastBackup == null ? 'No backup yet' : 'Backup overdue',
              message: lastBackup == null
                  ? 'No backup yet. If this phone is lost, the '
                      'business records go with it.'
                  : 'Last backup was over a week ago.',
            ),
            const SizedBox(height: Insets.xxl),
          ],
          SettingsGroup(title: 'Data & backup', children: [
            SettingsTile(
              icon: Icons.cloud_download_outlined,
              title: 'Back up now',
              subtitle: lastBackup == null
                  ? 'Encrypted with a password you choose'
                  : 'Last backup ${DateFormat('d MMM, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(lastBackup))}',
              trailing: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!overdue)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: Insets.sm),
                            decoration: BoxDecoration(
                                color: tokens.success, shape: BoxShape.circle),
                          ),
                        Icon(Icons.chevron_right_rounded,
                            color: theme.colorScheme.onSurfaceVariant),
                      ],
                    ),
              onTap: _busy ? null : _backupNow,
            ),
            if (isHub)
              SettingsTile(
                icon: Icons.settings_backup_restore_rounded,
                destructive: true,
                title: 'Restore a backup',
                subtitle: 'Replaces everything on this phone',
                onTap: _busy ? null : _restore,
              ),
          ]),
          SettingsNotice(
            icon: Icons.tips_and_updates_outlined,
            title: 'Keep a copy off this phone',
            message: 'Back up weekly. Send the file to WhatsApp (message '
                'yourself), Google Drive, or a computer: anywhere outside '
                'this phone. Without the password the file cannot be '
                'opened.',
          ),
        ],
      ),
    );
  }
}
