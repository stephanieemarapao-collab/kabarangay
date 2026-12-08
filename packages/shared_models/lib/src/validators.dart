import 'puroks.dart';

/// Validation shared by the apps (instant feedback) and the backend
/// (authoritative). Each returns an error message, or null when valid.
class Validators {
  const Validators._();

  static String? required(String? v, [String field = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$field is required.' : null;

  static final _username = RegExp(r'^[a-z0-9_.]{4,30}$');

  /// Officials' usernames: 4-30 lowercase letters, numbers, dots or underscores.
  static String? username(String? v) {
    if (v == null || v.trim().isEmpty) return 'Username is required.';
    if (!_username.hasMatch(v.trim().toLowerCase())) {
      return 'Use 4-30 letters, numbers, dots or underscores (no spaces).';
    }
    return null;
  }

  /// Sign-in key for a full name: case, extra spaces, periods and commas are
  /// ignored, so "Stephanie E. Marapao" matches "stephanie e marapao".
  static String nameKey(String name) => name
      .toLowerCase()
      .replaceAll(RegExp(r'[.,]'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required.';
    if (v.length < 8) return 'Password must be at least 8 characters.';
    if (v.length > 72) return 'Password must be at most 72 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Password must contain letters and numbers.';
    }
    return null;
  }

  /// Philippine mobile numbers: 09XXXXXXXXX, 9XXXXXXXXX or +639XXXXXXXXX.
  static String? phMobile(String? v) => normalizePhMobile(v) == null
      ? 'Enter a valid mobile number (09XXXXXXXXX).'
      : null;

  /// Returns E.164 (`+639XXXXXXXXX`) or null.
  static String? normalizePhMobile(String? v) {
    if (v == null) return null;
    final d = v.replaceAll(RegExp(r'[\s\-()]'), '');
    final m = RegExp(r'^(?:\+?63|0)?(9\d{9})$').firstMatch(d);
    return m == null ? null : '+63${m[1]}';
  }

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// The email in the form saved: trimmed and lower-case, or null if empty.
  static String? normalizeEmail(String? v) {
    final t = (v ?? '').trim().toLowerCase();
    return t.isEmpty ? null : t;
  }

  /// An optional email address: empty is fine.
  static String? optionalEmail(String? v) {
    final t = normalizeEmail(v);
    if (t == null) return null;
    return t.length <= 254 && _email.hasMatch(t) ? null : 'Enter a valid email address, e.g. juan@gmail.com.';
  }

  /// A required email address.
  static String? email(String? v) =>
      normalizeEmail(v) == null ? 'Enter your email address.' : optionalEmail(v);

  static String? fullName(String? v) =>
      lengthBetween(v, 3, 100, 'Full name');

  static String? purok(String? v) =>
      puroks.contains(v) ? null : 'Choose your purok.';

  static String? lengthBetween(String? v, int min, int max, String field) {
    final t = v?.trim() ?? '';
    if (t.length < min) return '$field must be at least $min characters.';
    if (t.length > max) return '$field must be at most $max characters.';
    return null;
  }

  static String? concernTitle(String? v) => lengthBetween(v, 5, 120, 'Title');

  static String? concernDescription(String? v) =>
      lengthBetween(v, 10, 2000, 'Description');
}
