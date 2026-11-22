import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/session.dart';
import 'resident_widgets.dart';

/// How to use SMS Mode (no internet needed). Keywords are provisional until
/// finalized in the design phase and printed in the user guide.
class SmsModePage extends ConsumerWidget {
  const SmsModePage({super.key});

  static const _commands = [
    ('REPORT', 'REPORT <your concern>', 'REPORT Baha sa Purok 3, barado ang kanal',
        'Send a basic text-only concern. You will get a reference number.'),
    ('STATUS', 'STATUS <reference>', 'STATUS CN-2026-000012',
        'Check the status of your concern.'),
    ('DOCSTATUS', 'DOCSTATUS <reference>', 'DOCSTATUS DR-2026-000005',
        'Check if your document request is ready.'),
    ('HELP', 'HELP', 'HELP', 'Get the list of commands.'),
    ('STOP / START', 'STOP or START', 'STOP',
        'Stop or restart important announcements by text.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verified = ref.watch(sessionProvider).user?.profile['mobileVerified'] == true;
    return Scaffold(
        appBar: residentAppBar('SMS Mode'),
        body: ResidentBody(children: [
          if (verified)
            const KbAlert(
                message: 'Your number is verified. You can use SMS Mode.',
                color: KbColors.success,
                icon: Icons.verified)
          else ...[
            const KbAlert(
              message: 'Verify your number first. Until then, only HELP works by text.',
              color: KbColors.warning,
              icon: Icons.info_outline,
            ),
            FilledButton.icon(
              onPressed: () => context.push('/profile/verify-phone'),
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verify my number'),
            ),
          ],
          const SizedBox(height: KbSpace.sm),
          const Text('No mobile data? Use regular text messages.',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text(
            'Text the barangay number from the mobile number you registered with. '
            'Turn off mobile data if you like; you only need cellular signal. '
            'Standard SMS charges from your network may apply.',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: KbSpace.md),
          for (final (word, format, example, what) in _commands)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(KbSpace.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(word,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800, color: KbColors.teal600)),
                  const SizedBox(height: 4),
                  Text(what, style: const TextStyle(fontSize: 15)),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: KbColors.background,
                      borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Format: $format',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
                      Text('Example: $example',
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 15, color: KbColors.textMuted)),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: KbSpace.md),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(KbSpace.md),
              child: Text(
                'Not possible by text: requesting documents, sending photos, and the '
                'barangay dashboard. These need the app or website with internet.\n\n'
                'For your privacy, status replies never include personal details, and only '
                'your registered number can check your own reference numbers.',
                style: TextStyle(fontSize: 15),
              ),
            ),
          ),
        ]),
      );
  }
}
