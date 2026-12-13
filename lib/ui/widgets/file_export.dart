import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/platform.dart';
import 'common.dart';

/// Hands a generated file to the user: the share sheet on phones, a
/// "Save as" dialog on desktop. Returns false if the user cancelled.
Future<bool> exportFile(
  BuildContext context, {
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  String? subject,
}) async {
  if (AppPlatform.hasShareSheet) {
    await Share.shareXFiles(
      [XFile.fromData(bytes, name: fileName, mimeType: mimeType)],
      subject: subject,
    );
    return true;
  }
  final ext = fileName.contains('.') ? fileName.split('.').last : null;
  final path = await FilePicker.platform.saveFile(
    dialogTitle: subject ?? 'Save file',
    fileName: fileName,
    type: ext == null ? FileType.any : FileType.custom,
    allowedExtensions: ext == null ? null : [ext],
  );
  if (path == null) return false;
  final target = ext != null && !path.toLowerCase().endsWith('.$ext') ? '$path.$ext' : path;
  await File(target).writeAsBytes(bytes, flush: true);
  if (context.mounted) showSnack(context, 'Saved to $target');
  return true;
}

/// Shares text (e.g. a receipt): share sheet on phones, clipboard on desktop.
Future<void> shareText(BuildContext context, String text, {String? subject}) async {
  if (AppPlatform.hasShareSheet) {
    await Share.share(text, subject: subject);
    return;
  }
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showSnack(context, 'Copied to clipboard');
}
