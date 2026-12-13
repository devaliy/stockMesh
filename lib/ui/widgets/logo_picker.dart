import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../theme/app_theme.dart';

/// Optional business logo (SRS FR-REG-02A / FR-COMPANY-02A): PNG or JPEG
/// only, at most 3 MB. The accepted image is downscaled to 256 px and
/// stored as base64 so it is small enough to sync to every device.
class LogoPicker extends StatefulWidget {
  const LogoPicker({super.key, required this.value, required this.onChanged});

  final String? value; // base64
  final ValueChanged<String?> onChanged;

  static const maxBytes = 3 * 1024 * 1024;

  @override
  State<LogoPicker> createState() => _LogoPickerState();
}

class _LogoPickerState extends State<LogoPicker> {
  String? _error;
  bool _busy = false;

  Future<void> _pick() async {
    setState(() => _error = null);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    final file = result?.files.single;
    if (file == null) return;
    final ext = (file.extension ?? '').toLowerCase();
    if (!const ['png', 'jpg', 'jpeg'].contains(ext)) {
      setState(() => _error = 'Logo must be a PNG or JPEG image.');
      return;
    }
    if (file.size > LogoPicker.maxBytes) {
      setState(() => _error = 'Logo must be under 3 MB.');
      return;
    }
    final bytes = file.bytes;
    if (bytes == null) return;
    setState(() => _busy = true);
    final encoded = await Future(() => _shrink(bytes));
    if (!mounted) return;
    setState(() => _busy = false);
    if (encoded == null) {
      setState(() => _error = 'Logo must be a PNG or JPEG image.');
      return;
    }
    widget.onChanged(encoded);
  }

  static String? _shrink(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final resized = decoded.width > 256 || decoded.height > 256
        ? img.copyResize(decoded,
            width: decoded.width >= decoded.height ? 256 : null,
            height: decoded.height > decoded.width ? 256 : null)
        : decoded;
    return base64Encode(img.encodePng(resized));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = widget.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(Corners.lg),
              ),
              clipBehavior: Clip.antiAlias,
              child: value == null
                  ? Icon(Icons.storefront_outlined, color: theme.colorScheme.primary)
                  : Image.memory(base64Decode(value), fit: BoxFit.cover),
            ),
            const SizedBox(width: Insets.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Business logo (optional)', style: theme.textTheme.titleSmall),
                  Text('PNG or JPEG, up to 3 MB', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            if (_busy)
              const SizedBox(
                  width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            else ...[
              TextButton(onPressed: _pick, child: Text(value == null ? 'Upload' : 'Change')),
              if (value != null)
                IconButton(
                  tooltip: 'Remove logo',
                  onPressed: () => widget.onChanged(null),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: Insets.sm),
            child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ],
    );
  }
}
