import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'account_api.dart';

/// [AccountApi] over HTTPS/JSON. Contract: `docs/API_CONTRACT.md`.
class HttpAccountApi implements AccountApi {
  HttpAccountApi(this.baseUrl, {http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  static const _timeout = Duration(seconds: 20);

  @override
  bool get isDemo => false;

  Uri _uri(String path) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/$'), '')}$path');

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final http.Response res;
    try {
      res = await _client
          .post(_uri(path),
              headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
              body: jsonEncode(body))
          .timeout(_timeout);
    } on SocketException {
      throw const AccountApiException(AccountErrorCode.network);
    } on TimeoutException {
      throw const AccountApiException(AccountErrorCode.network);
    } on http.ClientException {
      throw const AccountApiException(AccountErrorCode.network);
    }

    Map<String, dynamic> json = const {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        // fall through to status handling
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return json;

    final error = json['error'];
    final code = error is Map ? error['code'] as String? : null;
    final retry = error is Map ? error['retry_after_seconds'] as int? : null;
    throw AccountApiException(
      switch (code) {
        'EMAIL_TAKEN' => AccountErrorCode.emailTaken,
        'EMAIL_NOT_FOUND' => AccountErrorCode.emailNotFound,
        'INVALID_OTP' => AccountErrorCode.invalidOtp,
        'OTP_EXPIRED' => AccountErrorCode.otpExpired,
        'TOO_MANY_ATTEMPTS' => AccountErrorCode.tooManyAttempts,
        'TOO_MANY_RESENDS' => AccountErrorCode.tooManyResends,
        'RESEND_COOLDOWN' => AccountErrorCode.resendCooldown,
        'NOT_FOUND' => AccountErrorCode.notFound,
        _ => AccountErrorCode.server,
      },
      retryAfter: retry == null ? null : Duration(seconds: retry),
      message: error is Map ? error['message'] as String? : null,
    );
  }

  OtpTicket _ticket(Map<String, dynamic> j) {
    final now = DateTime.now();
    return OtpTicket(
      requestId: j['request_id'] as String,
      maskedEmail: j['masked_email'] as String,
      expiresAt: now.add(Duration(seconds: (j['expires_in'] as int?) ?? 600)),
      resendAvailableAt: now.add(Duration(seconds: (j['resend_in'] as int?) ?? 60)),
      resendsLeft: (j['resends_left'] as int?) ?? 5,
    );
  }

  @override
  Future<OtpTicket> startRegistration(RegistrationRequest request) async =>
      _ticket(await _post('/v1/registrations', request.toJson()));

  @override
  Future<OtpTicket> resendRegistrationOtp(String requestId) async =>
      _ticket(await _post('/v1/registrations/$requestId/resend', const {}));

  @override
  Future<String> verifyRegistration(String requestId, String otp) async {
    final j = await _post('/v1/registrations/$requestId/verify', {'otp': otp});
    return j['account_id'] as String;
  }

  @override
  Future<OtpTicket> startPinReset(
          {required String accountId, required String email}) async =>
      _ticket(await _post(
          '/v1/pin-resets', {'account_id': accountId, 'email': email}));

  @override
  Future<OtpTicket> resendPinResetOtp(String requestId) async =>
      _ticket(await _post('/v1/pin-resets/$requestId/resend', const {}));

  @override
  Future<void> verifyPinReset(String requestId, String otp) async {
    await _post('/v1/pin-resets/$requestId/verify', {'otp': otp});
  }

  @override
  Future<OtpTicket> startEmailChange(
          {required String accountId, required String newEmail}) async =>
      _ticket(await _post('/v1/email-changes',
          {'account_id': accountId, 'new_email': newEmail}));

  @override
  Future<OtpTicket> resendEmailChangeOtp(String requestId) async =>
      _ticket(await _post('/v1/email-changes/$requestId/resend', const {}));

  @override
  Future<void> verifyEmailChange(String requestId, String otp) async {
    await _post('/v1/email-changes/$requestId/verify', {'otp': otp});
  }
}
