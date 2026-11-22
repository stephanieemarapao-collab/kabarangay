import 'package:flutter/material.dart';

import 'package:shared_ui/shared_ui.dart';

/// Bold label above a form field, as in the reference design.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: KbSpace.sm, top: KbSpace.md),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

/// Primary action button that shows a spinner while [busy].
class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.busy,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final bool busy;

  /// Null shows the button disabled.
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Icon(icon),
        label: Text(label),
      );
}
