import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'resident_widgets.dart';

/// In-app notifications. Works even when push notifications are blocked.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  int _version = 0;

  String? _pathFor(String? target) {
    if (target == null) return null;
    if (target.startsWith('CN-')) return '/concerns/$target';
    if (target.startsWith('DR-')) return '/documents/$target';
    if (target.startsWith('ANN-')) return '/announcements/${target.substring(4)}';
    return null;
  }

  IconData _icon(String kind) => switch (kind) {
        'concern_status' => Icons.report_outlined,
        'document_status' => Icons.description_outlined,
        'announcement' => Icons.campaign_outlined,
        _ => Icons.notifications_outlined,
      };

  Future<void> _refresh() async {
    ref.invalidate(unreadNotificationsProvider);
    setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      appBar: residentAppBar('Notifications', actions: [
        TextButton(
          onPressed: () async {
            try {
              await api.post('/api/notifications/read-all');
              await _refresh();
            } on ApiException catch (e) {
              if (context.mounted) showMessage(context, e.message, error: true);
            }
          },
          child: const Text('Mark all read', style: TextStyle(color: Colors.white)),
        ),
      ]),
      body: Loader<Map<String, dynamic>>(
        key: ValueKey(_version),
        load: () => api.get('/api/notifications?pageSize=50'),
        builder: (context, data, reload) {
          final items = (data['items'] as List).cast<Map<String, dynamic>>();
          return ResidentBody(onRefresh: _refresh, children: [
            if (items.isEmpty)
              const Card(
                child: EmptyState(
                    icon: Icons.notifications_none, message: 'No notifications yet.'),
              )
            else
              for (final n in items)
                TapCard(
                  color: n['read'] == true ? null : const Color(0xFFF0FDFA),
                  onTap: () async {
                    if (n['read'] != true) {
                      try {
                        await api.post('/api/notifications/${n['id']}/read');
                      } catch (_) {}
                    }
                    final path = _pathFor(n['targetRef'] as String?);
                    if (path != null && context.mounted) await context.push(path);
                    await _refresh();
                  },
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(_icon(n['kind'] as String), color: KbColors.teal600),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${n['title']}',
                            style: TextStyle(
                                fontWeight: n['read'] == true ? FontWeight.w600 : FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text('${n['body']}'),
                        const SizedBox(height: 4),
                        Text(timeAgo(n['createdAt']),
                            style: const TextStyle(color: KbColors.textMuted, fontSize: 12)),
                      ]),
                    ),
                  ]),
                ),
          ]);
        },
      ),
    );
  }
}
