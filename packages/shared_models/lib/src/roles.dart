/// User roles. Only [punongBarangay] and [secretary] may use the admin dashboard.
enum UserRole {
  resident('resident', 'Resident'),
  punongBarangay('punong_barangay', 'Punong Barangay'),
  secretary('secretary', 'Barangay Secretary');

  const UserRole(this.code, this.label);

  /// Value stored in the database and sent over the API.
  final String code;
  final String label;

  bool get isAdmin => this != UserRole.resident;

  static UserRole fromCode(String code) => UserRole.values.firstWhere(
        (r) => r.code == code,
        orElse: () => throw ArgumentError.value(code, 'code', 'Unknown role'),
      );
}
