import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import 'receipt_form.dart';

/// Checkout for the current cart, at the selling-point store.
class CheckoutScreen extends ConsumerWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(sellingStoreProvider);
    return store.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (s) => s == null
          ? Scaffold(
              appBar: AppBar(title: const Text('Checkout')),
              body: const Center(
                  child: Text('Waiting for the shop details to sync.')),
            )
          : ReceiptForm(isSale: true, storeId: s.id),
    );
  }
}
