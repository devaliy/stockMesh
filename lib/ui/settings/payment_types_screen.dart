import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/models/business_settings.dart';
import '../widgets/common.dart';
import '../widgets/ref_actions.dart';
import 'settings_kit.dart';

/// Which payment types are offered for sales and for purchases. At least
/// one stays on in each list (FR-PAYMENT).
class PaymentTypesScreen extends ConsumerWidget {
  const PaymentTypesScreen({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref,
      PaymentTypesConfig config, bool sales, PaymentType p, bool on) async {
    final set = {...(sales ? config.sales : config.purchases)};
    on ? set.add(p) : set.remove(p);
    if (set.isEmpty) {
      showSnack(context, 'At least one payment type must stay on.', error: true);
      return;
    }
    final next =
        sales ? config.copyWith(sales: set) : config.copyWith(purchases: set);
    await saveSetting(context, ref, SettingKeys.paymentTypes, next.toJson());
  }

  static IconData _icon(PaymentType p) => switch (p) {
        PaymentType.cash => Icons.payments_outlined,
        PaymentType.card => Icons.credit_card_rounded,
        PaymentType.credit => Icons.schedule_rounded,
        PaymentType.split => Icons.call_split_rounded,
        PaymentType.part => Icons.pie_chart_outline_rounded,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config =
        ref.watch(paymentTypesProvider).valueOrNull ?? PaymentTypesConfig.defaults;

    Widget section(String title, bool sales) {
      final set = sales ? config.sales : config.purchases;
      return SettingsGroup(title: title, children: [
        for (final p in PaymentType.values)
          SettingsSwitchTile(
            icon: _icon(p),
            title: p.label,
            subtitle: switch (p) {
              PaymentType.cash || PaymentType.card => 'Paid in full',
              PaymentType.credit => sales
                  ? 'Customer pays later (shows in Debtors)'
                  : 'Pay the supplier later (shows in Creditors)',
              PaymentType.split => 'Part cash, part card',
              PaymentType.part => 'Some now, the rest owed',
            },
            value: set.contains(p),
            onChanged: set.length == 1 && set.contains(p)
                ? null // the last enabled type cannot be turned off
                : (on) => _toggle(context, ref, config, sales, p, on),
          ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Payment types')),
      body: SettingsBody(children: [
        section('Sales', true),
        section('Purchases', false),
      ]),
    );
  }
}
