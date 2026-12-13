import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/providers.dart';
import 'theme/app_theme.dart';
import 'ui/router.dart';

/// Root widget: theme from Stitch tokens + go_router navigation.
class StockMeshApp extends ConsumerWidget {
  const StockMeshApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'StockMesh',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: router,
      // Any touch anywhere resets the session inactivity clock (FR-LOGIN-12).
      // The app always fills the window; individual screens decide their own
      // layout (grids add columns, forms and receipts stay centred).
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => ref.read(sessionProvider.notifier).touch(),
        child: child,
      ),
    );
  }
}
