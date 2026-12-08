/// Document fees. Shown to residents as a note only: fees are paid in person
/// at the barangay office, never online.
library;

const maxFeeAmount = 100000;

/// A fee read from JSON or the database (a number or numeric text), or null.
double? feeAmountOf(Object? value) {
  final v = value is num ? value.toDouble() : double.tryParse('${value ?? ''}');
  return v == null || v <= 0 ? null : v;
}

/// What an official typed, e.g. "50", "1,250.50" or "₱75". Null when empty
/// or not a valid amount (see [validateFeeAmount]).
double? parseFeeAmount(String? text) {
  final t = (text ?? '').replaceAll(RegExp(r'[₱,\s]|PHP|Php|php'), '');
  if (t.isEmpty || !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
  final v = double.parse(t);
  return v > 0 && v <= maxFeeAmount ? v : null;
}

/// Error message for a typed fee, or null when it is empty or valid.
String? validateFeeAmount(String? text) {
  if ((text ?? '').trim().isEmpty) return null;
  return parseFeeAmount(text) == null
      ? 'Enter an amount from 1 to ${formatPeso(maxFeeAmount)}, e.g. 50 or 75.50.'
      : null;
}

/// "₱1,250.00".
String formatPeso(num amount) {
  final cents = (amount * 100).round();
  final whole = '${cents ~/ 100}';
  final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '₱$grouped.${(cents % 100).toString().padLeft(2, '0')}';
}

/// The note residents see, e.g. "Fee: ₱50.00, paid at the Barangay Office
/// upon pickup."
String feeNoteFor({required bool requiresPayment, Object? amount}) {
  if (!requiresPayment) return 'Free of charge.';
  final a = feeAmountOf(amount);
  return a == null
      ? 'Payment required, paid at the Barangay Office upon pickup.'
      : 'Fee: ${formatPeso(a)}, paid at the Barangay Office upon pickup.';
}
