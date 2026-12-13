/// Client side of the StockMesh account backend.
///
/// The backend's only job is proving that the business owner controls an
/// email address (registration, Owner PIN reset, email change). It never
/// sees PINs, stock or sales — those stay on the shop's devices.
///
/// The HTTP contract is documented in `docs/API_CONTRACT.md`. Until the
/// backend exists, [MockAccountApi] (demo mode) implements the same rules
/// locally.
library;

/// Failure categories the UI distinguishes.
enum AccountErrorCode {
  network,
  emailTaken,
  emailNotFound,
  invalidOtp,
  otpExpired,
  tooManyAttempts,
  tooManyResends,
  resendCooldown,
  notFound,
  server,
}

class AccountApiException implements Exception {
  const AccountApiException(this.code, {this.retryAfter, this.message});

  final AccountErrorCode code;

  /// When the caller may try again (lockouts, rate limits).
  final Duration? retryAfter;
  final String? message;

  @override
  String toString() => 'AccountApiException($code, $message)';
}

/// An OTP that has been sent: what the OTP screen needs to show.
class OtpTicket {
  const OtpTicket({
    required this.requestId,
    required this.maskedEmail,
    required this.expiresAt,
    required this.resendAvailableAt,
    required this.resendsLeft,
  });

  final String requestId;
  final String maskedEmail;
  final DateTime expiresAt;
  final DateTime resendAvailableAt;
  final int resendsLeft;

  Map<String, dynamic> toJson() => {
        'requestId': requestId,
        'maskedEmail': maskedEmail,
        'expiresAt': expiresAt.millisecondsSinceEpoch,
        'resendAvailableAt': resendAvailableAt.millisecondsSinceEpoch,
        'resendsLeft': resendsLeft,
      };

  factory OtpTicket.fromJson(Map<String, dynamic> j) => OtpTicket(
        requestId: j['requestId'] as String,
        maskedEmail: j['maskedEmail'] as String,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(j['expiresAt'] as int),
        resendAvailableAt:
            DateTime.fromMillisecondsSinceEpoch(j['resendAvailableAt'] as int),
        resendsLeft: j['resendsLeft'] as int,
      );
}

/// What registration sends to the backend. Deliberately no PIN.
class RegistrationRequest {
  const RegistrationRequest({
    required this.firstName,
    required this.lastName,
    required this.businessName,
    required this.storeName,
    required this.email,
    required this.phone,
    required this.deviceId,
  });

  final String firstName;
  final String lastName;
  final String businessName;
  final String storeName;
  final String email;
  final String phone;
  final String deviceId;

  Map<String, dynamic> toJson() => {
        'first_name': firstName,
        'last_name': lastName,
        'business_name': businessName,
        'store_name': storeName,
        'email': email,
        'phone': phone,
        'device_id': deviceId,
      };
}

abstract interface class AccountApi {
  /// True for the local demo implementation.
  bool get isDemo;

  /// Creates a pending account and emails a 6-digit OTP (FR-REG-06).
  Future<OtpTicket> startRegistration(RegistrationRequest request);
  Future<OtpTicket> resendRegistrationOtp(String requestId);

  /// Confirms the account; returns the backend account id (FR-REG-13).
  Future<String> verifyRegistration(String requestId, String otp);

  /// Emails an OTP to the account's registered address (FR-PINRESET-08).
  Future<OtpTicket> startPinReset({required String accountId, required String email});
  Future<OtpTicket> resendPinResetOtp(String requestId);
  Future<void> verifyPinReset(String requestId, String otp);

  /// Emails an OTP to a new address before it replaces the old one
  /// (FR-COMPANY-05).
  Future<OtpTicket> startEmailChange(
      {required String accountId, required String newEmail});
  Future<OtpTicket> resendEmailChangeOtp(String requestId);
  Future<void> verifyEmailChange(String requestId, String otp);
}

/// `j***@example.com` (FR-REG-07).
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  return '${email[0]}***${email.substring(at)}';
}

/// User-facing message for an API failure.
String describeAccountError(AccountApiException e) {
  String wait() {
    final d = e.retryAfter;
    if (d == null) return 'later';
    if (d.inMinutes >= 1) return 'in ${d.inMinutes + (d.inSeconds % 60 > 0 ? 1 : 0)} min';
    return 'in ${d.inSeconds}s';
  }

  return switch (e.code) {
    AccountErrorCode.network =>
      'An internet connection is required. Please connect and try again.',
    AccountErrorCode.emailTaken =>
      'This email is already registered. Please log in or use a different email.',
    AccountErrorCode.emailNotFound =>
      "We couldn't find an account with that email.",
    AccountErrorCode.invalidOtp => 'Incorrect code. Please try again.',
    AccountErrorCode.otpExpired => 'This code has expired. Request a new one.',
    AccountErrorCode.tooManyAttempts =>
      'Too many incorrect codes. Try again ${wait()}.',
    AccountErrorCode.tooManyResends =>
      'Too many codes requested. Try again ${wait()}.',
    AccountErrorCode.resendCooldown => 'Please wait before requesting a new code.',
    AccountErrorCode.notFound =>
      'This request has expired. Please start again.',
    AccountErrorCode.server =>
      "We couldn't send the email right now. Please retry.",
  };
}
