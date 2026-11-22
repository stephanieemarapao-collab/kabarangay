import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'admin_shell.dart';
import 'common.dart';
import 'labels.dart';

/// Audit trail of sign-ins and administrative actions (RA 10173 accountability).
class ActivityLogsPage extends ConsumerStatefulWidget {
  const ActivityLogsPage({super.key});

  @override
  ConsumerState<ActivityLogsPage> createState() => _ActivityLogsPageState();
}

class _ActivityLogsPageState extends ConsumerState<ActivityLogsPage> {
  bool _officialsOnly = false;
  int _page = 1;
  static const _size = 30;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final query = qs({
      'scope': _officialsOnly ? 'officials' : null,
      'page': _page,
      'pageSize': _size,
    });
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'Activity Logs',
          subtitle: 'Sign-ins and every change made by barangay officials.'),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _officialsOnly,
            onChanged: (v) => setState(() {
              _officialsOnly = v;
              _page = 1;
            }),
            title: const Text('Show officials\' actions only'),
          ),
          const SizedBox(height: KbSpace.sm),
          Loader<Map<String, dynamic>>(
            key: ValueKey(query),
            load: () => api.get('/api/admin/activity-logs$query'),
            builder: (context, data, reload) {
              final items = (data['items'] as List).cast<Map<String, dynamic>>();
              if (items.isEmpty) {
                return const EmptyState(icon: Icons.history, message: 'No activity recorded.');
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final l in items)
                  ListRow(onTap: null, children: [
                    CircleAvatar(radius: 5, backgroundColor: actionColor(l['action'] as String)),
                    const SizedBox(width: KbSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(actionLabel(l['action'] as String),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(actionDetails(l), style: const TextStyle(color: KbColors.textMuted)),
                      ]),
                    ),
                    Text(formatDateTime(l['createdAt']),
                        style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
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
