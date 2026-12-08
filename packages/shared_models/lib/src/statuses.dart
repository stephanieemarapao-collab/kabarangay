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

/// Document request progress. Codes are stored in the database; the labels
/// are what residents and officials see ('submitted' shows as "Pending",
/// 'claimed' as "Completed").
enum DocumentRequestStatus {
  submitted('submitted', 'Pending', 'Your request has been received.'),
  underReview('under_review', 'Under Review',
      'The barangay is checking your request.'),
  processing('processing', 'Processing',
      'Your requested document is being prepared.'),
  printing('printing', 'Printing', 'Your document is currently being printed.'),
  readyForPickup('ready_for_pickup', 'Ready for Pickup',
      'Your requested document is ready for pickup. Please visit the Barangay Office to claim your document.'),
  claimed('claimed', 'Completed', 'You have already claimed your document.'),
  rejected('rejected', 'Rejected',
      'Your request was not approved. See the remarks for the reason.'),
  /// Older requests only: residents can no longer cancel.
  cancelled('cancelled', 'Cancelled', 'This request was cancelled.');

  const DocumentRequestStatus(this.code, this.label, this.explanation);
  final String code;
  final String label;
  final String explanation;

  bool get isFinal => this == claimed || this == rejected || this == cancelled;

  /// Allowed next statuses for an official's update.
  List<DocumentRequestStatus> get next => switch (this) {
        submitted => const [underReview, processing, rejected],
        underReview => const [processing, rejected],
        processing => const [printing, readyForPickup, rejected],
        printing => const [readyForPickup, processing],
        readyForPickup => const [claimed],
        claimed || rejected || cancelled => const [],
      };

  /// Statuses officials can choose from (cancelled is history only).
  static const workflow = [
    submitted, underReview, processing, printing, readyForPickup, claimed, rejected,
  ];

  static DocumentRequestStatus fromCode(String code) => values.firstWhere(
      (s) => s.code == code,
      orElse: () => throw ArgumentError.value(code, 'code'));
}
