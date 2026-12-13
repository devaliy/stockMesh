import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/providers.dart';
import '../../security/pairing.dart';
import '../../sync/engine.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';

/// Full-screen pairing QR with the 5-minute countdown (screen 11 detail).
/// Each visit mints a fresh single-use token (§6.1).
class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({super.key});

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  PairingQr? _qr;
  String? _error;
  Duration _remaining = const Duration(minutes: 5);
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _issue();
  }

  Future<void> _issue() async {
    _ticker?.cancel();
    setState(() {
      _qr = null;
      _error = null;
      _remaining = const Duration(minutes: 5);
    });
    final engine = ref.read(syncEngineProvider);
    await engine.ensureStarted();
    final pairing = engine.pairingService;
    if (pairing == null) {
      setState(() =>
          _error = 'Pairing is only available on the main business phone.');
      return;
    }
    final PairingQr qr;
    try {
      qr = await pairing.issueToken();
    } on NoLocalIpException {
      if (!mounted) return;
      setState(() => _error =
          'This phone has no Wi-Fi address to share. Make sure it is '
          'connected to a Wi-Fi network (or its own hotspot is on), then '
          'try again.');
      return;
    }
    if (!mounted) return;
    setState(() => _qr = qr);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _remaining -= const Duration(seconds: 1);
        if (_remaining.isNegative || _remaining == Duration.zero) {
          _ticker?.cancel();
        }
      });
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final expired = _remaining <= Duration.zero;
    final minutes = _remaining.inMinutes.clamp(0, 5);
    final seconds = (_remaining.inSeconds % 60).clamp(0, 59);
    final businessName =
        ref.watch(companyProvider).valueOrNull?.businessName ?? '';
    final bodyStyle = theme.textTheme.bodyLarge!
        .copyWith(color: scheme.onSurfaceVariant);

    return Scaffold(
      appBar: AppBar(title: const Text('Add device')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
              horizontal: Insets.lg, vertical: Insets.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null) ...[
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.error_outline_rounded,
                        size: 48, color: scheme.error),
                  ),
                  const SizedBox(height: Insets.xxl),
                  Text(_error!, textAlign: TextAlign.center, style: bodyStyle),
                ] else if (_qr == null) ...[
                  const CircularProgressIndicator(),
                ] else ...[
                  Text('Connect new device',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium),
                  const SizedBox(height: Insets.sm),
                  Text.rich(
                    TextSpan(children: [
                      const TextSpan(
                          text: 'On the new phone, choose “Join an existing '
                              'business” and scan this code'),
                      if (businessName.isNotEmpty) ...[
                        const TextSpan(text: ' to join '),
                        TextSpan(
                          text: businessName,
                          style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                      const TextSpan(text: '.'),
                    ]),
                    style: bodyStyle,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Insets.xxxl),
                  Container(
                    padding: const EdgeInsets.all(Insets.xxl),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                          color: expired ? scheme.error : scheme.outlineVariant),
                      boxShadow: [
                        BoxShadow(
                          color: scheme.shadow.withValues(alpha: 0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(Insets.sm),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Corners.lg),
                        border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.1),
                            width: 4),
                      ),
                      child: Opacity(
                        opacity: expired ? 0.15 : 1,
                        child: QrImageView(
                          data: _qr!.encode(),
                          size: 232,
                          // Scanners need pure white behind the code.
                          backgroundColor: scheme.surfaceContainerLowest,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Insets.xxl),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Insets.lg, vertical: Insets.sm),
                    decoration: BoxDecoration(
                      color: expired
                          ? scheme.errorContainer
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                            expired
                                ? Icons.timer_off_outlined
                                : Icons.timer_outlined,
                            size: 18,
                            color: expired
                                ? scheme.onErrorContainer
                                : scheme.onSurfaceVariant),
                        const SizedBox(width: Insets.sm),
                        Text(
                          expired
                              ? 'Code expired'
                              : 'Expires in $minutes:${seconds.toString().padLeft(2, '0')}',
                          style: theme.textTheme.titleSmall!.copyWith(
                            color: expired
                                ? scheme.onErrorContainer
                                : scheme.onSurfaceVariant,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Insets.xxl),
                  Text('HUB ADDRESS',
                      style: theme.textTheme.labelSmall!.copyWith(
                          color: scheme.onSurfaceVariant, letterSpacing: 2)),
                  const SizedBox(height: Insets.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Insets.xxl, vertical: Insets.md),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(Corners.lg),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Text(
                      '${_qr!.ip}:${_qr!.port}',
                      style: theme.textTheme.titleLarge!.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
                  if (!expired) ...[
                    const SizedBox(height: Insets.md),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: _qr!.encode()));
                        if (context.mounted) {
                          showSnack(context,
                              'Pairing code copied. Paste it on a computer that is joining.');
                        }
                      },
                      icon: const Icon(Icons.content_copy_rounded),
                      label: const Text('Copy code (for a computer)'),
                    ),
                  ],
                ],
                const SizedBox(height: Insets.xxl),
                if (_qr != null || _error != null)
                  SizedBox(
                    width: double.infinity,
                    child: expired || _error != null
                        ? FilledButton.icon(
                            onPressed: _issue,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('New code'),
                          )
                        : OutlinedButton.icon(
                            onPressed: _issue,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('New code'),
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
