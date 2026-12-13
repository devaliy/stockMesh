import 'dart:io';

import 'package:flutter/foundation.dart';

/// What the current platform can do. Desktop builds (Windows/Linux/macOS)
/// run the same app; only device-specific features differ.
abstract final class AppPlatform {
  static bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Camera scanning via mobile_scanner (Android, iOS, macOS). Elsewhere the
  /// code is typed or entered with a USB barcode scanner (which types it).
  static bool get hasCameraScanner =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  /// The phone contacts picker (flutter_contacts).
  static bool get hasContacts => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// The system share sheet. On desktop, files are saved via a dialog and
  /// text is copied to the clipboard instead.
  static bool get hasShareSheet => !isDesktop;

  /// Default name a newly paired device gives itself.
  static String get deviceKind => isDesktop ? 'Shop computer' : 'Shop phone';
}
