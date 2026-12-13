import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Big-target 4-digit PIN pad with dot indicators (FR-LOGIN-02). Fires
/// [onCompleted] as soon as the 4th digit lands (FR-LOGIN-03); the callback
/// returns an error message, or null on success. While a check is running,
/// further taps are ignored (debounce — SRS "rapid repeated submissions").
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onCompleted,
    this.title,
    this.enabled = true,
    this.disabledMessage,
  });

  final Future<String?> Function(String pin) onCompleted;
  final String? title;
  final bool enabled;
  final String? disabledMessage;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _entered = '';
  String? _error;
  bool _busy = false;

  Future<void> _append(String digit) async {
    if (!widget.enabled || _busy || _entered.length >= 4) return;
    setState(() {
      _entered += digit;
      _error = null;
    });
    if (_entered.length == 4) {
      setState(() => _busy = true);
      final error = await widget.onCompleted(_entered);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (error != null) {
          _entered = ''; // FR-LOGIN-07: clear the entered digits
          _error = error;
        }
      });
    }
  }

  void _backspace() {
    if (_entered.isEmpty || _busy) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = !widget.enabled ? widget.disabledMessage : _error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.title != null) ...[
          Text(widget.title!, style: theme.textTheme.titleMedium),
          const SizedBox(height: Insets.lg),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (i) {
            final filled = i < _entered.length;
            final active = widget.enabled && !_busy && i == _entered.length;
            final lineColor = _error != null
                ? theme.colorScheme.error
                : (filled || active
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant);
            return AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              margin: const EdgeInsets.symmetric(horizontal: Insets.sm),
              width: 52,
              height: 56,
              decoration: BoxDecoration(
                color: _error != null
                    ? theme.colorScheme.errorContainer.withValues(alpha: 0.5)
                    : theme.colorScheme.surfaceContainerLow,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(Corners.lg),
                ),
                border: Border(bottom: BorderSide(color: lineColor, width: 2)),
              ),
              alignment: Alignment.center,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 120),
                scale: filled ? 1 : 0,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            );
          }),
        ),
        SizedBox(
          height: 48,
          child: message == null
              ? null
              : Center(
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium!.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
        ),
        Opacity(
          opacity: widget.enabled ? 1 : 0.4,
          child: Column(
            children: [
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: Insets.sm),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [for (final d in row) _key(context, d)],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(width: 84, height: 64),
                  _key(context, '0'),
                  SizedBox(
                    width: 84,
                    height: 64,
                    child: IconButton(
                      color: theme.colorScheme.onSurfaceVariant,
                      tooltip: 'Delete',
                      onPressed: _backspace,
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _key(BuildContext context, String digit) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.xs),
      child: SizedBox(
        width: 76,
        height: 64,
        child: Material(
          color: theme.colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Corners.xl),
            side: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _append(digit),
            child: Center(
              child: Text(
                digit,
                style: theme.textTheme.headlineMedium!.copyWith(
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
