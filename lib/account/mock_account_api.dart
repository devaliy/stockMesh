import 'dart:math';

import '../core/ids.dart';
import 'account_api.dart';

/// Local stand-in for the account backend (demo mode).
///
/// Implements the SRS rules exactly so the app's flows can be built and
/// tested before the server exists: 6-digit OTPs valid for 10 minutes, 5
/// wrong attempts per code then a 15-minute lock, 60-second resend cooldown,
/// at most 5 resends in a rolling 30 minutes.
///
/// No email is sent. Every code is [demoCode] so testers can proceed; the
/// OTP screen shows a "Demo mode" hint.
class MockAccountApi implements AccountApi {
  MockAccountApi({
    DateTime Function()? clock,
    this.demoCode = '123456',
    this.latency = const Duration(milliseconds: 400),
  }) : _now = clock ?? DateTime.now;

  final DateTime Function() _now;
  final String demoCode;

  /// Simulated network delay, so loading states show in demo mode.
  final Duration latency;

  static const otpLifetime = Duration(minutes: 10);
  static const resendCooldown = Duration(seconds: 60);
  static const resendWindow = Duration(minutes: 30);
  static const maxResends = 5;
  static const maxAttempts = 5;
  static const attemptLock = Duration(minutes: 15);

  /// Addresses treated as already registered (plus any registered here).
  final Set<String> _registeredEmails = {'taken@example.com'};
  final Map<String, _Request> _requests = {};

  @override
  bool get isDemo => true;

  Future<void> _latency() => Future<void>.delayed(latency);

  OtpTicket _issue(_Request r) {
    final now = _now();
    r.code = demoCode;
    r.sentAt = now;
    r.attempts = 0;
    return OtpTicket(
      requestId: r.id,
      maskedEmail: maskEmail(r.email),
      expiresAt: now.add(otpLifetime),
      resendAvailableAt: now.add(resendCooldown),
      resendsLeft: maxResends - r.resendsInWindow(now),
    );
  }

  _Request _get(String id) {
    final r = _requests[id];
    if (r == null) throw const AccountApiException(AccountErrorCode.notFound);
    return r;
  }

  OtpTicket _resend(String id) {
    final r = _get(id);
    final now = _now();
    if (now.isBefore(r.sentAt.add(resendCooldown))) {
      throw AccountApiException(AccountErrorCode.resendCooldown,
          retryAfter: r.sentAt.add(resendCooldown).difference(now));
    }
    if (r.resendsInWindow(now) >= maxResends) {
      final oldest = r.resends.first;
      throw AccountApiException(AccountErrorCode.tooManyResends,
          retryAfter: oldest.add(resendWindow).difference(now));
    }
    r.resends.add(now);
    return _issue(r); // the previous code is now invalid
  }

  void _verify(String id, String otp) {
    final r = _get(id);
    final now = _now();
    if (r.lockedUntil != null && now.isBefore(r.lockedUntil!)) {
      throw AccountApiException(AccountErrorCode.tooManyAttempts,
          retryAfter: r.lockedUntil!.difference(now));
    }
    if (now.isAfter(r.sentAt.add(otpLifetime))) {
      throw const AccountApiException(AccountErrorCode.otpExpired);
    }
    if (otp != r.code) {
      r.attempts++;
      if (r.attempts >= maxAttempts) {
        r.lockedUntil = now.add(attemptLock);
        r.attempts = 0;
        throw const AccountApiException(AccountErrorCode.tooManyAttempts,
            retryAfter: attemptLock);
      }
      throw const AccountApiException(AccountErrorCode.invalidOtp);
    }
    r.code = null; // single use
    _requests.remove(id);
  }

  // ---------------------------------------------------------- registration

  @override
  Future<OtpTicket> startRegistration(RegistrationRequest request) async {
    await _latency();
    final email = request.email.trim().toLowerCase();
    if (_registeredEmails.contains(email)) {
      throw const AccountApiException(AccountErrorCode.emailTaken);
    }
    final r = _Request(newId(), email, _RequestKind.registration);
    _requests[r.id] = r;
    return _issue(r);
  }

  @override
  Future<OtpTicket> resendRegistrationOtp(String requestId) async {
    await _latency();
    return _resend(requestId);
  }

  @override
  Future<String> verifyRegistration(String requestId, String otp) async {
    await _latency();
    final email = _get(requestId).email;
    _verify(requestId, otp);
    _registeredEmails.add(email);
    return 'acct_${Random.secure().nextInt(1 << 31)}';
  }

  // ------------------------------------------------------------- PIN reset

  @override
  Future<OtpTicket> startPinReset(
      {required String accountId, required String email}) async {
    await _latency();
    final r = _Request(newId(), email.trim().toLowerCase(), _RequestKind.pinReset);
    _requests[r.id] = r;
    return _issue(r);
  }

  @override
  Future<OtpTicket> resendPinResetOtp(String requestId) async {
    await _latency();
    return _resend(requestId);
  }

  @override
  Future<void> verifyPinReset(String requestId, String otp) async {
    await _latency();
    _verify(requestId, otp);
  }

  // ---------------------------------------------------------- email change

  @override
  Future<OtpTicket> startEmailChange(
      {required String accountId, required String newEmail}) async {
    await _latency();
    final email = newEmail.trim().toLowerCase();
    if (_registeredEmails.contains(email)) {
      throw const AccountApiException(AccountErrorCode.emailTaken);
    }
    final r = _Request(newId(), email, _RequestKind.emailChange);
    _requests[r.id] = r;
    return _issue(r);
  }

  @override
  Future<OtpTicket> resendEmailChangeOtp(String requestId) async {
    await _latency();
    return _resend(requestId);
  }

  @override
  Future<void> verifyEmailChange(String requestId, String otp) async {
    await _latency();
    final email = _get(requestId).email;
    _verify(requestId, otp);
    _registeredEmails.add(email);
  }
}

enum _RequestKind { registration, pinReset, emailChange }

class _Request {
  _Request(this.id, this.email, this.kind);

  final String id;
  final String email;
  final _RequestKind kind;
  String? code;
  DateTime sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  int attempts = 0;
  DateTime? lockedUntil;
  final List<DateTime> resends = [];

  int resendsInWindow(DateTime now) {
    resends.removeWhere(
        (t) => now.difference(t) > MockAccountApi.resendWindow);
    return resends.length;
  }
}
