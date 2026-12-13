import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../account/account_api.dart';
import '../../theme/app_theme.dart';
import 'common.dart';

/// OTP entry used by registration, Owner PIN reset and email change.
///
/// Handles everything the SRS specifies around the code: masked destination
/// (FR-REG-07), 60 s resend cooldown with a visible countdown (FR-REG-09),
/// resend limit (FR-REG-10), 10-minute expiry (FR-REG-11) and the
/// 15-minute lock after 5 wrong codes (FR-REG-12). The backend is the
/// authority; these timers mirror what it reports.
class OtpView extends StatefulWidget {
  const OtpView({
    super.key,
    required this.initialTicket,
    required this.onSubmit,
    required this.onResend,
    this.submitLabel = 'Verify',
    this.extraFields,
    this.canSubmitExtra = true,
    this.demoCode,
    this.onTicketChanged,
  });

  final OtpTicket initialTicket;

  /// Verifies the code; throw [AccountApiException] on failure.
  final Future<void> Function(String code) onSubmit;

  /// Requests a new code; throw [AccountApiException] on failure.
  final Future<OtpTicket> Function() onResend;
  final String submitLabel;

  /// Extra inputs shown under the code (PIN reset's New PIN fields).
  final Widget? extraFields;
  final bool canSubmitExtra;

  /// Shown as a hint in demo mode.
  final String? demoCode;
  final ValueChanged<OtpTicket>? onTicketChanged;

  @override
  State<OtpView> createState() => _OtpViewState();
}

class _OtpViewState extends State<OtpView> {
  final _code = TextEditingController();
  late OtpTicket _ticket = widget.initialTicket;
  Timer? _ticker;
  DateTime _now = DateTime.now();
  DateTime? _lockedUntil;
  DateTime? _resendBlockedUntil;
  bool _busy = false;
  bool _resending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    super.dispose();
  }

  bool get _expired => !_now.isBefore(_ticket.expiresAt);
  bool get _locked => _lockedUntil != null && _now.isBefore(_lockedUntil!);
  Duration get _resendWait {
    final until = [
      _ticket.resendAvailableAt,
      ?_resendBlockedUntil,
    ].reduce((a, b) => a.isAfter(b) ? a : b);
    return until.difference(_now);
  }

  bool get _canResend =>
      !_resending && _resendWait <= Duration.zero && _ticket.resendsLeft > 0;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_code.text);
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeAccountError(e);
        if (e.code == AccountErrorCode.tooManyAttempts) {
          _lockedUntil = DateTime.now().add(
            e.retryAfter ?? const Duration(minutes: 15),
          );
        }
        if (e.code == AccountErrorCode.otpExpired) {
          _ticket = OtpTicket(
            requestId: _ticket.requestId,
            maskedEmail: _ticket.maskedEmail,
            expiresAt: DateTime.now(),
            resendAvailableAt: _ticket.resendAvailableAt,
            resendsLeft: _ticket.resendsLeft,
          );
        }
        _code.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final t = await widget.onResend();
      if (!mounted) return;
      setState(() {
        _ticket = t;
        _lockedUntil = null;
        _code.clear();
      });
      widget.onTicketChanged?.call(t);
      showSnack(context, 'A new code has been sent.');
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeAccountError(e);
        if (e.code == AccountErrorCode.tooManyResends ||
            e.code == AccountErrorCode.resendCooldown) {
          _resendBlockedUntil = DateTime.now().add(
            e.retryAfter ?? const Duration(minutes: 30),
          );
        }
      });
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSubmit =
        !_busy &&
        !_expired &&
        !_locked &&
        _code.text.length == 6 &&
        widget.canSubmitExtra;

    final scheme = theme.colorScheme;
    const fieldRadius = BorderRadius.vertical(top: Radius.circular(Corners.lg));
    UnderlineInputBorder line(Color c) => UnderlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: BorderSide(color: c, width: 2),
    );
    Widget status(IconData icon, String text, {bool error = false}) {
      final color = error ? scheme.error : scheme.onSurfaceVariant;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall!.copyWith(color: color),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(Insets.lg),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Corners.lg),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(Corners.md),
                ),
                child: Icon(Icons.mail_outline_rounded, color: scheme.primary),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'We sent a 6-digit code to',
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _ticket.maskedEmail,
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.demoCode != null) ...[
          const SizedBox(height: Insets.md),
          Container(
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: StockMeshTokens.of(context).warningContainer,
              borderRadius: BorderRadius.circular(Corners.md),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.science_outlined,
                  size: 18,
                  color: StockMeshTokens.of(context).onWarningContainer,
                ),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    'Demo mode: no email is sent. Use code ${widget.demoCode}.',
                    style: TextStyle(
                      color: StockMeshTokens.of(context).onWarningContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Insets.xl),
        Padding(
          padding: const EdgeInsets.only(left: Insets.xs, bottom: Insets.sm),
          child: Text(
            'VERIFICATION CODE',
            style: theme.textTheme.labelSmall!.copyWith(
              color: scheme.onSurfaceVariant,
              letterSpacing: 1.2,
            ),
          ),
        ),
        TextField(
          controller: _code,
          enabled: !_locked && !_expired,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium!.copyWith(
            letterSpacing: 12,
            fontFeatures: tabularFigures,
          ),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            hintText: '••••••',
            counterText: '',
            filled: true,
            fillColor: scheme.surfaceContainerLow,
            border: line(scheme.outlineVariant),
            enabledBorder: line(scheme.outlineVariant),
            disabledBorder: line(scheme.outlineVariant.withValues(alpha: 0.4)),
            focusedBorder: line(scheme.primary),
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: Insets.md),
        if (_expired)
          status(
            Icons.timer_off_outlined,
            'This code has expired. Request a new one.',
            error: true,
          )
        else if (_locked)
          status(
            Icons.lock_clock_outlined,
            'Too many incorrect codes. Try again in ${formatCountdown(_lockedUntil!.difference(_now))}.',
            error: true,
          )
        else
          status(
            Icons.timer_outlined,
            'Code expires in ${formatCountdown(_ticket.expiresAt.difference(_now))}',
          ),
        if (_error != null) ...[
          const SizedBox(height: Insets.sm),
          status(Icons.error_outline_rounded, _error!, error: true),
        ],
        if (widget.extraFields != null) ...[
          const SizedBox(height: Insets.xl),
          widget.extraFields!,
        ],
        const SizedBox(height: Insets.xxl),
        PrimaryButton(
          label: widget.submitLabel,
          busy: _busy,
          onPressed: canSubmit ? _submit : null,
        ),
        const SizedBox(height: Insets.md),
        Center(
          child: _ticket.resendsLeft <= 0 && _resendWait <= Duration.zero
              ? Text(
                  'No more codes can be requested right now. Try again later.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                )
              : TextButton.icon(
                  onPressed: _canResend ? _resend : null,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    _resendWait > Duration.zero
                        ? 'Resend OTP in ${formatCountdown(_resendWait)}'
                        : 'Resend OTP',
                  ),
                ),
        ),
      ],
    );
  }
}
