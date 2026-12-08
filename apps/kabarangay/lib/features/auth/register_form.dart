import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import 'form_bits.dart';

/// Resident registration: full name, contact number, purok and a password.
/// No username: residents sign in with their full name, which is easiest
/// for older residents to remember.
class RegisterForm extends ConsumerStatefulWidget {
  const RegisterForm({super.key, required this.onRegistered});

  /// Called with the full name after the account is created.
  final ValueChanged<String> onRegistered;

  @override
  ConsumerState<RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends ConsumerState<RegisterForm> {
  final _form = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _purok;
  bool _obscure = true;
  bool _consent = false;
  bool _busy = false;
  String? _error;
  Map<String, String> _serverFields = {};

  @override
  void dispose() {
    for (final c in [_fullName, _mobile, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Shows the client-side check first, then any server message for the field.
  FormFieldValidator<String> _v(String field, FormFieldValidator<String> local) =>
      (value) => local(value) ?? _serverFields[field];

  Future<void> _submit() async {
    setState(() {
      _serverFields = {};
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    if (!_consent) {
      setState(() => _error = 'Please agree to the data privacy notice to continue.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/api/auth/register', {
        'fullName': _fullName.text.trim(),
        'mobileNumber': _mobile.text.trim(),
        'email': _email.text.trim(),
        'purok': _purok,
        'password': _password.text,
        'client': clientKind,
      });
      if (!mounted) return;
      widget.onRegistered(_fullName.text.trim());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _serverFields = e.fields;
      });
      _form.currentState!.validate(); // show server field messages
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                KbAlert(message: _error!, onClose: () => setState(() => _error = null)),
              const FieldLabel('Full name'),
              TextFormField(
                controller: _fullName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: _v('fullName', Validators.fullName),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.badge_outlined),
                    hintText: 'e.g. Juan D. Dela Cruz',
                    helperText: 'You will use your full name to sign in.'),
              ),
              const FieldLabel('Contact number'),
              TextFormField(
                controller: _mobile,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
                  LengthLimitingTextInputFormatter(16),
                ],
                validator: _v('mobileNumber', Validators.phMobile),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.phone_android),
                  hintText: '09XX XXX XXXX',
                  helperText: 'Used for barangay updates only.',
                ),
              ),
              const FieldLabel('Email (optional)'),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: _v('email', Validators.optionalEmail),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.email_outlined),
                  hintText: 'you@example.com',
                  helperText: 'Needed to reset your password if you forget it.',
                ),
              ),
              const FieldLabel('Purok'),
              DropdownButtonFormField<String>(
                initialValue: _purok,
                isExpanded: true,
                validator: _v('purok', Validators.purok),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.home_work_outlined),
                    hintText: 'Select your purok'),
                items: [
                  for (final p in puroks) DropdownMenuItem(value: p, child: Text(p)),
                ],
                onChanged: (v) => setState(() => _purok = v),
              ),
              const FieldLabel('Password'),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                validator: _v('password', Validators.password),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.lock_outline),
                  hintText: 'At least 8 characters, letters and numbers',
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    icon: Icon(_obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              const FieldLabel('Confirm password'),
              TextFormField(
                controller: _confirm,
                obscureText: _obscure,
                onFieldSubmitted: (_) => _submit(),
                validator: (v) =>
                    v != _password.text ? 'Passwords do not match.' : null,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.lock_outline),
                    hintText: 'Type your password again'),
              ),
              const SizedBox(height: KbSpace.md),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'I agree that Barangay San Andres may use my name, contact number '
                  'and purok only to process my concerns and requests, and may see '
                  'which announcements I have opened, in line with the Data Privacy '
                  'Act of 2012 (RA 10173).',
                  style: TextStyle(fontSize: 13, color: KbColors.textMuted),
                ),
              ),
              const SizedBox(height: KbSpace.md),
              BusyButton(
                busy: _busy,
                onPressed: _submit,
                icon: Icons.person_add_alt,
                label: 'Create Account',
              ),
            ],
          ),
        ),
      );
}
