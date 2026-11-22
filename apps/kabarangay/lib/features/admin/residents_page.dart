import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'admin_shell.dart';
import 'common.dart';

/// Registered residents: search, deactivate, and reset forgotten passwords.
class ResidentsPage extends ConsumerStatefulWidget {
  const ResidentsPage({super.key});

  @override
  ConsumerState<ResidentsPage> createState() => _ResidentsPageState();
}

class _ResidentsPageState extends ConsumerState<ResidentsPage> {
  String _q = '';
  String? _purok;
  int _page = 1;
  int _version = 0;
  static const _size = 25;

  Future<void> _resetPassword(Map<String, dynamic> r) => resetPasswordFlow(
        context,
        () => ref.read(apiClientProvider).post('/api/admin/residents/${r['id']}/reset-password'),
        name: '${r['fullName']}',
        who: 'resident',
      );

  Future<void> _toggleActive(Map<String, dynamic> r) async {
    final active = r['isActive'] == true;
    final ok = await confirm(context,
        title: active ? 'Deactivate ${r['fullName']}?' : 'Activate ${r['fullName']}?',
        message: active
            ? 'They will be signed out and cannot sign in until the account is activated again. '
                'Their records are kept.'
            : 'They will be able to sign in again.',
        action: active ? 'Deactivate' : 'Activate',
        danger: active);
    if (!ok || !mounted) return;
    try {
      await ref
          .read(apiClientProvider)
          .patch('/api/admin/residents/${r['id']}/active', {'isActive': !active});
      if (!mounted) return;
      showMessage(context, active ? 'Account deactivated.' : 'Account activated.');
      setState(() => _version++);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final query = qs({'q': _q, 'purok': _purok, 'page': _page, 'pageSize': _size});
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'Residents', subtitle: 'Registered residents of Barangay San Andres.'),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: KbSpace.md, runSpacing: KbSpace.md, children: [
            SearchBox(
                hint: 'Search name or contact number',
                onChanged: (v) => setState(() {
                      _q = v;
                      _page = 1;
                    })),
            FilterDropdown(
              label: 'Purok',
              width: 160,
              value: _purok,
              options: {for (final p in puroks) p: p},
              onChanged: (v) => setState(() {
                _purok = v;
                _page = 1;
              }),
            ),
          ]),
          const SizedBox(height: KbSpace.lg),
          Loader<Map<String, dynamic>>(
            key: ValueKey('$query/$_version'),
            load: () => api.get('/api/admin/residents$query'),
            builder: (context, data, reload) {
              final items = (data['items'] as List).cast<Map<String, dynamic>>();
              if (items.isEmpty) {
                return const EmptyState(
                    icon: Icons.person_search_outlined, message: 'No residents found.');
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                HeaderRow(children: [
                  const Expanded(flex: 3, child: Text('Resident')),
                  if (wide) const Expanded(flex: 2, child: Text('Contact number')),
                  if (wide) const Expanded(flex: 2, child: Text('Submissions')),
                  const SizedBox(width: 96, child: Text('Account')),
                  const SizedBox(width: 48),
                ]),
                for (final r in items)
                  ListRow(onTap: null, children: [
                    Expanded(
                      flex: 3,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['fullName']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                            '${r['purok'] ?? '—'} · registered ${formatDate(r['createdAt'])}'
                            '${wide ? '' : ' · ${formatMobile(r['mobileNumber'])}'}',
                            style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                      ]),
                    ),
                    if (wide) Expanded(flex: 2, child: Text(formatMobile(r['mobileNumber']))),
                    if (wide)
                      Expanded(
                          flex: 2,
                          child: Text(
                              '${r['concernCount']} concerns · ${r['documentRequestCount']} requests')),
                    SizedBox(
                      width: 96,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: r['isActive'] == true
                            ? const StatusBadge(label: 'Active', color: KbColors.success)
                            : const StatusBadge(label: 'Inactive', color: KbColors.error),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: PopupMenuButton<String>(
                        tooltip: 'Actions',
                        onSelected: (v) =>
                            v == 'reset' ? _resetPassword(r) : _toggleActive(r),
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'reset', child: Text('Reset password')),
                          PopupMenuItem(
                              value: 'active',
                              child: Text(r['isActive'] == true ? 'Deactivate account' : 'Activate account')),
                        ],
                      ),
                    ),
                  ]),
                Pager(
                    page: _page,
                    hasMore: items.length == _size,
                    onChanged: (p) => setState(() => _page = p)),
              ]);
            },
          ),
        ]),
      ),
    ]);
  }
}
