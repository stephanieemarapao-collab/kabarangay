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
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < steps.length; i++)
        Expanded(
          child: Column(children: [
            SizedBox(
              height: 34,
              child: Stack(alignment: Alignment.center, children: [
                // Connector line to the neighbours, filled up to the current step.
                Row(children: [
                  Expanded(
                    child: Container(
                        height: 3,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= current ? KbColors.teal600 : KbColors.border)),
                  ),
                  const SizedBox(width: 30),
                  Expanded(
                    child: Container(
                        height: 3,
                        color: i == steps.length - 1
                            ? Colors.transparent
                            : (i < current ? KbColors.teal600 : KbColors.border)),
                  ),
                ]),
                AnimatedContainer(
                  duration: KbMotion.normal,
                  width: i == current ? 34 : 28,
                  height: i == current ? 34 : 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= current ? KbColors.teal600 : Colors.white,
                    border: Border.all(
                        color: i <= current ? KbColors.teal600 : KbColors.borderStrong, width: 2),
                    boxShadow: i == current
                        ? [BoxShadow(color: KbColors.teal600.withValues(alpha: 0.35), blurRadius: 10)]
                        : null,
                  ),
                  child: Center(
                    child: i < current
                        ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                        : Text('${i + 1}',
                            style: TextStyle(
                                fontSize: 12.5,
                                color: i <= current ? Colors.white : KbColors.textMuted,
                                fontWeight: FontWeight.w800)),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Text(steps[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.5,
                    height: 1.25,
                    fontWeight: i == current ? FontWeight.w800 : FontWeight.w500,
                    color: i <= current ? KbColors.text : KbColors.textMuted)),
          ]),
        ),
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
    DocumentRequestStatus.printing,
    DocumentRequestStatus.readyForPickup,
    DocumentRequestStatus.claimed,
  ];
  return StepTracker(
    steps: const ['Pending', 'Review', 'Processing', 'Printing', 'Ready', 'Completed'],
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KbSpace.radius),
            border: Border.all(color: KbColors.border),
            boxShadow: KbShadows.card,
          ),
          child: Material(
            color: color ?? KbColors.card,
            borderRadius: BorderRadius.circular(KbSpace.radius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(padding: const EdgeInsets.all(14), child: child),
            ),
          ),
        ),
      );
}
