/// Reference numbers: `CN-2026-000123` (concern) and `DR-2026-000031`
/// (document request). The numeric part comes from a PostgreSQL sequence.
enum ReferenceKind {
  concern('CN'),
  documentRequest('DR');

  const ReferenceKind(this.prefix);
  final String prefix;
}

class ReferenceNumber {
  ReferenceNumber._(this.kind, this.year, this.sequence);

  final ReferenceKind kind;
  final int year;
  final int sequence;

  static final _pattern = RegExp(r'^(CN|DR)-(\d{4})-(\d{6})$');

  factory ReferenceNumber.create(ReferenceKind kind, int year, int sequence) {
    if (sequence < 1 || sequence > 999999) {
      throw RangeError.range(sequence, 1, 999999, 'sequence');
    }
    return ReferenceNumber._(kind, year, sequence);
  }

  /// Parses user input leniently (case, surrounding spaces). Null if invalid.
  static ReferenceNumber? tryParse(String input) {
    final m = _pattern.firstMatch(input.trim().toUpperCase());
    if (m == null) return null;
    final kind = ReferenceKind.values.firstWhere((k) => k.prefix == m[1]);
    return ReferenceNumber._(kind, int.parse(m[2]!), int.parse(m[3]!));
  }

  @override
  String toString() =>
      '${kind.prefix}-$year-${sequence.toString().padLeft(6, '0')}';

  @override
  bool operator ==(Object other) =>
      other is ReferenceNumber && other.toString() == toString();

  @override
  int get hashCode => toString().hashCode;
}
