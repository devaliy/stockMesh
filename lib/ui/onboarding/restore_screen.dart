import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../settings/backup_flow.dart';
import '../widgets/common.dart';
import 'onboarding_chrome.dart';

/// Onboarding: restore a business from a backup file onto a new phone,
/// which becomes the main phone (Hub).
class RestoreScreen extends ConsumerWidget {
  const RestoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OnboardingScaffold(
      body: SetupCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SetupHeader(
              icon: Icons.settings_backup_restore_rounded,
              title: 'Restore a backup',
              subtitle:
                  'Bring your shop back. Choose a StockMesh backup file '
                  '(.smbk) and enter its password.',
            ),
            PrimaryButton(
              label: 'Choose backup file',
              icon: Icons.folder_open_outlined,
              onPressed: () => restoreFromFile(context, ref),
            ),
            const SizedBox(height: Insets.xxl),
            const InfoRibbon(
              icon: Icons.info_outline_rounded,
              text:
                  'This phone becomes the main phone; other phones will need '
                  'to pair again.',
            ),
          ],
        ),
      ),
    );
  }
}
