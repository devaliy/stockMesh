/// Keys of the synced `settings` table.
abstract final class SettingKeys {
  static const company = 'company';
  static const paymentTypes = 'payment_types';
  static const preferences = 'preferences';

  /// {accountId} — the backend account, needed by any device that starts
  /// an Owner PIN reset or email change.
  static const account = 'account';
}

/// Payment methods / modes offered at checkout (SRS §2.4.7).
enum PaymentType {
  cash('CASH', 'Cash'),
  card('CARD', 'Credit/Debit Card'),
  credit('CREDIT', 'Credit'),
  split('SPLIT', 'Split Payment'),
  part('PART', 'Part Payment');

  const PaymentType(this.wire, this.label);
  final String wire;
  final String label;

  static PaymentType? fromWire(String v) {
    for (final p in values) {
      if (p.wire == v) return p;
    }
    return null;
  }

  /// Methods that actually move money (a split is made of these).
  static const tenders = [cash, card];
}

/// Which payment types are enabled for sales and for purchases.
class PaymentTypesConfig {
  const PaymentTypesConfig({required this.sales, required this.purchases});

  /// SRS FR-PAYMENT-06: Cash on, everything else off.
  static const defaults = PaymentTypesConfig(
    sales: {PaymentType.cash},
    purchases: {PaymentType.cash},
  );

  final Set<PaymentType> sales;
  final Set<PaymentType> purchases;

  factory PaymentTypesConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return defaults;
    Set<PaymentType> read(String key) {
      final list = json[key];
      if (list is! List) return {PaymentType.cash};
      final out = {
        for (final v in list)
          if (v is String && PaymentType.fromWire(v) != null)
            PaymentType.fromWire(v)!,
      };
      // FR-PAYMENT defensive fallback: never zero enabled types.
      return out.isEmpty ? {PaymentType.cash} : out;
    }

    return PaymentTypesConfig(sales: read('sales'), purchases: read('purchases'));
  }

  Map<String, dynamic> toJson() => {
        'sales': [for (final p in PaymentType.values) if (sales.contains(p)) p.wire],
        'purchases': [
          for (final p in PaymentType.values) if (purchases.contains(p)) p.wire
        ],
      };

  PaymentTypesConfig copyWith(
          {Set<PaymentType>? sales, Set<PaymentType>? purchases}) =>
      PaymentTypesConfig(
          sales: sales ?? this.sales, purchases: purchases ?? this.purchases);
}

/// Company profile (SRS §2.4.2). Captured partly at registration and
/// completed later in Company Info.
class CompanyInfo {
  const CompanyInfo({
    required this.businessName,
    required this.email,
    this.address = '',
    this.country = '',
    this.state = '',
    this.city = '',
    this.phone = '',
    this.businessType = '',
    this.businessTypeOther = '',
    this.logoBase64,
    this.currency = '₦',
  });

  final String businessName;
  final String email;
  final String address;
  final String country;
  final String state;
  final String city;
  final String phone;
  final String businessType;
  final String businessTypeOther;

  /// Resized PNG/JPEG logo, base64 — small enough to sync.
  final String? logoBase64;
  final String currency;

  bool get isComplete =>
      businessName.isNotEmpty &&
      email.isNotEmpty &&
      address.isNotEmpty &&
      country.isNotEmpty &&
      state.isNotEmpty &&
      city.isNotEmpty &&
      phone.isNotEmpty &&
      businessType.isNotEmpty;

  factory CompanyInfo.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const CompanyInfo(businessName: '', email: '');
    String s(String k) => (j[k] as String?) ?? '';
    return CompanyInfo(
      businessName: s('businessName'),
      email: s('email'),
      address: s('address'),
      country: s('country'),
      state: s('state'),
      city: s('city'),
      phone: s('phone'),
      businessType: s('businessType'),
      businessTypeOther: s('businessTypeOther'),
      logoBase64: j['logoBase64'] as String?,
      currency: (j['currency'] as String?) ?? '₦',
    );
  }

  Map<String, dynamic> toJson() => {
        'businessName': businessName,
        'email': email,
        'address': address,
        'country': country,
        'state': state,
        'city': city,
        'phone': phone,
        'businessType': businessType,
        'businessTypeOther': businessTypeOther,
        'logoBase64': logoBase64,
        'currency': currency,
      };

  CompanyInfo copyWith({
    String? businessName,
    String? email,
    String? address,
    String? country,
    String? state,
    String? city,
    String? phone,
    String? businessType,
    String? businessTypeOther,
    String? Function()? logoBase64,
    String? currency,
  }) =>
      CompanyInfo(
        businessName: businessName ?? this.businessName,
        email: email ?? this.email,
        address: address ?? this.address,
        country: country ?? this.country,
        state: state ?? this.state,
        city: city ?? this.city,
        phone: phone ?? this.phone,
        businessType: businessType ?? this.businessType,
        businessTypeOther: businessTypeOther ?? this.businessTypeOther,
        logoBase64: logoBase64 != null ? logoBase64() : this.logoBase64,
        currency: currency ?? this.currency,
      );
}

/// Business-wide preferences.
class Preferences {
  const Preferences({this.sessionTimeoutMinutes = 15, this.lowStockAlerts = true});

  final int sessionTimeoutMinutes;
  final bool lowStockAlerts;

  static const timeoutChoices = [5, 10, 15, 30, 60];

  factory Preferences.fromJson(Map<String, dynamic>? j) => Preferences(
        sessionTimeoutMinutes: (j?['sessionTimeoutMinutes'] as int?) ?? 15,
        lowStockAlerts: (j?['lowStockAlerts'] as bool?) ?? true,
      );

  Map<String, dynamic> toJson() => {
        'sessionTimeoutMinutes': sessionTimeoutMinutes,
        'lowStockAlerts': lowStockAlerts,
      };
}

/// Business Type dropdown (SRS §2.4.2).
const businessTypes = [
  'Retail Shop / General Store',
  'Supermarket / Grocery Store',
  'Pharmacy / Chemist',
  'Restaurant / Eatery / Food Vendor',
  'Fashion & Apparel',
  'Electronics & Gadgets',
  'Hardware & Building Materials',
  'Salon, Spa & Beauty Supplies',
  'Bakery & Confectionery',
  'Furniture & Home Furnishings',
  'Automobile Parts & Accessories',
  'Agriculture & Farm Produce',
  'Stationery, Books & Office Supplies',
  'Telecommunications (Phones & Accessories)',
  'Warehouse / Distribution',
  'Other',
];
