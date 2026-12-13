/// Field validators shared by every form (return null when valid).
///
/// Names accept letters plus spaces, hyphens and apostrophes ("Ade-Bello",
/// "O'Neil", accented letters) — a deliberate widening of the SRS's
/// "letters only", which would reject many real names.
abstract final class Validators {
  static final _name = RegExp(r"^[\p{L}][\p{L} '\-]*$", unicode: true);
  static final _email = RegExp(
      r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$");

  static String? personName(String? v, {String label = 'Name'}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return '$label is required.';
    if (s.length < 2 || s.length > 50) return '$label must be 2–50 characters.';
    if (!_name.hasMatch(s)) return '$label can only contain letters.';
    return null;
  }

  static String? text(String? v,
      {required String label, int min = 2, int max = 100, bool required = true}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return required ? '$label is required.' : null;
    if (s.length < min || s.length > max) {
      return '$label must be $min–$max characters.';
    }
    return null;
  }

  static String? email(String? v, {bool required = true}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return required ? 'Email address is required.' : null;
    if (s.length > 254 || !_email.hasMatch(s)) return 'Enter a valid email address.';
    return null;
  }

  /// Country code + number, 10–15 digits; a leading + and spaces allowed.
  static String? phone(String? v, {bool required = true}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return required ? 'Phone number is required.' : null;
    if (!RegExp(r'^\+?[\d\s-]+$').hasMatch(s)) return 'Enter a valid phone number.';
    final digits = s.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10 || digits.length > 15) return 'Enter a valid phone number.';
    return null;
  }

  static String normalizePhone(String v) {
    final s = v.trim();
    final digits = s.replaceAll(RegExp(r'\D'), '');
    return s.startsWith('+') ? '+$digits' : digits;
  }

  static String? pin(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return 'PIN is required.';
    if (!RegExp(r'^\d{4}$').hasMatch(s)) return 'PIN must be 4 digits.';
    return null;
  }

  static String? address(String? v, {bool required = true}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return required ? 'Address is required.' : null;
    if (s.length > 200) return 'Address must be at most 200 characters.';
    return null;
  }

  /// Percentage 0–100 with up to 2 decimals → basis points.
  static int? parsePercentBp(String v) {
    final s = v.trim();
    final m = RegExp(r'^(\d{1,3})(?:\.(\d{1,2}))?$').firstMatch(s);
    if (m == null) return null;
    final whole = int.parse(m.group(1)!);
    final frac = int.parse((m.group(2) ?? '').padRight(2, '0'));
    final bp = whole * 100 + frac;
    return bp > 10000 ? null : bp;
  }

  static String formatBp(int bp) {
    final whole = bp ~/ 100;
    final frac = bp % 100;
    if (frac == 0) return '$whole';
    return '$whole.${frac.toString().padLeft(2, '0').replaceAll(RegExp(r'0$'), '')}';
  }
}
