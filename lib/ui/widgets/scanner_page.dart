import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/platform.dart';
import '../../theme/app_theme.dart';

/// Full-screen barcode/QR scanner with torch toggle. Pops with the first
/// decoded value. Used by sell, receive, product form and pairing flows.
class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key, this.title = 'Scan barcode'});

  final String title;

  static Future<String?> scan(BuildContext context, {String? title}) {
    if (!AppPlatform.hasCameraScanner) {
      return _typeCode(context, title ?? 'Enter code');
    }
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ScannerPage(title: title ?? 'Scan barcode'),
        fullscreenDialog: true,
      ),
    );
  }

  /// Desktop fallback: a USB/Bluetooth barcode scanner acts as a keyboard
  /// and "types" the code followed by Enter, so a focused text field is all
  /// that is needed. Pairing codes can be pasted here too.
  static Future<String?> _typeCode(BuildContext context, String title) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        void submit() {
          final value = controller.text.trim();
          if (value.isNotEmpty) Navigator.of(ctx).pop(value);
        }

        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 420,
            child: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Scan with a barcode scanner, type or paste',
              ),
              onSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('OK')),
          ],
        );
      },
    );
  }

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage>
    with SingleTickerProviderStateMixin {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  late final AnimationController _laser = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);
  bool _handled = false;
  bool _typing = false;

  @override
  void dispose() {
    _laser.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || _typing) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        _handled = true;
        Navigator.of(context).pop(value);
        return;
      }
    }
  }

  /// Manual entry for damaged or unreadable labels: the same typed-code
  /// dialog the desktop fallback uses.
  Future<void> _manualEntry() async {
    _typing = true;
    final code = await ScannerPage._typeCode(context, 'Enter code');
    _typing = false;
    if (!mounted || _handled || code == null) return;
    _handled = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onCamera = scheme.onInverseSurface;
    final chrome = scheme.scrim.withValues(alpha: 0.4);
    final accent = scheme.inversePrimary;

    Widget roundButton({
      required Widget icon,
      required VoidCallback onPressed,
      required String tooltip,
    }) => IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: icon,
      style: IconButton.styleFrom(
        backgroundColor: chrome,
        foregroundColor: onCamera,
        fixedSize: const Size.square(Insets.touchTarget),
      ),
    );

    return Scaffold(
      backgroundColor: scheme.scrim,
      body: LayoutBuilder(
        builder: (context, box) {
          final side = (box.biggest.shortestSide * 0.72).clamp(200.0, 320.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(controller: _controller, onDetect: _onDetect),
              // Dim everything except the scan window.
              IgnorePointer(
                child: CustomPaint(
                  painter: _MaskPainter(
                    color: scheme.scrim.withValues(alpha: 0.45),
                    side: side,
                    radius: Corners.xl,
                  ),
                ),
              ),
              // Reticle: corner brackets + sweeping laser + guidance.
              IgnorePointer(
                child: Center(
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _BracketPainter(color: accent),
                          ),
                        ),
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsets.all(Insets.lg),
                            child: AnimatedBuilder(
                              animation: _laser,
                              builder: (context, child) => Align(
                                alignment: Alignment(
                                  0,
                                  -1 +
                                      2 *
                                          Curves.easeInOut.transform(
                                            _laser.value,
                                          ),
                                ),
                                child: child,
                              ),
                              child: Container(
                                height: 2,
                                decoration: BoxDecoration(
                                  color: accent,
                                  boxShadow: [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.6),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: Align(
                  alignment: Alignment.center,
                  child: Padding(
                    padding: EdgeInsets.only(top: side + Insets.xxxl * 2),
                    child: Text(
                      'Align barcode within frame',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge!.copyWith(
                        color: onCamera.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              // Top controls.
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Insets.lg,
                    Insets.md,
                    Insets.lg,
                    0,
                  ),
                  child: Row(
                    children: [
                      roundButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: Insets.md),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium!.copyWith(
                            color: onCamera,
                          ),
                        ),
                      ),
                      const SizedBox(width: Insets.md),
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _controller,
                        builder: (context, state, _) => roundButton(
                          icon: Icon(
                            state.torchState == TorchState.on
                                ? Icons.flashlight_off_outlined
                                : Icons.flashlight_on_outlined,
                          ),
                          tooltip: 'Torch',
                          onPressed: () => _controller.toggleTorch(),
                        ),
                      ),
                      const SizedBox(width: Insets.md),
                      FilledButton.icon(
                        onPressed: _manualEntry,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, Insets.touchTarget),
                          padding: const EdgeInsets.symmetric(
                            horizontal: Insets.lg,
                          ),
                          shape: const StadiumBorder(),
                          textStyle: theme.textTheme.labelLarge,
                        ),
                        icon: const Icon(Icons.keyboard_rounded),
                        label: Text(
                          box.maxWidth >= 600 ? 'Manual entry' : 'Type',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Paints [color] over the whole area except a centred rounded square.
class _MaskPainter extends CustomPainter {
  const _MaskPainter({
    required this.color,
    required this.side,
    required this.radius,
  });

  final Color color;
  final double side;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: size.center(Offset.zero),
        width: side,
        height: side,
      ),
      Radius.circular(radius),
    );
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MaskPainter old) =>
      old.color != color || old.side != side || old.radius != radius;
}

/// Four L-shaped corner brackets around the scan window.
class _BracketPainter extends CustomPainter {
  const _BracketPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const len = 40.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(0, len)
      ..lineTo(0, 0)
      ..lineTo(len, 0)
      ..moveTo(w - len, 0)
      ..lineTo(w, 0)
      ..lineTo(w, len)
      ..moveTo(w, h - len)
      ..lineTo(w, h)
      ..lineTo(w - len, h)
      ..moveTo(len, h)
      ..lineTo(0, h)
      ..lineTo(0, h - len);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.color != color;
}
