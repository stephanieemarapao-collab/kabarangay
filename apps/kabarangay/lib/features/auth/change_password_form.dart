import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import 'form_bits.dart';

/// Change password form, used on the account page and for the forced change
/// after an official issues a temporary password.
class ChangePasswordForm extends ConsumerStatefulWidget {
  const ChangePasswordForm({super.key, this.onChanged});
  final VoidCallback? onChanged;

  @override
  ConsumerState<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends ConsumerState<ChangePasswordForm> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _fields = {};

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _fields = {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/api/auth/change-password',
          {'currentPassword': _current.text, 'newPassword': _next.text});
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      _current.clear();
      _next.clear();
      _confirm.clear();
      showMessage(context, 'Password changed. Your other devices were signed out.');
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _fields = e.fields;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) KbAlert(message: _error!),
            const FieldLabel('Current or temporary password'),
            TextFormField(
              controller: _current,
              obscureText: true,
              validator: (v) =>
                  Validators.required(v, 'Current password') ?? _fields['currentPassword'],
              decoration: const InputDecoration(prefixIcon: Icon(Icons.lock_outline)),
            ),
            const FieldLabel('New password'),
            TextFormField(
              controller: _next,
              obscureText: true,
              validator: (v) => Validators.password(v) ?? _fields['newPassword'],
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.lock_reset),
                  hintText: 'At least 8 characters, letters and numbers'),
            ),
            const FieldLabel('Confirm new password'),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => v != _next.text ? 'Passwords do not match.' : null,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.lock_outline)),
            ),
            const SizedBox(height: KbSpace.lg),
            BusyButton(
                busy: _busy, onPressed: _submit, icon: Icons.save, label: 'Change Password'),
          ],
        ),
      );
}

/// Full-screen page shown when the account has a temporary password.
class ForcedPasswordChangePage extends ConsumerWidget {
  const ForcedPasswordChangePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KbSpace.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(KbSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const KbLogo(light: false, size: 40),
                      const SizedBox(height: KbSpace.lg),
                      Text('Set a new password',
                          style: Theme.of(context).textTheme.headlineMedium),
                      const SizedBox(height: KbSpace.sm),
                      const Text(
                        'You signed in with a temporary password from the barangay. '
                        'Please choose your own password to continue.',
                        style: TextStyle(color: KbColors.textMuted),
                      ),
                      const SizedBox(height: KbSpace.md),
                      const ChangePasswordForm(),
                      const SizedBox(height: KbSpace.sm),
                      TextButton(
                        onPressed: () => ref.read(sessionProvider.notifier).signOut(),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
