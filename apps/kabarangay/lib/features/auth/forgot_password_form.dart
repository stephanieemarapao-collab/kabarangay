import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import 'form_bits.dart';

/// Forgot password, for residents: a 6-digit code is sent by SMS to the
/// mobile number registered on the account; with it they set a new password.
/// Step 1 asks for the number, step 2 (the reset step) for the code and the
/// new password. No code from the barangay is needed.
class ForgotPasswordForm extends ConsumerStatefulWidget {
  const ForgotPasswordForm({super.key, required this.onDone, required this.onCancel});

  /// Called after the password was changed, with the mobile number used.
  final void Function(String mobileNumber, String message) onDone;
  final VoidCallback onCancel;

  @override
  ConsumerState<ForgotPasswordForm> createState() => _ForgotPasswordFormState();
}

class _ForgotPasswordFormState extends ConsumerState<ForgotPasswordForm> {
  final _form = GlobalKey<FormState>();
  final _mobile = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _codeSent = false;
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _info;
  Map<String, String> _serverFields = {};

  /// Seconds until another code may be asked for.
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_mobile, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  FormFieldValidator<String> _v(String field, FormFieldValidator<String> local) =>
      (value) => local(value) ?? _serverFields[field];

  void _startWait() {
    _timer?.cancel();
    setState(() => _wait = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  /// Runs [action] after checking the form ([check] false: resending a code,
  /// where the code and password fields are still empty).
  Future<void> _call(Future<void> Function() action, {bool check = true}) async {
    setState(() {
      _serverFields = {};
      _error = null;
    });
    if (check && !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverFields = e.fields;
        _error = e.fields.isEmpty ? e.message : null;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode({bool resend = false}) => _call(check: !resend, () async {
        final r = await ref.read(apiClientProvider).post('/api/auth/password-reset/request', {
          'mobileNumber': _mobile.text.trim(),
        });
        if (!mounted) return;
        setState(() {
          _codeSent = true;
          _info = resend ? 'A new code was sent if this number is registered. Only the newest code works.' : r['message'] as String?;
        });
        _startWait();
      });

  Future<void> _reset() => _call(() async {
        final r = await ref.read(apiClientProvider).post('/api/auth/password-reset/confirm', {
          'mobileNumber': _mobile.text.trim(),
          'code': _code.text.trim(),
          'newPassword': _password.text,
        });
        if (!mounted) return;
        widget.onDone(_mobile.text.trim(),
            r['message'] as String? ?? 'Your password was changed. Sign in with your new password.');
      });

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null) KbAlert(message: _error!, onClose: () => setState(() => _error = null)),
          if (_codeSent && _info != null)
            KbAlert(message: _info!, color: KbColors.info, icon: Icons.sms_outlined)
          else
            const Text(
              'Enter the mobile number registered on your account. We will text you a 6-digit code '
              'to set a new password.',
              style: TextStyle(color: KbColors.textMuted),
            ),
          const FieldLabel('Registered mobile number'),
          TextFormField(
            controller: _mobile,
            enabled: !_codeSent,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
              LengthLimitingTextInputFormatter(16),
            ],
            validator: _v('mobileNumber', Validators.phMobile),
            onFieldSubmitted: (_) => _codeSent ? null : _sendCode(),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.phone_android),
              hintText: '09XX XXX XXXX',
            ),
          ),
          if (!_codeSent) ...[
            const SizedBox(height: KbSpace.lg),
            BusyButton(busy: _busy, onPressed: _sendCode, icon: Icons.sms_outlined, label: 'Send Code'),
          ] else ...[
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _codeSent = false;
                          _info = null;
                          _code.clear();
                        }),
                child: const Text('Use a different number'),
              ),
            ),
            const FieldLabel('6-digit code'),
            TextFormField(
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              validator: _v(
                  'code',
                  (v) => RegExp(r'^\d{6}$').hasMatch(v ?? '')
                      ? null
                      : 'Enter the 6-digit code from the text message.'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.pin_outlined),
                hintText: '123456',
                counterText: '',
                errorMaxLines: 3,
              ),
            ),
            const FieldLabel('New password'),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.newPassword],
              validator: _v('newPassword', Validators.password),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.lock_outline),
                hintText: 'At least 8 characters, letters and numbers',
                errorMaxLines: 2,
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const FieldLabel('Confirm new password'),
            TextFormField(
              controller: _confirm,
              obscureText: _obscure,
              onFieldSubmitted: (_) => _reset(),
              validator: (v) => v != _password.text ? 'Passwords do not match.' : null,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.lock_outline),
                hintText: 'Type the new password again',
              ),
            ),
            const SizedBox(height: KbSpace.lg),
            BusyButton(busy: _busy, onPressed: _reset, icon: Icons.lock_reset, label: 'Reset Password'),
            const SizedBox(height: KbSpace.sm),
            TextButton(
              onPressed: _busy || _wait > 0 ? null : () => _sendCode(resend: true),
              child: Text(_wait > 0 ? 'Send a new code in $_wait s' : 'Send a new code'),
            ),
          ],
          const SizedBox(height: KbSpace.sm),
          TextButton.icon(
            onPressed: _busy ? null : widget.onCancel,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back to Sign In'),
          ),
          const SizedBox(height: KbSpace.sm),
          const Text(
            'Officials: ask the other official (Punong Barangay or Secretary) to reset your password. '
            'No access to your registered number? Visit the barangay hall.',
            textAlign: TextAlign.center,
            style: TextStyle(color: KbColors.textMuted, fontSize: 13),
          ),
        ]),
      ),
    );
  }
}
