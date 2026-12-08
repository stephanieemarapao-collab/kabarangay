import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import '../auth/change_password_form.dart';
import 'admin_shell.dart';
import 'common.dart';

/// The official's profile, password change, and (Punong Barangay only)
/// management of official accounts.
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  int _version = 0;

  Future<void> _addOfficial() async {
    final name = TextEditingController();
    final username = TextEditingController();
    final password = TextEditingController();
    var role = UserRole.secretary.code;
    String? error;
    Map<String, String> fields = {};
    final created = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Add official account'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (error != null) KbAlert(message: error!),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: [
                    for (final r in [UserRole.secretary, UserRole.punongBarangay])
                      DropdownMenuItem(value: r.code, child: Text(r.label)),
                  ],
                  onChanged: (v) => setD(() => role = v ?? role),
                ),
                const SizedBox(height: 12),
                TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                        labelText: 'Full name', errorText: fields['fullName'])),
                const SizedBox(height: 12),
                TextField(
                    controller: username,
                    autocorrect: false,
                    decoration: InputDecoration(
                        labelText: 'Username (used to sign in)',
                        hintText: 'e.g. secretary',
                        errorText: fields['username'])),
                const SizedBox(height: 12),
                TextField(
                    controller: password,
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: 'At least 8 characters, letters and numbers',
                        errorText: fields['password'])),
                const SizedBox(height: 8),
                const Text(
                    'Give the username and password to the official in person. '
                    'They can change the password later under Profile & Password.',
                    style: TextStyle(color: KbColors.textMuted, fontSize: 13)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () async {
                try {
                  final r = await ref.read(apiClientProvider).post('/api/admin/officials', {
                    'fullName': name.text,
                    'username': username.text,
                    'password': password.text,
                    'role': role,
                  });
                  if (c.mounted) Navigator.pop(c, r['username'] as String);
                } on ApiException catch (e) {
                  setD(() {
                    error = e.message;
                    fields = e.fields;
                  });
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    for (final ctrl in [name, username, password]) {
      ctrl.dispose();
    }
    if (created == null || !mounted) return;
    setState(() => _version++);
    showMessage(context, 'Account created. They sign in with username "$created".');
  }

  Future<void> _editEmail(String? current) async {
    final email = TextEditingController(text: current);
    String? error;
    var busy = false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('My email'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: 'Email (optional)',
                  hintText: 'you@example.com',
                  helperText: 'Used only to email you a link if you forget your password.',
                  helperMaxLines: 2,
                  errorText: error,
                  errorMaxLines: 2,
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: busy
                  ? null
                  : () async {
                final local = Validators.optionalEmail(email.text);
                setD(() => error = local);
                if (local != null) return;
                setD(() => busy = true);
                try {
                  await ref.read(apiClientProvider).patch('/api/auth/me/email', {'email': email.text.trim()});
                  if (c.mounted) Navigator.pop(c, true);
                } on ApiException catch (e) {
                  setD(() => error = e.fields['email'] ?? e.message);
                } finally {
                  if (c.mounted) setD(() => busy = false);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    email.dispose();
    if (saved != true || !mounted) return;
    await ref.read(sessionProvider.notifier).refresh();
    if (mounted) showMessage(context, 'Email saved.');
  }

  Future<void> _toggleOfficial(Map<String, dynamic> o) async {
    final active = o['isActive'] == true;
    final ok = await confirm(context,
        title: active ? 'Deactivate ${o['fullName']}?' : 'Activate ${o['fullName']}?',
        message: active
            ? 'They will be signed out and lose access to the dashboard.'
            : 'They will be able to sign in to the dashboard again.',
        action: active ? 'Deactivate' : 'Activate',
        danger: active);
    if (!ok || !mounted) return;
    try {
      await ref
          .read(apiClientProvider)
          .patch('/api/admin/officials/${o['id']}/active', {'isActive': !active});
      if (mounted) setState(() => _version++);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _resetOfficial(Map<String, dynamic> o) => resetPasswordFlow(
        context,
        () => ref.read(apiClientProvider).post('/api/admin/officials/${o['id']}/reset-password'),
        name: '${o['fullName']}',
        who: 'official',
      );

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user!;
    final isPb = user.role == UserRole.punongBarangay;
    final api = ref.read(apiClientProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1000;

    final profile = SectionCard(
      title: 'My Profile',
      child: Column(children: [
        InfoRow('Full name', user.fullName),
        InfoRow('Username', user.username),
        InfoRow('Role', user.role.label),
        Row(children: [
          Expanded(child: InfoRow('Email', user.email ?? 'None')),
          TextButton.icon(
            onPressed: () => _editEmail(user.email),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(user.email == null ? 'Add' : 'Change'),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'You sign in with your username. To change it, ask the Punong Barangay. '
            'Add an email so you can reset a forgotten password yourself.',
            style: TextStyle(color: KbColors.textMuted, fontSize: 13),
          ),
        ),
      ]),
    );
    const password = SectionCard(title: 'Change Password', child: ChangePasswordForm());

    final officials = SectionCard(
      title: 'Official Accounts',
      action: isPb
          ? FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: _addOfficial,
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Add official'))
          : null,
      child: Loader<Map<String, dynamic>>(
        key: ValueKey(_version),
        load: () => api.get('/api/admin/officials'),
        builder: (context, data, reload) => Column(children: [
          for (final o in (data['items'] as List).cast<Map<String, dynamic>>())
            ListRow(onTap: null, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${o['fullName']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                      '${UserRole.fromCode(o['role'] as String).label} · @${o['username']} · since ${formatDate(o['createdAt'])}',
                      style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                ]),
              ),
              o['isActive'] == true
                  ? const StatusBadge(label: 'Active', color: KbColors.success)
                  : const StatusBadge(label: 'Inactive', color: KbColors.error),
              if (o['id'] != user.id)
                IconButton(
                  tooltip: 'Reset password',
                  onPressed: () => _resetOfficial(o),
                  icon: const Icon(Icons.lock_reset),
                ),
              if (isPb && o['id'] != user.id)
                IconButton(
                  tooltip: o['isActive'] == true ? 'Deactivate' : 'Activate',
                  onPressed: () => _toggleOfficial(o),
                  icon: Icon(o['isActive'] == true ? Icons.block : Icons.check_circle_outline),
                ),
            ]),
          if (!isPb)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Only the Punong Barangay can add or deactivate official accounts. '
                  'If an official forgets their password, another official resets it with the lock button.',
                  style: TextStyle(color: KbColors.textMuted, fontSize: 13)),
            ),
        ]),
      ),
    );

    return AdminPage(children: [
      const AdminPageHeader(title: 'Profile & Password'),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(children: [profile, const SizedBox(height: KbSpace.lg), officials])),
          const SizedBox(width: KbSpace.lg),
          const Expanded(child: password),
        ])
      else ...[
        profile,
        const SizedBox(height: KbSpace.lg),
        password,
        const SizedBox(height: KbSpace.lg),
        officials,
      ],
    ]);
  }
}
