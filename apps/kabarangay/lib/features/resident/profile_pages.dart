import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import '../auth/change_password_form.dart';
import '../auth/form_bits.dart';
import 'resident_widgets.dart';

/// Profile tab: who you are, plus links to settings.
class ResidentProfilePage extends ConsumerWidget {
  const ResidentProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user!;
    final p = user.profile;
    return ResidentBody(children: [
      Center(
        child: CircleAvatar(
          radius: 40,
          backgroundColor: KbColors.teal600,
          child: Text(user.initials,
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(height: 12),
      Text(user.fullName,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      Text('Resident · ${p['purok'] ?? ''}',
          textAlign: TextAlign.center, style: const TextStyle(color: KbColors.textMuted)),
      const SizedBox(height: KbSpace.lg),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(KbSpace.md),
          child: Column(children: [
            InfoRow('Contact number', formatMobile(p['mobileNumber'])),
            InfoRow('Email', user.email ?? 'None (add one to reset a forgotten password)'),
            InfoRow('Purok', p['purok'] as String?),
            InfoRow('Address', p['address'] as String?),
            InfoRow('Birth date', p['birthDate'] == null ? null : formatDate(p['birthDate'])),
            InfoRow('SMS announcements', p['smsOptIn'] == false ? 'Off' : 'On'),
          ]),
        ),
      ),
      const SizedBox(height: KbSpace.md),
      Card(
        child: Column(children: [
          _Tile(Icons.edit_outlined, 'Edit my profile', () => context.push('/profile/edit')),
          const Divider(height: 1),
          _Tile(Icons.lock_outline, 'Change password', () => context.push('/profile/password')),
          const Divider(height: 1),
          _Tile(Icons.notifications_outlined, 'Notifications', () => context.push('/notifications')),
        ]),
      ),
      const SizedBox(height: KbSpace.md),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
            foregroundColor: KbColors.error, minimumSize: const Size.fromHeight(52)),
        onPressed: () async {
          final ok = await confirm(context,
              title: 'Sign out?', message: 'You will need your full name and password to sign in again.',
              action: 'Sign out');
          if (ok) await ref.read(sessionProvider.notifier).signOut();
        },
        icon: const Icon(Icons.logout),
        label: const Text('Sign out'),
      ),
      const SizedBox(height: KbSpace.md),
      const Text(
        'Your information is used only for barangay services, in line with the '
        'Data Privacy Act of 2012 (RA 10173).',
        textAlign: TextAlign.center,
        style: TextStyle(color: KbColors.textMuted, fontSize: 12),
      ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: KbColors.teal600),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
        minTileHeight: 56,
      );
}

/// Account Settings: edit name, contact number, purok, address, SMS opt-in.
class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final AppUser _user = ref.read(sessionProvider).user!;
  late final _name = TextEditingController(text: _user.fullName);
  late final _mobile = TextEditingController(text: formatMobile(_user.profile['mobileNumber']));
  late final _address = TextEditingController(text: _user.profile['address'] as String?);
  late final _email = TextEditingController(text: _user.email);
  late String? _purok = _user.profile['purok'] as String?;
  late bool _smsOptIn = _user.profile['smsOptIn'] != false;
  bool _busy = false;
  String? _error;
  Map<String, String> _fields = {};

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _address.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _error = null;
      _fields = {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).patch('/api/auth/me/profile', {
        'fullName': _name.text.trim(),
        'mobileNumber': _mobile.text.trim(),
        'email': _email.text.trim(),
        'purok': _purok,
        'address': _address.text.trim(),
        if (_user.profile['birthDate'] != null) 'birthDate': _user.profile['birthDate'],
        'smsOptIn': _smsOptIn,
      });
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      showMessage(context, 'Profile saved.');
      context.pop();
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
  Widget build(BuildContext context) => Scaffold(
        appBar: residentAppBar('Edit my profile'),
        body: Form(
          key: _form,
          child: ResidentBody(children: [
            if (_error != null) KbAlert(message: _error!),
            const FieldLabel('Full name (you sign in with this)'),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              validator: (v) => Validators.fullName(v) ?? _fields['fullName'],
            ),
            const FieldLabel('Contact number'),
            TextFormField(
              controller: _mobile,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
                LengthLimitingTextInputFormatter(16),
              ],
              validator: (v) => Validators.phMobile(v) ?? _fields['mobileNumber'],
            ),
            const FieldLabel('Email (optional)'),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: (v) => Validators.optionalEmail(v) ?? _fields['email'],
              decoration: const InputDecoration(
                hintText: 'you@example.com',
                helperText: 'Needed to reset your password if you forget it.',
              ),
            ),
            const FieldLabel('Purok'),
            DropdownButtonFormField<String>(
              initialValue: puroks.contains(_purok) ? _purok : null,
              validator: (v) => Validators.purok(v) ?? _fields['purok'],
              items: [for (final p in puroks) DropdownMenuItem(value: p, child: Text(p))],
              onChanged: (v) => setState(() => _purok = v),
            ),
            const FieldLabel('Address (optional)'),
            TextFormField(controller: _address, maxLength: 200),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _smsOptIn,
              onChanged: (v) => setState(() => _smsOptIn = v),
              title: const Text('Receive important announcements by text message'),
            ),
            const SizedBox(height: KbSpace.md),
            BusyButton(busy: _busy, onPressed: _save, icon: Icons.save, label: 'Save'),
          ]),
        ),
      );
}

class ResidentPasswordPage extends StatelessWidget {
  const ResidentPasswordPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: residentAppBar('Change password'),
        body: ResidentBody(children: [
          ChangePasswordForm(onChanged: () => context.pop()),
        ]),
      );
}
