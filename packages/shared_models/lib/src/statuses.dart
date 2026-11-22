/// Proposed status workflows (see docs/PLANNING.md §2). Names are provisional
/// until validated with the barangay officials.
enum ConcernStatus {
  submitted('submitted', 'Submitted',
      'Your concern was received and is waiting to be reviewed.'),
  underReview('under_review', 'Under Review',
      'Barangay officials are reviewing your concern.'),
  inProgress('in_progress', 'In Progress', 'Action on your concern is ongoing.'),
  resolved('resolved', 'Resolved', 'Your concern has been resolved.'),
  closed('closed', 'Closed',
      'Closed by the barangay. Disputes are settled in person through the Katarungang Pambarangay.'),
  rejected('rejected', 'Rejected',
      'The barangay could not act on this concern. See the remarks for the reason.');

  const ConcernStatus(this.code, this.label, this.explanation);
  final String code;
  final String label;
  final String explanation;

  bool get isFinal => this == resolved || this == closed || this == rejected;

  /// Allowed next statuses for an admin update.
  List<ConcernStatus> get next => switch (this) {
        submitted => const [underReview, rejected, closed],
        underReview => const [inProgress, resolved, rejected, closed],
        inProgress => const [resolved, closed],
        resolved || closed || rejected => const [],
      };

  static ConcernStatus fromCode(String code) => values.firstWhere(
      (s) => s.code == code,
      orElse: () => throw ArgumentError.value(code, 'code'));
}

enum DocumentRequestStatus {
  submitted('submitted', 'Submitted',
      'Your request was received and is waiting to be reviewed.'),
  underReview('under_review', 'Under Review',
      'The barangay secretary is checking your details.'),
  processing('processing', 'Processing', 'Your document is being prepared.'),
  readyForPickup('ready_for_pickup', 'Ready for Pickup',
      'Claim your document in person at the barangay hall. Any fee is paid upon pickup.'),
  claimed('claimed', 'Claimed', 'You have claimed this document.'),
  rejected('rejected', 'Rejected',
      'The request could not be processed. See the remarks for the reason.'),
  cancelled('cancelled', 'Cancelled', 'This request was cancelled.');

  const DocumentRequestStatus(this.code, this.label, this.explanation);
  final String code;
  final String label;
  final String explanation;

  bool get isFinal => this == claimed || this == rejected || this == cancelled;

  List<DocumentRequestStatus> get next => switch (this) {
        submitted => const [underReview, rejected, cancelled],
        underReview => const [processing, rejected],
        processing => const [readyForPickup, rejected],
        readyForPickup => const [claimed],
        claimed || rejected || cancelled => const [],
      };

  static DocumentRequestStatus fromCode(String code) => values.firstWhere(
      (s) => s.code == code,
      orElse: () => throw ArgumentError.value(code, 'code'));
}
