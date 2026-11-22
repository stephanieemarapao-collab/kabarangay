import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';

/// Unread notification count for the bell badge. Invalidate after changes.
/// It also re-checks every 30 seconds and when the app returns to the
/// foreground, so updates made by officials show up without a manual refresh.
final unreadNotificationsProvider = FutureProvider.autoDispose<int>((ref) async {
  final timer = Timer(const Duration(seconds: 30), ref.invalidateSelf);
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    timer.cancel();
    lifecycle.dispose();
  });
  final r = await ref.read(apiClientProvider).get('/api/notifications?pageSize=1');
  return r['unread'] as int? ?? 0;
});

/// Centers content at a phone-friendly width on large screens.
class ResidentBody extends StatelessWidget {
  const ResidentBody({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Plain app bar for pushed resident pages (with back arrow).
PreferredSizeWidget residentAppBar(String title, {List<Widget>? actions}) => AppBar(
      backgroundColor: KbColors.navy900,
      foregroundColor: Colors.white,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      actions: actions,
    );

/// Horizontal progress through the main steps of a workflow, e.g.
/// Submitted → Under Review → In Progress → Resolved.
class StepTracker extends StatelessWidget {
  const StepTracker({super.key, required this.steps, required this.current, this.stoppedLabel});

  final List<String> steps;

  /// Index of the current step; -1 when the item left the normal path.
  final int current;

  /// Shown instead of the steps when stopped (e.g. "Rejected").
  final String? stoppedLabel;

  @override
  Widget build(BuildContext context) {
    if (current < 0) {
      return KbAlert(
          message: stoppedLabel ?? 'This item is closed.',
          color: KbColors.textMuted,
          icon: Icons.info_outline);
    }
    return Row(children: [
      for (var i = 0; i < steps.length; i++) ...[
        Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: i <= current ? KbColors.teal600 : KbColors.border,
              child: i < current
                  ? const Icon(Icons.check, size: 18, color: Colors.white)
                  : Text('${i + 1}',
                      style: TextStyle(
                          color: i <= current ? Colors.white : KbColors.textMuted,
                          fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 6),
            Text(steps[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
                    color: i <= current ? KbColors.text : KbColors.textMuted)),
          ]),
        ),
      ],
    ]);
  }
}

/// Tracker for a concern status.
StepTracker concernTracker(ConcernStatus s) {
  const path = [
    ConcernStatus.submitted,
    ConcernStatus.underReview,
    ConcernStatus.inProgress,
    ConcernStatus.resolved,
  ];
  return StepTracker(
    steps: [for (final p in path) p.label],
    current: path.indexOf(s),
    stoppedLabel: '${s.label}: ${s.explanation}',
  );
}

/// Tracker for a document request status.
StepTracker documentTracker(DocumentRequestStatus s) {
  const path = [
    DocumentRequestStatus.submitted,
    DocumentRequestStatus.underReview,
    DocumentRequestStatus.processing,
    DocumentRequestStatus.readyForPickup,
    DocumentRequestStatus.claimed,
  ];
  return StepTracker(
    steps: const ['Submitted', 'Review', 'Processing', 'Ready', 'Claimed'],
    current: path.indexOf(s),
    stoppedLabel: '${s.label}: ${s.explanation}',
  );
}

/// Big tappable card used for quick actions and list items.
class TapCard extends StatelessWidget {
  const TapCard({super.key, required this.onTap, required this.child, this.color});
  final VoidCallback onTap;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(KbSpace.md), child: child),
        ),
      );
}
