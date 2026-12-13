import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/backup_service.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';

/// Asks for a backup password. With [confirm], asks twice and enforces the
/// minimum length (creating); otherwise once (restoring).
Future<String?> askBackupPassword(BuildContext context, {required bool confirm}) {
  final key = GlobalKey<FormState>();
  final pw = TextEditingController();
  final again = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(confirm ? 'Protect this backup' : 'Backup password'),
      content: Form(
        key: key,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (confirm)
            const Padding(
              padding: EdgeInsets.only(bottom: Insets.md),
              child: Text(
                  'Choose a password. You will need it to restore. It cannot be recovered if forgotten.'),
            ),
          TextFormField(
            controller: pw,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Password'),
            validator: (v) => confirm && (v ?? '').length < BackupService.minPasswordLength
                ? 'At least ${BackupService.minPasswordLength} characters.'
                : (v ?? '').isEmpty
                    ? 'Enter the password.'
                    : null,
          ),
          if (confirm) ...[
            const SizedBox(height: Insets.md),
            TextFormField(
              controller: again,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm password'),
              validator: (v) => v != pw.text ? 'Passwords do not match.' : null,
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(ctx, pw.text);
          },
          child: const Text('Continue'),
        ),
      ],
    ),
  ).whenComplete(() {
    pw.dispose();
    again.dispose();
  });
}

/// Pick a backup file, ask its password, and replace this phone's data.
/// Returns the restored business name, or null when nothing happened.
Future<String?> restoreFromFile(BuildContext context, WidgetRef ref) async {
  final FilePickerResult? picked;
  try {
    picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
  } catch (_) {
    if (context.mounted) showSnack(context, 'Could not open files.', error: true);
    return null;
  }
  final data = picked?.files.firstOrNull?.bytes;
  if (data == null || !context.mounted) return null;
  final password = await askBackupPassword(context, confirm: false);
  if (password == null || !context.mounted) return null;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: Insets.lg),
          Expanded(child: Text('Restoring…')),
        ]),
      ),
    ),
  );
  final result = await ref
      .read(backupServiceProvider)
      .restoreBackup(Uint8List.fromList(data), password);
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  if (!context.mounted) return null;
  return result.when(
    ok: (business) {
      ref.read(sessionProvider.notifier).signOut();
      ref.invalidate(bootstrapProvider);
      showSnack(context,
          business.isEmpty ? 'Backup restored' : '$business restored. This phone is now the main phone.');
      return business;
    },
    err: (m) {
      showSnack(context, m, error: true);
      return null;
    },
  );
}
