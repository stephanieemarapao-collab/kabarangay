import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import 'form_bits.dart';

/// Opened from the emailed reset link (`/#/reset-password?token=...`). Checks
/// the link first, then asks for the new password twice. On success every
/// session of the account is ended and the person is sent to Sign In.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key, required this.token});

  final String token;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

enum _Stage { checking, ready, invalid, done }

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  _Stage _stage = _Stage.checking;
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _doneMessage;
  Map<String, String> _fields = {};

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (widget.token.isEmpty) {
      setState(() => _stage = _Stage.invalid);
      return;
    }
    try {
      final r = await ref
          .read(apiClientProvider)
          .post('/api/auth/password-reset/check', {'token': widget.token});
      if (mounted) setState(() => _stage = r['valid'] == true ? _Stage.ready : _Stage.invalid);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.ready; // let them try; /confirm checks again
          _error = 'Could not check the link: ${e.message}';
        });
      }
    }
  }

  Future<void> _submit() async {
    setState(() {
      _fields = {};
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(apiClientProvider).post('/api/auth/password-reset/confirm', {
        'token': widget.token,
        'newPassword': _password.text,
      });
      if (!mounted) return;
      _password.clear();
      _confirm.clear();
      setState(() {
        _stage = _Stage.done;
        _doneMessage = r['message'] as String? ??
            'Your password was changed. Sign in with your new password.';
      });
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) _toSignIn();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 410) {
        setState(() => _stage = _Stage.invalid);
      } else {
        setState(() {
          _fields = e.fields;
          _error = e.fields.isEmpty ? e.message : null;
        });
        _form.currentState!.validate();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// All sessions were ended on the server; forget this device's one too.
  bool _leaving = false;
  Future<void> _toSignIn() async {
    if (_leaving) return;
    _leaving = true;
    await ref.read(sessionProvider.notifier).endSession(
        _doneMessage ?? 'Your password was changed. Sign in with your new password.');
    if (mounted) context.go('/login');
  }

  Future<void> _backToLogin() async {
    if (ref.read(sessionProvider).user != null) {
      context.go('/');
    } else {
      context.go('/login');
    }
  }

  Widget _body() => switch (_stage) {
        _Stage.checking => const Padding(
            padding: EdgeInsets.all(KbSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
        _Stage.invalid => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const KbAlert(
              message: 'This reset link has expired or was already used. '
                  'Ask for a new link from the Sign In page (Forgot Password?).',
              icon: Icons.link_off,
            ),
            const SizedBox(height: KbSpace.md),
            FilledButton.icon(
              onPressed: _backToLogin,
              icon: const Icon(Icons.login),
              label: const Text('Go to Sign In'),
            ),
          ]),
        _Stage.done => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KbAlert(
              message: '${_doneMessage!} Taking you to Sign In...',
              color: KbColors.success,
              icon: Icons.check_circle_outline,
            ),
            const SizedBox(height: KbSpace.md),
            FilledButton.icon(
              onPressed: _toSignIn,
              icon: const Icon(Icons.login),
              label: const Text('Sign In'),
            ),
          ]),
        _Stage.ready => Form(
            key: _form,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_error != null)
                  KbAlert(message: _error!, onClose: () => setState(() => _error = null)),
                const FieldLabel('New password'),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => Validators.password(v) ?? _fields['newPassword'],
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.lock_outline),
                    hintText: 'At least 8 characters, letters and numbers',
                    errorMaxLines: 2,
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      icon: Icon(
                          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const FieldLabel('Confirm new password'),
                TextFormField(
                  controller: _confirm,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.newPassword],
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) => (v ?? '').isEmpty
                      ? 'Type the new password again.'
                      : v != _password.text
                          ? 'Passwords do not match.'
                          : null,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.lock_outline),
                    hintText: 'Type the new password again',
                  ),
                ),
                const SizedBox(height: KbSpace.lg),
                BusyButton(
                    busy: _busy,
                    onPressed: _submit,
                    icon: Icons.lock_reset,
                    label: 'Reset Password'),
                const SizedBox(height: KbSpace.sm),
                TextButton(
                  onPressed: _busy ? null : _backToLogin,
                  child: const Text('Cancel'),
                ),
              ]),
            ),
          ),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: KbColors.heroGradient),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KbSpace.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(children: [
                const KbLogo(size: 44),
                const SizedBox(height: KbSpace.lg),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(KbSpace.radiusLg),
                    boxShadow: KbShadows.raised,
                  ),
                  padding: const EdgeInsets.all(28),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Reset Password', style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: KbSpace.xs),
                    Text(
                      _stage == _Stage.done
                          ? 'All done.'
                          : 'Choose a new password for your KaBarangay account.',
                      style: const TextStyle(color: KbColors.textMuted, fontSize: 15),
                    ),
                    const SizedBox(height: KbSpace.lg),
                    _body(),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
