import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../admin/labels.dart' show announcementCategories;
import 'resident_widgets.dart';

IconData _categoryIcon(String? c) => switch (c) {
      'meeting' => Icons.groups_outlined,
      'health' => Icons.bloodtype_outlined,
      'assistance' => Icons.volunteer_activism_outlined,
      'activity' => Icons.event_outlined,
      'emergency' => Icons.warning_amber_rounded,
      _ => Icons.campaign_outlined,
    };

/// Barangay Announcements tab. New (unread) ones are bold with a dot.
class AnnouncementsListPage extends ConsumerStatefulWidget {
  const AnnouncementsListPage({super.key});

  @override
  ConsumerState<AnnouncementsListPage> createState() => _AnnouncementsListPageState();
}

class _AnnouncementsListPageState extends ConsumerState<AnnouncementsListPage> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return ResidentBody(
      onRefresh: () async => setState(() => _version++),
      children: [
        Text('Barangay Announcements', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: KbSpace.md),
        Loader<Map<String, dynamic>>(
          key: ValueKey(_version),
          load: () => api.get('/api/announcements?pageSize=50'),
          builder: (context, data, reload) {
            final items = (data['items'] as List).cast<Map<String, dynamic>>();
            if (items.isEmpty) {
              return const Card(
                child: EmptyState(icon: Icons.campaign_outlined, message: 'No announcements yet.'),
              );
            }
            return Column(children: [
              for (final a in items)
                TapCard(
                  onTap: () async {
                    await context.push('/announcements/${a['id']}');
                    if (mounted) setState(() => _version++);
                  },
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(
                      backgroundColor: (a['category'] == 'emergency' ? KbColors.error : KbColors.teal600)
                          .withValues(alpha: 0.12),
                      child: Icon(_categoryIcon(a['category'] as String?),
                          color: a['category'] == 'emergency' ? KbColors.error : KbColors.teal600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(
                            child: Text('${a['title']}',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: a['read'] == true ? FontWeight.w500 : FontWeight.w800)),
                          ),
                          if (a['read'] != true)
                            const StatusBadge(label: 'New', color: KbColors.teal600),
                        ]),
                        const SizedBox(height: 4),
                        Text('${a['body']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: KbColors.textMuted)),
                        const SizedBox(height: 4),
                        Text(formatDate(a['publishedAt']),
                            style: const TextStyle(color: KbColors.textMuted, fontSize: 12)),
                      ]),
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

/// Opening an announcement marks it read for the barangay's "who read" list.
class AnnouncementDetailPage extends ConsumerWidget {
  const AnnouncementDetailPage({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      appBar: residentAppBar('Announcement'),
      body: Loader<Map<String, dynamic>>(
        load: () async {
          final a = (await api.get('/api/announcements/$id'))['announcement'] as Map<String, dynamic>;
          ref.invalidate(unreadNotificationsProvider);
          return a;
        },
        builder: (context, a, reload) => ResidentBody(children: [
          Row(children: [
            Icon(_categoryIcon(a['category'] as String?), color: KbColors.teal600),
            const SizedBox(width: 8),
            Text(announcementCategories[a['category']] ?? 'Announcement',
                style: const TextStyle(color: KbColors.teal600, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          Text('${a['title']}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Posted ${formatDateTime(a['publishedAt'])}',
              style: const TextStyle(color: KbColors.textMuted)),
          const SizedBox(height: KbSpace.lg),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(KbSpace.lg),
              child: SelectableText('${a['body']}', style: const TextStyle(fontSize: 17, height: 1.5)),
            ),
          ),
        ]),
      ),
    );
  }
}
