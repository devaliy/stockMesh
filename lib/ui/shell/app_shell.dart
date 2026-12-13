import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../sync/engine.dart';
import '../../sync/sync_status.dart';
import '../widgets/common.dart';

/// Signed-in scaffold: bottom nav Sell · Stock · Products · Reports · More.
/// Also owns the inactivity timeout (FR-LOGIN-12) — any touch resets it —
/// and shows sync notices.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  Timer? _idleCheck;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(syncEngineProvider).ensureStarted());
    _idleCheck = Timer.periodic(const Duration(seconds: 15), (_) => _checkIdle());
    // Keyboard and USB barcode-scanner input also counts as activity.
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    ref.read(sessionProvider.notifier).touch();
    return false;
  }

  @override
  void dispose() {
    _idleCheck?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _checkIdle() {
    final minutes =
        ref.read(preferencesProvider).valueOrNull?.sessionTimeoutMinutes ?? 15;
    final session = ref.read(sessionProvider.notifier);
    if (DateTime.now().difference(session.lastActivity) >= Duration(minutes: minutes)) {
      session.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(syncNoticeProvider, (_, message) {
      if (message == null) return;
      showSnack(context, message, error: true);
      ref.read(syncNoticeProvider.notifier).state = null;
    });

    final shell = widget.navigationShell;
    void go(int index) =>
        shell.goBranch(index, initialLocation: index == shell.currentIndex);

    // Wide windows (desktop, tablets) get a side rail instead of a bottom bar.
    final wide = MediaQuery.sizeOf(context).width >= 800;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: go,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: shell),
          ],
        ),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: go,
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

typedef _Dest = ({IconData icon, IconData selectedIcon, String label});

const List<_Dest> _destinations = [
  (icon: Icons.point_of_sale_outlined, selectedIcon: Icons.point_of_sale_rounded, label: 'Sell'),
  (icon: Icons.move_to_inbox_outlined, selectedIcon: Icons.move_to_inbox_rounded, label: 'Stock'),
  (icon: Icons.inventory_2_outlined, selectedIcon: Icons.inventory_2_rounded, label: 'Products'),
  (icon: Icons.insights_outlined, selectedIcon: Icons.insights_rounded, label: 'Reports'),
  (icon: Icons.more_horiz_outlined, selectedIcon: Icons.more_horiz_rounded, label: 'More'),
];
