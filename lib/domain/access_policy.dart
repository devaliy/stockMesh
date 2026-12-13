import 'dart:convert';

import '../data/db/database.dart';
import '../data/ref/ref_registry.dart';
import 'models/business_settings.dart';
import 'models/event_type.dart';
import 'models/staff_role.dart';

/// What one staff member is allowed to do. Built from their staff row.
///
/// The same rules run in two places: the UI (to hide what you can't do) and
/// the Hub (to refuse submissions from a client that bypassed the UI).
class StaffAccess {
  StaffAccess(this.staff)
      : role = StaffRole.fromWire(staff.role),
        _permissions = _decodePerms(staff.permissions),
        storeIds = _decodeList(staff.storeIds).toSet();

  final StaffData staff;
  final StaffRole role;
  final Set<Permission> _permissions;
  final Set<String> storeIds;

  String get staffRef => staff.staffRef;
  bool get isOwner => role == StaffRole.owner;
  bool get isAdminOrOwner => role == StaffRole.owner || role == StaffRole.admin;

  bool can(Permission p) => isOwner || _permissions.contains(p);

  Set<Permission> get permissions =>
      isOwner ? Permission.values.toSet() : _permissions;

  /// Owner operates everywhere; others only at their assigned stores.
  bool operatesAt(String storeId) => isOwner || storeIds.contains(storeId);

  static Set<Permission> _decodePerms(String raw) => {
        for (final k in _decodeList(raw))
          if (Permission.fromKey(k) != null) Permission.fromKey(k)!,
      };

  static List<String> _decodeList(String raw) {
    try {
      final v = jsonDecode(raw);
      return v is List ? v.whereType<String>().toList() : const [];
    } on FormatException {
      return const [];
    }
  }

  static String encodeList(Iterable<String> values) =>
      jsonEncode(values.toList());

  static String encodePermissions(Iterable<Permission> perms) =>
      jsonEncode([for (final p in perms) p.key]);
}

/// Rejection reasons shared by the UI and the Hub.
abstract final class PolicyReason {
  static const forbidden = 'FORBIDDEN';
  static const sellingPointRequired = 'SELLING_POINT_REQUIRED';
  static const ownerProtected = 'OWNER_PROTECTED';
  static const selfLockout = 'SELF_LOCKOUT';
  static const unknownStaff = 'UNKNOWN_STAFF';
}

/// Checks whether [actor] may change a reference row from [before] (null =
/// create) to [after]. Returns null when allowed, else a [PolicyReason].
String? checkRefMutation(
  StaffAccess actor,
  String entity,
  Map<String, dynamic>? before,
  Map<String, dynamic> after,
) {
  final creating = before == null;
  bool deactivating(String flag) =>
      before != null && before[flag] == true && after[flag] == false;

  switch (entity) {
    case RefEntityName.product:
      if (creating) return _need(actor, Permission.createProduct);
      if (deactivating('isActive')) return _need(actor, Permission.deleteProduct);
      return _need(actor, Permission.editProduct);

    case RefEntityName.category:
      return actor.isAdminOrOwner ? null : PolicyReason.forbidden;

    case RefEntityName.party:
      if (after['kind'] == 'SUPPLIER') {
        return actor.isAdminOrOwner || actor.can(Permission.createPurchase)
            ? null
            : PolicyReason.forbidden;
      }
      return actor.role == StaffRole.stockTaker ? PolicyReason.forbidden : null;

    case RefEntityName.tax:
      return _need(actor, Permission.tax);

    case RefEntityName.store:
      final wasSelling = before?['isSellingPoint'] == true;
      final nowSelling = after['isSellingPoint'] == true;
      // Only the registration store is a selling point (FR-STORE-02/04/10).
      if (nowSelling && !wasSelling && !(creating && actor.isOwner)) {
        return PolicyReason.forbidden;
      }
      if (wasSelling && (!nowSelling || after['isActive'] == false)) {
        return PolicyReason.sellingPointRequired;
      }
      if (creating) return _need(actor, Permission.createStore);
      if (deactivating('isActive')) return _need(actor, Permission.deleteStore);
      return _need(actor, Permission.editStore);

    case RefEntityName.staff:
      return _checkStaff(actor, before, after);

    case RefEntityName.setting:
      final key = after['key'];
      if (key == SettingKeys.company) {
        return actor.isOwner ? null : PolicyReason.forbidden;
      }
      if (key == SettingKeys.paymentTypes) {
        return _need(actor, Permission.paymentType);
      }
      if (key == SettingKeys.preferences) {
        return actor.isAdminOrOwner || actor.can(Permission.notification)
            ? null
            : PolicyReason.forbidden;
      }
      return actor.isOwner ? null : PolicyReason.forbidden;
  }
  return PolicyReason.forbidden;
}

