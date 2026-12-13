import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/models/business_settings.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/location_fields.dart';
import '../widgets/logo_picker.dart';
import '../widgets/ref_actions.dart';
import '../widgets/validators.dart';
import 'email_change_flow.dart';
import 'settings_kit.dart';

/// Company profile (Owner only, SRS §2.4.2).
class CompanyInfoScreen extends ConsumerStatefulWidget {
  const CompanyInfoScreen({super.key});

  @override
  ConsumerState<CompanyInfoScreen> createState() => _CompanyInfoScreenState();
}

class _CompanyInfoScreenState extends ConsumerState<CompanyInfoScreen> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _typeOther = TextEditingController();
  LocationValue _location = const LocationValue();
  String? _type;
  String? _logo;
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _typeOther]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(CompanyInfo c) {
    _name.text = c.businessName;
    _phone.text = c.phone;
    _address.text = c.address;
    _typeOther.text = c.businessTypeOther;
    _location = LocationValue(
      country: c.country.isEmpty ? null : c.country,
      state: c.state.isEmpty ? null : c.state,
      city: c.city.isEmpty ? null : c.city,
    );
    _type = c.businessType.isEmpty ? null : c.businessType;
    _logo = c.logoBase64;
    _loaded = true;
  }

  Future<void> _save(CompanyInfo current) async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final next = current.copyWith(
      businessName: _name.text.trim(),
      phone: Validators.normalizePhone(_phone.text),
      address: _address.text.trim(),
      country: _location.country ?? '',
      state: _location.state ?? '',
      city: _location.city ?? '',
      businessType: _type ?? '',
      businessTypeOther: _type == 'Other' ? _typeOther.text.trim() : '',
      logoBase64: () => _logo,
    );
    await saveSetting(context, ref, SettingKeys.company, next.toJson(),
        success: 'Company info saved');
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final company = ref.watch(companyProvider).valueOrNull;
    if (company == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_loaded) _fill(company);

    return Scaffold(
      appBar: AppBar(title: const Text('Company info')),
      body: Form(
        key: _key,
        child: SettingsBody(
          children: [
            SettingsCard(
              padding: const EdgeInsets.all(Insets.xxl),
              child: Center(
                child: LogoPicker(
                    value: _logo, onChanged: (v) => setState(() => _logo = v)),
              ),
            ),
            const SizedBox(height: Insets.xxl),
            SettingsFormSection(title: 'Business profile', children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Business name *'),
                validator: (v) => Validators.text(v, label: 'Business name'),
              ),
              DropdownButtonFormField<String>(
                initialValue: businessTypes.contains(_type) ? _type : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Business type *'),
                items: [
                  for (final t in businessTypes)
                    DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)),
                ],
                validator: (v) => v == null ? 'Business type is required.' : null,
                onChanged: (v) => setState(() => _type = v),
              ),
              if (_type == 'Other')
                TextFormField(
                  controller: _typeOther,
                  decoration: const InputDecoration(labelText: 'Describe your business *'),
                  validator: (v) => Validators.text(v, label: 'Business type', max: 50),
                ),
            ]),
            SettingsGroup(title: 'Contact', children: [
              SettingsTile(
                icon: Icons.email_outlined,
                title: 'Email',
                subtitle: company.email,
                trailing: TextButton(
                  onPressed: () => startOwnerEmailChange(context, ref),
                  child: const Text('Change'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Insets.lg),
                child: TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone number *'),
                  validator: Validators.phone,
                ),
              ),
            ]),
            SettingsFormSection(title: 'Location', children: [
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Address *'),
                validator: Validators.address,
              ),
              LocationFields(
                value: _location,
                required: true,
                onChanged: (v) => setState(() => _location = v),
              ),
            ]),
            PrimaryButton(
                label: 'Save', busy: _saving, onPressed: () => _save(company)),
          ],
        ),
      ),
    );
  }
}
