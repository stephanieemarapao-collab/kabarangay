import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'admin_shell.dart';
import 'labels.dart';

/// Officials' dashboard. Every number comes from the database.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  Future<(Map<String, dynamic>, List<dynamic>)> _load(ApiClient api) async {
    final stats = await api.get('/api/admin/stats');
    final logs = await api.get('/api/admin/activity-logs${qs({'pageSize': 6})}');
    return (stats, logs['items'] as List);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'Dashboard',
          subtitle: 'Manage concerns, document requests and announcements.'),
      Loader<(Map<String, dynamic>, List<dynamic>)>(
        load: () => _load(api),
        builder: (context, data, reload) {
          final (stats, logs) = data;
          final t = stats['totals'] as Map<String, dynamic>;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _KpiGrid(cards: [
              _Kpi(Icons.groups_rounded, 'Registered Residents', '${t['residents']}', KbColors.info),
              _Kpi(Icons.report_rounded, 'Total Concerns', '${t['concerns']}', KbColors.teal600),
              _Kpi(Icons.pending_actions, 'Pending Concerns', '${t['pendingConcerns']}', KbColors.warning),
              _Kpi(Icons.description_rounded, 'Pending Document Requests',
                  '${t['pendingDocumentRequests']}', KbColors.warning),
              _Kpi(Icons.inventory_2_rounded, 'Ready for Pickup', '${t['readyForPickup']}', KbColors.success),
              _Kpi(Icons.campaign_rounded, 'Published Announcements',
                  '${t['publishedAnnouncements']}', KbColors.navy800),
            ]),
            const SizedBox(height: KbSpace.lg),
            _TwoColumn(
              left: const _QuickActionCard(),
              right: _TodayCard(t: t),
            ),
            const SizedBox(height: KbSpace.lg),
            _TwoColumn(
              left: _RecentConcerns(items: stats['recentConcerns'] as List),
              right: _RecentActivity(items: logs),
            ),
            const SizedBox(height: KbSpace.lg),
            _TwoColumn(
              left: _RecentDocuments(items: stats['recentDocumentRequests'] as List),
              right: _StatusSummary(
                concerns: (stats['concernsByStatus'] as Map).cast<String, dynamic>(),
                documents: (stats['documentRequestsByStatus'] as Map).cast<String, dynamic>(),
              ),
            ),
            const SizedBox(height: KbSpace.md),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh')),
            ),
          ]);
        },
      ),
    ]);
  }
}

class _Kpi {
  const _Kpi(this.icon, this.label, this.value, this.color);
  final IconData icon;
  final String label;
  final String value;
  final Color color;
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.cards});
  final List<_Kpi> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * KbSpace.md) / cols;
        return Wrap(
          spacing: KbSpace.md,
          runSpacing: KbSpace.md,
          children: [
            for (final k in cards)
              SizedBox(
                width: w,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KbSpace.lg),
                    child: Row(children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: k.color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                        ),
                        child: Icon(k.icon, color: k.color, size: 28),
                      ),
                      const SizedBox(width: KbSpace.md),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(k.label, style: const TextStyle(color: KbColors.textMuted)),
                          const SizedBox(height: 4),
                          Text(k.value,
                              style: const TextStyle(
                                  fontSize: 28, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
          ],
        );
      });
}

class _TwoColumn extends StatelessWidget {
  const _TwoColumn({required this.left, required this.right});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 900
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: left),
                const SizedBox(width: KbSpace.lg),
                Expanded(flex: 2, child: right),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [left, const SizedBox(height: KbSpace.lg), right]),
      );
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(KbSpace.lg),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KbSpace.radius),
          gradient: const LinearGradient(
              colors: [KbColors.teal600, Color(0xFF0E5A6B), KbColors.navy800]),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: KbSpace.md,
          spacing: KbSpace.md,
          children: [
            const SizedBox(
              width: 420,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Post a barangay announcement',
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                SizedBox(height: 6),
                Text(
                    'Purok meetings, blood donation drives, assistance distribution. '
                    'Residents get it in the app, and you can see who has read it.',
                    style: TextStyle(color: Colors.white, fontSize: 15)),
              ]),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: KbColors.text,
                  minimumSize: const Size(0, 48)),
              onPressed: () => context.go('/admin/announcements/new'),
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('New Announcement'),
            ),
          ],
        ),
      );
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.t});
  final Map<String, dynamic> t;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: "Today's Activity",
        child: Row(children: [
          Expanded(child: _todayStat('New concerns', '${t['concernsToday']}', KbColors.teal600)),
          Expanded(
              child: _todayStat('New document requests', '${t['documentRequestsToday']}', KbColors.info)),
        ]),
      );

  Widget _todayStat(String label, String value, Color color) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: KbColors.textMuted)),
        Text(value, style: TextStyle(color: color, fontSize: 30, fontWeight: FontWeight.w800)),
      ]);
}