String? _checkStaff(
    StaffAccess actor, Map<String, dynamic>? before, Map<String, dynamic> after) {
  final targetRef = after['staffRef'];
  final isSelf = targetRef == actor.staffRef;
  final beforeRole = before?['role'];
  final afterRole = after['role'];

  // Creating an Owner is never allowed; the Owner exists from registration.
  if (before == null && afterRole == StaffRole.owner.wire) {
    return PolicyReason.ownerProtected;
  }

  if (isSelf && before != null) {
    // Self-service: My Account (PIN, own email). Nothing else may change.
    const selfEditable = {'pinHash', 'email', 'updatedAt', 'refVersion'};
    for (final key in after.keys) {
      if (selfEditable.contains(key)) continue;
      if (jsonEncode(before[key]) != jsonEncode(after[key])) {
        return PolicyReason.selfLockout;
      }
    }
    if (before['pinHash'] != after['pinHash'] &&
        !actor.can(Permission.changePin)) {
      return PolicyReason.forbidden;
    }
    if (before['email'] != after['email'] &&
        !actor.can(Permission.changeEmail)) {
      return PolicyReason.forbidden;
    }
    return null;
  }

  // Nobody but the Owner touches the Owner account (FR-USER-13).
  if (beforeRole == StaffRole.owner.wire || afterRole == StaffRole.owner.wire) {
    return PolicyReason.ownerProtected;
  }
  // An Admin cannot create or promote to Admin (FR-USER-05).
  if (actor.role == StaffRole.admin &&
      afterRole == StaffRole.admin.wire &&
      beforeRole != StaffRole.admin.wire) {
    return PolicyReason.forbidden;
  }
  if (before == null) return _need(actor, Permission.createEmployee);
  if (before['isDeleted'] == false && after['isDeleted'] == true) {
    return _need(actor, Permission.deleteEmployee);
  }
  return _need(actor, Permission.editEmployee);
}

String? _need(StaffAccess actor, Permission p) =>
    actor.can(p) ? null : PolicyReason.forbidden;

/// Permission needed to author an event of [type].
Permission permissionForEvent(StockEventType type) => switch (type) {
      StockEventType.sale || StockEventType.saleReceipt => Permission.makeSales,
      StockEventType.saleReturn ||
      StockEventType.saleReversal =>
        Permission.reverseSales,
      StockEventType.purchase ||
      StockEventType.receive ||
      StockEventType.purchaseReceipt =>
        Permission.createPurchase,
      StockEventType.purchaseReturn ||
      StockEventType.purchaseReversal =>
        Permission.reversePurchase,
      StockEventType.transferIn ||
      StockEventType.transferOut =>
        Permission.createStockTransfer,
      StockEventType.adjust ||
      StockEventType.damage =>
        Permission.createStockAdjustment,
      StockEventType.countAdjust => Permission.stockCount,
      StockEventType.debtorReceipt => Permission.recordReceipt,
      StockEventType.creditorPayment => Permission.recordPayment,
    };

/// Human-readable text for a policy/sync rejection reason.
String describeReason(String reason) => switch (reason) {
      PolicyReason.forbidden => "You don't have permission to do that.",
      PolicyReason.sellingPointRequired =>
        'The business must always keep its selling point.',
      PolicyReason.ownerProtected =>
        'The Owner account can only be changed by the Owner.',
      PolicyReason.selfLockout => "You can't change your own role or access.",
      PolicyReason.unknownStaff => 'Unknown staff member.',
      _ => 'The change was refused ($reason).',
    };
