import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import '../auth/form_bits.dart';
import 'resident_widgets.dart';

/// Verify the registered mobile number with a 6-digit code so it can use
/// SMS Mode (REPORT, STATUS, DOCSTATUS) and receive SMS announcements.
class VerifyPhonePage extends ConsumerStatefulWidget {
  const VerifyPhonePage({super.key});

  @override
  ConsumerState<VerifyPhonePage> createState() => _VerifyPhonePageState();
}

class _VerifyPhonePageState extends ConsumerState<VerifyPhonePage> {
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;
  String? _simulatedCode;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiClientProvider).post('/api/auth/me/phone/send-code');
      setState(() {
        _sent = true;
        _simulatedCode = r['simulatedCode'] as String?;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).post('/api/auth/me/phone/verify', {'code': _code.text.trim()});
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      showMessage(context, 'Number verified. You can now use SMS Mode.');
      context.pop();
    } on ApiException catch (e) {
      setState(() => _error = e.fields['code'] ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(sessionProvider).user!.profile;
    final verified = p['mobileVerified'] == true;
    return Scaffold(
      appBar: residentAppBar('Verify number for SMS'),
      body: ResidentBody(children: [
        if (_error != null) KbAlert(message: _error!),
        Text(formatMobile(p['mobileNumber']),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (verified)
          const KbAlert(
              message: 'This number is verified. You can use SMS Mode.',
              color: KbColors.success,
              icon: Icons.verified)
        else ...[
          const Text(
            'We will text a 6-digit code to this number. Enter it below to turn on '
            'SMS Mode for your account. To use a different number, edit your profile first.',
            textAlign: TextAlign.center,
            style: TextStyle(color: KbColors.textMuted),
          ),
          const SizedBox(height: KbSpace.lg),
          if (!_sent)
            BusyButton(busy: _busy, onPressed: _send, icon: Icons.sms_outlined, label: 'Send code')
          else ...[
            if (_simulatedCode != null)
              KbAlert(
                message: 'SIMULATION: no real SMS was sent. Your code is $_simulatedCode',
                color: KbColors.warning,
                icon: Icons.science_outlined,
              ),
            const FieldLabel('6-digit code'),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, letterSpacing: 8, fontWeight: FontWeight.w700),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(counterText: '', hintText: '000000'),
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: KbSpace.md),
            BusyButton(busy: _busy, onPressed: _verify, icon: Icons.check, label: 'Verify'),
            TextButton(
              onPressed: _busy ? null : _send,
              child: const Text('Send a new code'),
            ),
          ],
        ],
      ]),
    );
  }
}
