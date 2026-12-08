import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';

import 'tokens.dart';

/// The KaBarangay emblem: a teal shield in a rounded tile.
class KbMark extends StatelessWidget {
  const KbMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: KbColors.tealGradient,
          borderRadius: BorderRadius.circular(size * 0.28),
          boxShadow: [
            BoxShadow(
                color: KbColors.teal600.withValues(alpha: 0.35),
                blurRadius: size * 0.3,
                offset: Offset(0, size * 0.08)),
          ],
        ),
        child: Stack(alignment: Alignment.center, children: [
          Icon(Icons.shield_rounded, color: Colors.white, size: size * 0.62),
          Padding(
            padding: EdgeInsets.only(top: size * 0.02),
            child: Icon(Icons.home_rounded, color: KbColors.teal600, size: size * 0.3),
          ),
        ]),
      );
}

/// Emblem + name, used on sign-in, the sidebar and app bars.
class KbLogo extends StatelessWidget {
  const KbLogo({super.key, this.size = 48, this.light = true, this.showPlace = true});
  final double size;
  final bool light;
  final bool showPlace;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KbMark(size: size),
          SizedBox(width: size * 0.28),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('KaBarangay',
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: size * 0.46,
                        height: 1.1,
                        letterSpacing: -0.3,
                        fontWeight: FontWeight.w800,
                        color: light ? Colors.white : KbColors.text)),
                if (showPlace)
                  Text('Barangay San Andres, Panaon',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: (size * 0.24).clamp(10, 14),
                          fontWeight: FontWeight.w500,
                          color: light ? Colors.white60 : KbColors.textMuted)),
              ],
            ),
          ),
        ],
      );
}

/// Colour-coded status pill with a small dot.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.color, this.dot = true});

  factory StatusBadge.concern(ConcernStatus s) =>
      StatusBadge(label: s.label, color: concernColor(s));
  factory StatusBadge.document(DocumentRequestStatus s) =>
      StatusBadge(label: s.label, color: documentColor(s));

  final String label;
  final Color color;
  final bool dot;

  static Color concernColor(ConcernStatus s) => switch (s) {
        ConcernStatus.submitted => KbColors.textMuted,
        ConcernStatus.underReview => KbColors.info,
        ConcernStatus.inProgress => KbColors.warning,
        ConcernStatus.resolved => KbColors.success,
        ConcernStatus.closed => KbColors.navy700,
        ConcernStatus.rejected => KbColors.error,
      };

  static Color documentColor(DocumentRequestStatus s) => switch (s) {
        DocumentRequestStatus.submitted => KbColors.textMuted,
        DocumentRequestStatus.underReview => KbColors.info,
        DocumentRequestStatus.processing => KbColors.warning,
        DocumentRequestStatus.printing => KbColors.info,
        DocumentRequestStatus.readyForPickup => KbColors.teal700,
        DocumentRequestStatus.claimed => KbColors.success,
        DocumentRequestStatus.rejected => KbColors.error,
        DocumentRequestStatus.cancelled => KbColors.navy700,
      };

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.18)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) ...[
            Container(
                width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Text(label,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w700, fontSize: 12, height: 1.2)),
        ]),
      );
}

/// Tinted rounded square holding an icon (KPI cards, list rows, actions).
class KbIconTile extends StatelessWidget {
  const KbIconTile(this.icon, {super.key, required this.color, this.size = 44, this.filled = false});
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: filled ? color : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.52),
      );
}

/// Message box for errors, warnings and confirmations.
class KbAlert extends StatelessWidget {
  const KbAlert(
      {super.key,
      required this.message,
      this.onClose,
      this.color = KbColors.error,
      this.icon = Icons.error_outline_rounded});
  final String message;
  final VoidCallback? onClose;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: KbSpace.sm),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Text(message,
                  style: TextStyle(color: color, fontWeight: FontWeight.w500, height: 1.45))),
          if (onClose != null)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onClose,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(Icons.close_rounded, color: color, size: 18, semanticLabel: 'Dismiss'),
              ),
            ),
        ]),
      );
}

/// Pulsing grey placeholder shown while content loads.
class KbSkeleton extends StatefulWidget {
  const KbSkeleton({super.key, this.width, this.height = 14, this.radius = 8});
  final double? width;
  final double height;
  final double radius;

  @override
  State<KbSkeleton> createState() => _KbSkeletonState();
}

class _KbSkeletonState extends State<KbSkeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: const Color(0xFFE6ECF2),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      );
}

/// Yellow strip shown only while the backend runs with simulated SMS.
class SimulationBanner extends StatelessWidget {
  const SimulationBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: const Color(0xFFFEF3C7),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 16),
        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.science_outlined, size: 16, color: Color(0xFF92400E)),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'Development mode: SMS is simulated. No real text messages are sent.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF92400E)),
            ),
          ),
        ]),
      );
}
