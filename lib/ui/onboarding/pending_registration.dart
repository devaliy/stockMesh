import 'dart:convert';

import '../../account/account_api.dart';
import '../../data/db/daos/app_state_dao.dart';
import '../../data/db/database.dart';

/// A registration waiting for its OTP. Persisted so closing the app or
/// losing signal mid-verification resumes at the OTP screen while the code
/// is still valid (SRS "App closed or interrupted mid-verification").
/// Holds the PIN's salted hash only.
class PendingRegistration {
  const PendingRegistration({
    required this.deviceId,
    required this.firstName,
    required this.lastName,
    required this.businessName,
    required this.storeName,
    required this.email,
    required this.phone,
    required this.pinHash,
    required this.ticket,
    this.logoBase64,
  });

  final String deviceId;
  final String firstName;
  final String lastName;
  final String businessName;
  final String storeName;
  final String email;
  final String phone;
  final String pinHash;
  final OtpTicket ticket;
  final String? logoBase64;

  PendingRegistration withTicket(OtpTicket t) => PendingRegistration(
    deviceId: deviceId,
    firstName: firstName,
    lastName: lastName,
    businessName: businessName,
    storeName: storeName,
    email: email,
    phone: phone,
    pinHash: pinHash,
    ticket: t,
    logoBase64: logoBase64,
  );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'firstName': firstName,
    'lastName': lastName,
    'businessName': businessName,
    'storeName': storeName,
    'email': email,
    'phone': phone,
    'pinHash': pinHash,
    'ticket': ticket.toJson(),
    'logoBase64': logoBase64,
  };

  factory PendingRegistration.fromJson(Map<String, dynamic> j) =>
      PendingRegistration(
        deviceId: j['deviceId'] as String,
        firstName: j['firstName'] as String,
        lastName: j['lastName'] as String,
        businessName: j['businessName'] as String,
        storeName: j['storeName'] as String,
        email: j['email'] as String,
        phone: j['phone'] as String,
        pinHash: j['pinHash'] as String,
        ticket: OtpTicket.fromJson(j['ticket'] as Map<String, dynamic>),
        logoBase64: j['logoBase64'] as String?,
      );

  static Future<PendingRegistration?> load(AppDatabase db) async {
    final raw = await db.appStateDao.get(StateKeys.pendingRegistration);
    if (raw == null) return null;
    try {
      final p = PendingRegistration.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      if (DateTime.now().isAfter(p.ticket.expiresAt)) {
        await clear(db); // expired → back to the start of the form
        return null;
      }
      return p;
    } catch (_) {
      await clear(db);
      return null;
    }
  }

  Future<void> save(AppDatabase db) =>
      db.appStateDao.set(StateKeys.pendingRegistration, jsonEncode(toJson()));

  static Future<void> clear(AppDatabase db) =>
      db.appStateDao.remove(StateKeys.pendingRegistration);
}
