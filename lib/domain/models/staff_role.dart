/// Staff permission tiers (SRS §1.3, §2.5.2).
enum StaffRole {
  owner('OWNER', 'Owner / Super Admin'),
  admin('ADMIN', 'Admin'),
  cashier('CASHIER', 'Cashier / Attendant'),
  stockTaker('STOCK_TAKER', 'Stock Taker');

  const StaffRole(this.wire, this.label);
  final String wire;
  final String label;

  static StaffRole fromWire(String value) {
    for (final r in values) {
      if (r.wire == value) return r;
    }
    return StaffRole.cashier;
  }
}

/// Individual access items from the Manage Users "Assign Access" checklist
/// (SRS §2.5.2), grouped by module. The Owner implicitly holds all of them.
enum Permission {
  // SALES
  makeSales('make_sales', 'Make Sales', PermissionModule.sales),
  reverseSales('reverse_sales', 'Reverse Sales', PermissionModule.sales),
  editPrice('edit_price', 'Edit Price', PermissionModule.sales),
  editDiscount('edit_discount', 'Edit Discount', PermissionModule.sales),
  // SETTINGS
  tax('tax', 'Tax', PermissionModule.settings),
  changePin('change_pin', 'Change PIN', PermissionModule.settings),
  changeEmail('change_email', 'Change Email', PermissionModule.settings),
  paymentType('payment_type', 'Payment Type', PermissionModule.settings),
  notification('notification', 'Notification', PermissionModule.settings),
  // ADMINISTRATION
  createEmployee('create_employee', 'Create Employee', PermissionModule.administration),
  editEmployee('edit_employee', 'Edit Employee', PermissionModule.administration),
  deleteEmployee('delete_employee', 'Delete Employee', PermissionModule.administration),
  createStore('create_store', 'Create Store', PermissionModule.administration),
  editStore('edit_store', 'Edit Store', PermissionModule.administration),
  deleteStore('delete_store', 'Delete Store', PermissionModule.administration),
  // INVENTORY MANAGEMENT
  createProduct('create_product', 'Create Product', PermissionModule.inventory),
  editProduct('edit_product', 'Edit Product', PermissionModule.inventory),
  deleteProduct('delete_product', 'Delete Product', PermissionModule.inventory),
  createStockAdjustment('create_stock_adjustment', 'Create Stock Adjustment', PermissionModule.inventory),
  createStockTransfer('create_stock_transfer', 'Create Stock Transfer', PermissionModule.inventory),
  stockCount('stock_count', 'Stock Count', PermissionModule.inventory),
  // PURCHASES
  createPurchase('create_purchase', 'Create Purchase', PermissionModule.purchases),
  reversePurchase('reverse_purchase', 'Reverse Purchase', PermissionModule.purchases),
  // DEBTORS
  viewDebtors('view_debtors', 'View Debtors', PermissionModule.debtors),
  recordReceipt('record_receipt', 'Record Receipt', PermissionModule.debtors),
  // CREDITORS
  viewCreditors('view_creditors', 'View Creditors', PermissionModule.creditors),
  recordPayment('record_payment', 'Record Payment', PermissionModule.creditors),
  // REPORTS
  viewReports('view_reports', 'View Reports', PermissionModule.reports),
  exportReports('export_reports', 'Export Reports (CSV)', PermissionModule.reports);

  const Permission(this.key, this.label, this.module);
  final String key;
  final String label;
  final PermissionModule module;

  static Permission? fromKey(String key) {
    for (final p in values) {
      if (p.key == key) return p;
    }
    return null;
  }

  static List<Permission> inModule(PermissionModule m) =>
      values.where((p) => p.module == m).toList();
}

enum PermissionModule {
  sales('SALES'),
  settings('SETTINGS'),
  administration('ADMINISTRATION'),
  inventory('INVENTORY MANAGEMENT'),
  purchases('PURCHASES'),
  debtors('DEBTORS'),
  creditors('CREDITORS'),
  reports('REPORTS');

  const PermissionModule(this.label);
  final String label;
}

/// Suggested access when a role is picked in Manage Users. The checklist
/// starts from these; the Owner/Admin can adjust before saving.
Set<Permission> defaultPermissionsFor(StaffRole role) => switch (role) {
      StaffRole.owner => Permission.values.toSet(),
      StaffRole.admin => Permission.values
          .where((p) => p != Permission.changeEmail)
          .toSet(),
      StaffRole.cashier => {
          Permission.makeSales,
          Permission.changePin,
          Permission.viewDebtors,
          Permission.recordReceipt,
        },
      StaffRole.stockTaker => {
          Permission.stockCount,
          Permission.createStockAdjustment,
          Permission.changePin,
        },
    };
