import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import 'form_bits.dart';

/// Sign-in: residents use their full name, officials their username. On success the router opens the
/// resident portal or the admin dashboard, depending on the account's role.
class SignInForm extends ConsumerStatefulWidget {
  const SignInForm({super.key, this.initialUsername, this.successMessage, this.onForgotPassword});

  final String? initialUsername;
  final String? successMessage;

  /// Opens the Forgot Password form.
  final VoidCallback? onForgotPassword;

  @override
  ConsumerState<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends ConsumerState<SignInForm> {
  final _form = GlobalKey<FormState>();
  late final _user = TextEditingController(text: widget.initialUsername);
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  late String? _success = widget.successMessage;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _success = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).signIn(_user.text, _pass.text);
      // The router redirects automatically once the session changes.
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = ref.watch(sessionProvider.select((s) => s.notice));
    return AutofillGroup(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_success != null)
              KbAlert(
                  message: _success!,
                  color: KbColors.success,
                  icon: Icons.check_circle,
                  onClose: () => setState(() => _success = null))
            else if (notice != null && _error == null)
              KbAlert(message: notice, color: KbColors.info, icon: Icons.info_outline),
            if (_error != null)
              KbAlert(message: _error!, onClose: () => setState(() => _error = null)),
            const FieldLabel('Full name or username'),
            TextFormField(
              controller: _user,
              textCapitalization: TextCapitalization.words,
              validator: (v) => Validators.required(v, 'Full name or username'),
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.person_outline),
                  hintText: 'e.g. Juan D. Dela Cruz'),
              autocorrect: false,
            ),
            const FieldLabel('Password'),
            TextFormField(
              controller: _pass,
              obscureText: _obscure,
              validator: (v) => Validators.required(v, 'Password'),
              onFieldSubmitted: (_) => _submit(),
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.lock_outline),
                hintText: 'Enter your password',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(_obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: widget.onForgotPassword,
                child: const Text('Forgot Password?'),
              ),
            ),
            const SizedBox(height: KbSpace.sm),
            BusyButton(busy: _busy, onPressed: _submit, icon: Icons.login, label: 'Sign In'),
            const SizedBox(height: KbSpace.md),
            const Text(
              'Residents and barangay officials use the same sign-in. '
              'You will be taken to the right dashboard.',
              textAlign: TextAlign.center,
              style: TextStyle(color: KbColors.textMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
