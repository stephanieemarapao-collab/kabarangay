/// Proposed concern categories — to be validated with barangay officials.
enum ConcernCategory {
  infrastructure('infrastructure', 'Roads & Infrastructure'),
  sanitation('sanitation', 'Garbage & Sanitation'),
  water('water', 'Water & Drainage'),
  peaceOrder('peace_order', 'Peace & Order'),
  health('health', 'Health'),
  disaster('disaster', 'Disaster & Safety'),
  others('others', 'Others');

  const ConcernCategory(this.code, this.label);
  final String code;
  final String label;

  static ConcernCategory? tryCode(String? code) {
    for (final c in values) {
      if (c.code == code) return c;
    }
    return null;
  }
}

enum ConcernPriority { low, normal, high, urgent }

enum AnnouncementStatus { draft, published, archived }
