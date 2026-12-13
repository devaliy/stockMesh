import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/models/business_settings.dart';
import '../widgets/ref_actions.dart';
import 'settings_kit.dart';

/// Business-wide preferences: auto-logout and low-stock alerts.
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider).valueOrNull ?? const Preferences();
    Future<void> save(Preferences p) =>
        saveSetting(context, ref, SettingKeys.preferences, p.toJson());

    return Scaffold(
      appBar: AppBar(title: const Text('Preferences')),
      body: SettingsBody(children: [
        SettingsGroup(title: 'Security', children: [
          SettingsTile(
            icon: Icons.timer_outlined,
            title: 'Log out after inactivity',
            subtitle: 'Return to the PIN screen when the phone is left idle',
            trailing: DropdownButton<int>(
              value: Preferences.timeoutChoices.contains(prefs.sessionTimeoutMinutes)
                  ? prefs.sessionTimeoutMinutes
                  : 15,
              underline: const SizedBox.shrink(),
              items: [
                for (final m in Preferences.timeoutChoices)
                  DropdownMenuItem(value: m, child: Text('$m min')),
              ],
              onChanged: (m) => save(Preferences(
                  sessionTimeoutMinutes: m!, lowStockAlerts: prefs.lowStockAlerts)),
            ),
          ),
        ]),
        SettingsGroup(title: 'Alerts', children: [
          SettingsSwitchTile(
            icon: Icons.inventory_outlined,
            title: 'Low stock alerts',
            subtitle: 'Highlight products at or below their reorder level',
            value: prefs.lowStockAlerts,
            onChanged: (on) => save(Preferences(
                sessionTimeoutMinutes: prefs.sessionTimeoutMinutes, lowStockAlerts: on)),
          ),
        ]),
      ]),
    );
  }
}
