import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import 'form_bits.dart';

/// Forgot password: the person enters the email address on their account and
/// we email a link to the Reset Password page. The reply is the same whether
/// or not the address is registered. No code from the barangay is needed.
class ForgotPasswordForm extends ConsumerStatefulWidget {
  const ForgotPasswordForm({super.key, required this.onCancel});

  final VoidCallback onCancel;

  @override
  ConsumerState<ForgotPasswordForm> createState() => _ForgotPasswordFormState();
}

class _ForgotPasswordFormState extends ConsumerState<ForgotPasswordForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;
  String? _info;
  Map<String, String> _serverFields = {};

  /// Seconds until another link may be asked for.
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    super.dispose();
  }

  void _startWait() {
    _timer?.cancel();
    setState(() => _wait = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _send({bool resend = false}) async {
    setState(() {
      _serverFields = {};
      _error = null;
    });
    if (!resend && !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .post('/api/auth/password-reset/request', {'email': _email.text.trim()});
      if (!mounted) return;
      setState(() {
        _sent = true;
        _info = resend
            ? 'If this email is on an account, a new link was sent. Only the newest link works.'
            : r['message'] as String?;
      });
      _startWait();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverFields = e.fields;
        _error = e.fields.isEmpty ? e.message : null;
      });
      _form.currentState?.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_error != null) KbAlert(message: _error!, onClose: () => setState(() => _error = null)),
        if (_sent) ...[
          KbAlert(
            message: _info ??
                'If an account uses this email address, we sent it a link to reset the password.',
            color: KbColors.info,
            icon: Icons.mark_email_read_outlined,
          ),
          Text('Sent to: ${_email.text.trim()}',
              style: const TextStyle(color: KbColors.textMuted)),
          const SizedBox(height: KbSpace.md),
          OutlinedButton.icon(
            onPressed: _busy || _wait > 0 ? null : () => _send(resend: true),
            icon: const Icon(Icons.refresh),
            label: Text(_wait > 0 ? 'Send a new link in $_wait s' : 'Send a new link'),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _sent = false;
                      _info = null;
                    }),
            child: const Text('Use a different email'),
          ),
        ] else ...[
          const Text(
            'Enter the email address on your account. We will send you a link to set a new password.',
            style: TextStyle(color: KbColors.textMuted),
          ),
          const FieldLabel('Email address'),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: (v) => Validators.email(v) ?? _serverFields['email'],
            onFieldSubmitted: (_) => _send(),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.email_outlined),
              hintText: 'you@example.com',
            ),
          ),
          const SizedBox(height: KbSpace.lg),
          BusyButton(
              busy: _busy, onPressed: _send, icon: Icons.send_outlined, label: 'Send Reset Link'),
        ],
        const SizedBox(height: KbSpace.sm),
        TextButton.icon(
          onPressed: _busy ? null : widget.onCancel,
          icon: const Icon(Icons.arrow_back),
          label: const Text('Back to Sign In'),
        ),
        const SizedBox(height: KbSpace.sm),
        const Text(
          'No email on your account, or cannot open it? Officials: ask the other official '
          '(Punong Barangay or Secretary) to reset your password. Residents: visit the barangay hall.',
          textAlign: TextAlign.center,
          style: TextStyle(color: KbColors.textMuted, fontSize: 13),
        ),
      ]),
    );
  }
}
