/// Small date/number formatting helpers (no extra packages needed).
library;

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

DateTime? parseDate(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

String _time(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "Nov 22, 2026"
String formatDate(Object? v) {
  final d = parseDate(v);
  return d == null ? '—' : '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

/// "Nov 22, 2026 · 3:05 PM"
String formatDateTime(Object? v) {
  final d = parseDate(v);
  return d == null ? '—' : '${formatDate(v)} · ${_time(d)}';
}

/// "just now", "5 min ago", "3 hr ago", else the date.
String timeAgo(Object? v) {
  final d = parseDate(v);
  if (d == null) return '—';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} hr ago';
  if (diff.inDays < 7) return '${diff.inDays} day${diff.inDays == 1 ? '' : 's'} ago';
  return formatDate(v);
}

/// "+639171234567" -> "0917 123 4567"
String formatMobile(Object? v) {
  if (v is! String || !v.startsWith('+63') || v.length != 13) return v?.toString() ?? '—';
  final n = '0${v.substring(3)}';
  return '${n.substring(0, 4)} ${n.substring(4, 7)} ${n.substring(7)}';
}
