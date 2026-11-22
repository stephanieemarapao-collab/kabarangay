import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';

import 'tokens.dart';

/// Shield logo mark used on login, splash and sidebar.
class KbLogo extends StatelessWidget {
  const KbLogo({super.key, this.size = 48, this.light = true});
  final double size;
  final bool light;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield, color: KbColors.teal500, size: size),
          SizedBox(width: size / 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('KaBarangay',
                  style: TextStyle(
                      fontSize: size * 0.5,
                      fontWeight: FontWeight.w800,
                      color: light ? Colors.white : KbColors.text)),
              Text('Barangay San Andres, Panaon',
                  style: TextStyle(
                      fontSize: size * 0.26,
                      color: light ? Colors.white70 : KbColors.textMuted)),
            ],
          ),
        ],
      );
}

/// Colour-coded status pill.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.color});

  factory StatusBadge.concern(ConcernStatus s) =>
      StatusBadge(label: s.label, color: _concernColor(s));
  factory StatusBadge.document(DocumentRequestStatus s) =>
      StatusBadge(label: s.label, color: _docColor(s));

  final String label;
  final Color color;

  static Color _concernColor(ConcernStatus s) => switch (s) {
        ConcernStatus.submitted => KbColors.textMuted,
        ConcernStatus.underReview => KbColors.info,
        ConcernStatus.inProgress => KbColors.warning,
        ConcernStatus.resolved => KbColors.success,
        ConcernStatus.closed => KbColors.navy800,
        ConcernStatus.rejected => KbColors.error,
      };

  static Color _docColor(DocumentRequestStatus s) => switch (s) {
        DocumentRequestStatus.submitted => KbColors.textMuted,
        DocumentRequestStatus.underReview => KbColors.info,
        DocumentRequestStatus.processing => KbColors.warning,
        DocumentRequestStatus.readyForPickup => KbColors.teal600,
        DocumentRequestStatus.claimed => KbColors.success,
        DocumentRequestStatus.rejected => KbColors.error,
        DocumentRequestStatus.cancelled => KbColors.navy800,
      };

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w600, fontSize: 12)),
      );
}

/// Dismissible error/info message box, as on the reference login page.
class KbAlert extends StatelessWidget {
  const KbAlert(
      {super.key,
      required this.message,
      this.onClose,
      this.color = KbColors.error,
      this.icon = Icons.error});
  final String message;
  final VoidCallback? onClose;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: KbSpace.sm),
        padding: const EdgeInsets.all(KbSpace.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          border: Border.all(color: color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
        ),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: KbSpace.sm),
          Expanded(child: Text(message, style: TextStyle(color: color))),
          if (onClose != null)
            IconButton(
                onPressed: onClose,
                icon: Icon(Icons.close, color: color, size: 18),
                tooltip: 'Dismiss'),
        ]),
      );
}

/// Yellow strip shown only while the backend runs with simulated SMS.
class SimulationBanner extends StatelessWidget {
  const SimulationBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: const Color(0xFFFCD34D),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        child: const Text(
          'DEVELOPMENT MODE: SMS is simulated. No real text messages are sent.',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF422006)),
        ),
      );
}
