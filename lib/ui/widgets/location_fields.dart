import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';

/// country → state → cities, from `assets/data/locations.json` (a starter
/// dataset: all Nigerian states plus a few other countries).
final locationsProvider =
    FutureProvider<Map<String, Map<String, List<String>>>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/locations.json');
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  return {
    for (final c in decoded.entries)
      c.key: {
        for (final s in (c.value as Map<String, dynamic>).entries)
          s.key: (s.value as List).cast<String>(),
      },
  };
});

class LocationValue {
  const LocationValue({this.country, this.state, this.city});
  final String? country;
  final String? state;
  final String? city;
}

/// Cascading Country → State → City dropdowns (SRS FR-SET-LOCATION-01/02):
/// State stays disabled until a Country is chosen, City until a State is.
class LocationFields extends ConsumerWidget {
  const LocationFields({
    super.key,
    required this.value,
    required this.onChanged,
    this.required = false,
  });

  final LocationValue value;
  final ValueChanged<LocationValue> onChanged;
  final bool required;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(locationsProvider).valueOrNull ?? const {};
    final countries = data.keys.toList()..sort();
    final states = value.country == null
        ? const <String>[]
        : (data[value.country]?.keys.toList() ?? <String>[])..sort();
    final cities = (value.country == null || value.state == null)
        ? const <String>[]
        : (data[value.country]?[value.state] ?? const <String>[]);

    String? need(String? v, String label) =>
        required && (v == null || v.isEmpty) ? '$label is required.' : null;

    List<DropdownMenuItem<String>> items(List<String> values, String? current) => [
          for (final v in {...values, if (current != null) current})
            DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis)),
        ];

    return Column(
      children: [
        DropdownButtonFormField<String>(
          initialValue: value.country,
          isExpanded: true,
          decoration: InputDecoration(labelText: required ? 'Country *' : 'Country'),
          items: items(countries, value.country),
          validator: (v) => need(v, 'Country'),
          onChanged: (v) => onChanged(LocationValue(country: v)),
        ),
        const SizedBox(height: Insets.md),
        DropdownButtonFormField<String>(
          key: ValueKey('state-${value.country}'),
          initialValue: value.state,
          isExpanded: true,
          decoration: InputDecoration(labelText: required ? 'State *' : 'State'),
          items: items(states, value.state),
          validator: (v) => need(v, 'State'),
          onChanged: value.country == null
              ? null
              : (v) => onChanged(LocationValue(country: value.country, state: v)),
        ),
        const SizedBox(height: Insets.md),
        DropdownButtonFormField<String>(
          key: ValueKey('city-${value.country}-${value.state}'),
          initialValue: value.city,
          isExpanded: true,
          decoration: InputDecoration(labelText: required ? 'City *' : 'City'),
          items: items(cities, value.city),
          validator: (v) => need(v, 'City'),
          onChanged: value.state == null
              ? null
              : (v) => onChanged(LocationValue(
                  country: value.country, state: value.state, city: v)),
        ),
      ],
    );
  }
}
