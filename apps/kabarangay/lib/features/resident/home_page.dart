import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import 'resident_widgets.dart';

typedef _HomeData = ({List<dynamic> concerns, List<dynamic> documents, List<dynamic> news, int unreadNews});

/// Resident home: greeting, big quick actions, recent updates, latest news.
class ResidentHomePage extends ConsumerStatefulWidget {
  const ResidentHomePage({super.key});

  @override
  ConsumerState<ResidentHomePage> createState() => _ResidentHomePageState();
}

class _ResidentHomePageState extends ConsumerState<ResidentHomePage> {
  int _version = 0;

  Future<_HomeData> _load() async {
    final api = ref.read(apiClientProvider);
    final r = await Future.wait([
      api.get('/api/concerns?pageSize=3'),
      api.get('/api/document-requests?pageSize=3'),
      api.get('/api/announcements?pageSize=3'),
    ]);
    return (
      concerns: r[0]['items'] as List,
      documents: r[1]['items'] as List,
      news: r[2]['items'] as List,
      unreadNews: r[2]['unread'] as int? ?? 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user!;
    final first = user.fullName.split(' ').first;
    return ResidentBody(
      onRefresh: () async {
        ref.invalidate(unreadNotificationsProvider);
        setState(() => _version++);
      },
      children: [
        Text('Maayong adlaw, $first!',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        Text('${user.profile['purok'] ?? ''} · Barangay San Andres',
            style: const TextStyle(color: KbColors.textMuted, fontSize: 16)),
        const SizedBox(height: KbSpace.lg),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            _QuickAction(Icons.report_gmailerrorred, 'Report a Concern', KbColors.teal600,
                () => context.push('/concerns/new')),
            _QuickAction(Icons.description_outlined, 'Request a Document', KbColors.info,
                () => context.push('/documents/new')),
            _QuickAction(Icons.track_changes, 'Track My Status', KbColors.warning,
                () => context.go('/concerns')),
            _QuickAction(Icons.campaign_outlined, 'Announcements', KbColors.navy800,
                () => context.go('/announcements')),
          ],
        ),
        const SizedBox(height: KbSpace.md),
        TapCard(
          onTap: () => context.push('/sms-mode'),
          color: const Color(0xFFFFFBEB),
          child: const Row(children: [
            Icon(Icons.sms_outlined, color: KbColors.warning, size: 32),
            SizedBox(width: 12),
            Expanded(
              child: Text('No mobile data? Use SMS Mode: report and check status by text message.',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            Icon(Icons.chevron_right),
          ]),
        ),
        const SizedBox(height: KbSpace.lg),
        Loader<_HomeData>(
          key: ValueKey(_version),
          load: _load,
          builder: (context, d, reload) {
            final updates = [
              for (final c in d.concerns.cast<Map<String, dynamic>>())
                (
                  icon: Icons.report_outlined,
                  title: '${c['title']}',
                  ref: '${c['referenceNo']}',
                  badge: StatusBadge.concern(ConcernStatus.fromCode(c['status'] as String)),
                  when: c['updatedAt'],
                  path: '/concerns/${c['referenceNo']}',
                ),
              for (final r in d.documents.cast<Map<String, dynamic>>())
                (
                  icon: Icons.description_outlined,
                  title: '${r['documentType']['name']}',
                  ref: '${r['referenceNo']}',
                  badge: StatusBadge.document(DocumentRequestStatus.fromCode(r['status'] as String)),
                  when: r['updatedAt'],
                  path: '/documents/${r['referenceNo']}',
                ),
            ]..sort((a, b) => '${b.when}'.compareTo('${a.when}'));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _SectionTitle('My recent submissions'),
              if (updates.isEmpty)
                const Card(
                  child: EmptyState(
                      icon: Icons.inbox_outlined,
                      message: 'Nothing yet. Your concerns and document requests will show here.'),
                )
              else
                for (final u in updates.take(4))
                  TapCard(
                    onTap: () => context.push(u.path),
                    child: Row(children: [
                      Icon(u.icon, color: KbColors.teal600),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(u.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${u.ref} · ${timeAgo(u.when)}',
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                        ]),
                      ),
                      u.badge,
                    ]),
                  ),
              const SizedBox(height: KbSpace.lg),
              _SectionTitle(
                  'Latest announcements${d.unreadNews > 0 ? ' (${d.unreadNews} new)' : ''}'),
              if (d.news.isEmpty)
                const Card(
                  child: EmptyState(
                      icon: Icons.campaign_outlined, message: 'No announcements yet.'),
                )
              else
                for (final a in d.news.cast<Map<String, dynamic>>())
                  TapCard(
                    onTap: () async {
                      await context.push('/announcements/${a['id']}');
                      if (mounted) setState(() => _version++);
                    },
                    child: Row(children: [
                      if (a['read'] != true)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: CircleAvatar(radius: 5, backgroundColor: KbColors.teal600),
                        ),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['title']}',
                              style: TextStyle(
                                  fontWeight: a['read'] == true ? FontWeight.w500 : FontWeight.w800)),
                          Text(formatDate(a['publishedAt']),
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right),
                    ]),
                  ),
            ]);
          },
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(KbSpace.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(KbSpace.radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: Colors.white, size: 34),
                Text(label,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      );
}
