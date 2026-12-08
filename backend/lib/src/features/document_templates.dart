/// Filling document templates with a request's data, and keeping stored
/// document pages safe.
library;

import 'package:shared_models/shared_models.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

String _long(DateTime d) => '${_months[d.month - 1]} ${d.day}, ${d.year}';

String _ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return '$n${switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }}';
}

/// Today's date in the Philippines (UTC+8), whatever the server's zone.
DateTime todayPh() {
  final n = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(n.year, n.month, n.day);
}

DateTime _addMonths(DateTime d, int months) {
  final m = d.month - 1 + months;
  final y = d.year + m ~/ 12;
  final month = m % 12 + 1;
  final last = DateTime(y, month + 1, 0).day;
  return DateTime(y, month, d.day > last ? last : d.day);
}

int? _age(DateTime? birth, DateTime today) {
  if (birth == null) return null;
  var a = today.year - birth.year;
  if (today.month < birth.month || (today.month == birth.month && today.day < birth.day)) a--;
  return a < 0 ? null : a;
}

/// Field values for one request (see [templateFields]).
Map<String, String> fieldValues({
  required String typeName,
  required String referenceNo,
  required String residentName,
  required String purpose,
  String? purok,
  String? addressLine,
  DateTime? birthDate,
  String? mobileNumber,
  bool requiresPayment = false,
  Object? feeAmount,
  String? punongBarangay,
  String? secretary,
}) {
  final today = todayPh();
  final p = purok?.trim() ?? '';
  final line = addressLine?.trim() ?? '';
  final address = [
    if (line.isNotEmpty) line,
    if (p.isNotEmpty && !line.toLowerCase().contains(p.toLowerCase())) p,
    'Barangay San Andres',
    'Panaon, Misamis Occidental',
  ].join(', ');
  final mobile = mobileNumber == null
      ? ''
      : mobileNumber.startsWith('+63')
          ? '0${mobileNumber.substring(3)}'
          : mobileNumber;
  return {
    'residentName': residentName,
    'residentNameUpper': residentName.toUpperCase(),
    'age': _age(birthDate, today)?.toString() ?? '',
    'birthDate': birthDate == null ? '' : _long(birthDate),
    'address': address,
    'purok': p,
    'mobile': mobile,
    'purpose': purpose,
    'documentType': typeName,
    'feeAmount': !requiresPayment
        ? 'Free of charge'
        : switch (feeAmountOf(feeAmount)) { final a? => formatPeso(a), null => '' },
    'referenceNo': referenceNo,
    'dateIssued': _long(today),
    'dayIssued': '${_ordinal(today.day)} day of ${_months[today.month - 1]}, ${today.year}',
    'validUntil6m': _long(_addMonths(today, 6)),
    'validUntil1y': _long(_addMonths(today, 12)),
    'punongBarangay': (punongBarangay ?? '').toUpperCase(),
    'secretary': secretary ?? '',
  };
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

final _chip = RegExp(r'''<span\b[^>]*\bdata-kb-field\s*=\s*["']?(\w+)["']?[^>]*>[^<]*</span>''',
    caseSensitive: false);
final _typed = RegExp(r'\{\{\s*([^{}<>]{1,60}?)\s*\}\}');

/// Replaces the template's fields with [values]. Missing values become a
/// blank line to fill in by hand. Fields typed as {{Label}} or {{key}} in
/// the text are filled too.
String fillTemplate(String html, Map<String, String> values) {
  final byName = <String, String>{};
  for (final f in templateFields) {
    final v = values[f.key] ?? '';
    byName[_norm(f.key)] = v;
    byName[_norm(f.label)] = v;
  }
  String out(String? v) =>
      (v == null || v.isEmpty) ? '__________' : escapeHtml(v);
  var h = html.replaceAllMapped(_chip, (m) => out(values[m[1]]));
  // Only touch text between tags, never attributes or styles.
  h = h.replaceAllMapped(RegExp(r'>([^<]*)<'), (m) {
    final text = m[1]!;
    if (!text.contains('{{')) return m[0]!;
    return '>${text.replaceAllMapped(_typed, (t) {
      final key = _norm(t[1]!.replaceAll(RegExp(r'&\w+;'), ''));
      return byName.containsKey(key) ? out(byName[key]) : t[0]!;
    })}<';
  });
  return h;
}

final _badBlock = RegExp(
    r'<\s*(script|iframe|object|embed|frame|frameset|applet|noscript|template|form|textarea|select|button)\b[\s\S]*?<\s*/\s*\1\s*>',
    caseSensitive: false);
final _badTag = RegExp(
    r'<\s*/?\s*(script|iframe|object|embed|frame|frameset|applet|noscript|template|form|textarea|select|button|input|base|meta|link)\b[^>]*>',
    caseSensitive: false);
final _onAttr = RegExp(r'''\s+on[a-z]+\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''', caseSensitive: false);
final _jsUrl = RegExp(r'''\b(href|src|xlink:href|action|formaction)\s*=\s*(["']?)\s*(javascript|vbscript):[^"'\s>]*\2''',
    caseSensitive: false);

/// Removes anything that could run code from an edited page. Formatting,
/// styles and embedded images are kept.
String sanitizeDocumentHtml(String html) {
  var s = html.replaceAll(_badBlock, '').replaceAll(_badTag, '');
  s = s.replaceAllMapped(RegExp(r'<[a-zA-Z][^>]*>'), (m) {
    return m[0]!.replaceAll(_onAttr, '').replaceAllMapped(_jsUrl, (j) => '${j[1]}="#"');
  });
  s = s
      .replaceAll(RegExp(r'@import[^;]*;?', caseSensitive: false), '')
      .replaceAll(RegExp(r'expression\s*\(', caseSensitive: false), '(');
  return s;
}

/// True if [bytes] look like a Word .docx file (a ZIP with word/document.xml).
bool looksLikeDocx(List<int> bytes) {
  if (bytes.length < 30 || bytes[0] != 0x50 || bytes[1] != 0x4B || bytes[2] != 3 || bytes[3] != 4) {
    return false;
  }
  // ZIP entry names are stored as plain text.
  return latin1Text(bytes).contains('word/document.xml');
}

String latin1Text(List<int> bytes) {
  final b = StringBuffer();
  const chunk = 65536;
  for (var i = 0; i < bytes.length; i += chunk) {
    b.write(String.fromCharCodes(bytes, i, i + chunk > bytes.length ? bytes.length : i + chunk));
  }
  return b.toString();
}