class _RecentConcerns extends StatelessWidget {
  const _RecentConcerns({required this.items});
  final List<dynamic> items;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Recent Concerns',
        action: TextButton(
            onPressed: () => context.go('/admin/concerns'), child: const Text('View all →')),
        child: items.isEmpty
            ? const EmptyState(icon: Icons.inbox_outlined, message: 'No concerns submitted yet.')
            : Column(children: [
                for (final c in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => context.go('/admin/concerns/${c['referenceNo']}'),
                    leading: CircleAvatar(
                      backgroundColor: KbColors.teal600.withValues(alpha: 0.12),
                      child: Icon(c['channel'] == 'sms' ? Icons.sms_outlined : Icons.report_outlined,
                          color: KbColors.teal600),
                    ),
                    title: Text('${c['title']}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${c['referenceNo']} · ${c['residentName']} · ${timeAgo(c['createdAt'])}'),
                    trailing: StatusBadge.concern(ConcernStatus.fromCode(c['status'] as String)),
                  ),
              ]),
      );
}

class _RecentDocuments extends StatelessWidget {
  const _RecentDocuments({required this.items});
  final List<dynamic> items;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Recent Document Requests',
        action: TextButton(
            onPressed: () => context.go('/admin/documents'), child: const Text('View all →')),
        child: items.isEmpty
            ? const EmptyState(
                icon: Icons.description_outlined, message: 'No document requests yet.')
            : Column(children: [
                for (final d in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => context.go('/admin/documents/${d['referenceNo']}'),
                    leading: CircleAvatar(
                      backgroundColor: KbColors.info.withValues(alpha: 0.12),
                      child: const Icon(Icons.description_outlined, color: KbColors.info),
                    ),
                    title: Text('${d['documentType']}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${d['referenceNo']} · ${d['residentName']} · ${timeAgo(d['createdAt'])}'),
                    trailing: StatusBadge.document(
                        DocumentRequestStatus.fromCode(d['status'] as String)),
                  ),
              ]),
      );
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({required this.items});
  final List<dynamic> items;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Recent Activity',
        action: TextButton(
            onPressed: () => context.go('/admin/logs'), child: const Text('Full log →')),
        child: items.isEmpty
            ? const EmptyState(icon: Icons.history, message: 'No activity yet.')
            : Column(children: [
                for (final l in items.cast<Map<String, dynamic>>())
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: CircleAvatar(
                            radius: 5, backgroundColor: actionColor(l['action'] as String)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(actionLabel(l['action'] as String),
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(actionDetails(l),
                              style: const TextStyle(color: KbColors.textMuted)),
                          Text(formatDateTime(l['createdAt']),
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 12)),
                        ]),
                      ),
                    ]),
                  ),
              ]),
      );
}

class _StatusSummary extends StatelessWidget {
  const _StatusSummary({required this.concerns, required this.documents});
  final Map<String, dynamic> concerns;
  final Map<String, dynamic> documents;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Status Summary',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Concerns', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in ConcernStatus.values)
              _chip(StatusBadge.concern(s), concerns[s.code]),
          ]),
          const SizedBox(height: KbSpace.md),
          const Text('Document requests', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in DocumentRequestStatus.values)
              _chip(StatusBadge.document(s), documents[s.code]),
          ]),
        ]),
      );

  Widget _chip(Widget badge, Object? n) => Row(mainAxisSize: MainAxisSize.min, children: [
        badge,
        const SizedBox(width: 4),
        Text('${n ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
      ]);
}
