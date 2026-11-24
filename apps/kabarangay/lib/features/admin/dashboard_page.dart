import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session.dart';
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
    final user = ref.watch(sessionProvider).user;
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'Dashboard',
          subtitle: 'Concerns, document requests and announcements at a glance.'),
      _WelcomeBanner(name: user?.fullName.split(' ').first ?? '', role: user?.role.label ?? ''),
      const SizedBox(height: KbSpace.lg),
      Loader<(Map<String, dynamic>, List<dynamic>)>(
        load: () => _load(api),
        skeleton: const _KpiSkeleton(),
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
              left: _RecentConcerns(items: stats['recentConcerns'] as List),
              right: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _TodayCard(t: t),
                const SizedBox(height: KbSpace.lg),
                _RecentActivity(items: logs),
              ]),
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
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh data')),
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
        final cols = c.maxWidth >= 980 ? 3 : (c.maxWidth >= 600 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * KbSpace.md) / cols;
        return Wrap(
          spacing: KbSpace.md,
          runSpacing: KbSpace.md,
          children: [
            for (final k in cards)
              SizedBox(
                width: w,
                child: Container(
                  height: 112,
                  decoration: BoxDecoration(
                    color: KbColors.card,
                    borderRadius: BorderRadius.circular(KbSpace.radius),
                    border: Border.all(color: KbColors.border),
                    boxShadow: KbShadows.card,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(children: [
                    Container(width: 4, color: k.color),
                    const SizedBox(width: 20),
                    KbIconTile(k.icon, color: k.color, size: 52),
                    const SizedBox(width: KbSpace.md),
                    Expanded(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: double.tryParse(k.value) ?? 0),
                              duration: const Duration(milliseconds: 700),
                              curve: KbMotion.curve,
                              builder: (_, v, _) => Text(
                                  double.tryParse(k.value) == null ? k.value : '${v.round()}',
                                  style: const TextStyle(
                                      fontSize: 30, height: 1.1, fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5)),
                            ),
                            const SizedBox(height: 4),
                            Text(k.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: KbColors.textMuted, fontWeight: FontWeight.w600, fontSize: 13.5)),
                          ]),
                    ),
                    const SizedBox(width: KbSpace.md),
                  ]),
                ),
              ),
          ],
        );
      });
}

class _KpiSkeleton extends StatelessWidget {
  const _KpiSkeleton();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 980 ? 3 : (c.maxWidth >= 600 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * KbSpace.md) / cols;
        return Wrap(spacing: KbSpace.md, runSpacing: KbSpace.md, children: [
          for (var i = 0; i < 6; i++)
            Container(
              width: w,
              height: 112,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: KbColors.card,
                borderRadius: BorderRadius.circular(KbSpace.radius),
                border: Border.all(color: KbColors.border),
              ),
              child: const Row(children: [
                KbSkeleton(width: 52, height: 52, radius: 14),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KbSkeleton(width: 56, height: 24),
                        SizedBox(height: 10),
                        KbSkeleton(width: 140, height: 12),
                      ]),
                ),
              ]),
            ),
        ]);
      });
}

/// Greeting, today's date and the most used actions.
class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({required this.name, required this.role});
  final String name;
  final String role;

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December'];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final hour = now.hour;
    final greeting = hour < 12 ? 'Maayong buntag' : (hour < 18 ? 'Maayong hapon' : 'Maayong gabii');
    return Container(
      decoration: BoxDecoration(
        gradient: KbColors.heroGradient,
        borderRadius: BorderRadius.circular(KbSpace.radiusLg),
        boxShadow: KbShadows.raised,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned(
          right: -60,
          top: -80,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: KbColors.teal500.withValues(alpha: 0.10)),
          ),
        ),
        Positioned(
          right: 120,
          bottom: -110,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.04)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(28),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: KbSpace.lg,
            spacing: KbSpace.lg,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_days[now.weekday - 1]}, ${_months[now.month - 1]} ${now.day}, ${now.year}'
                          .toUpperCase(),
                      style: const TextStyle(
                          color: KbColors.teal500, fontSize: 12, letterSpacing: 1.2,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text('$greeting, $name!',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800,
                          letterSpacing: -0.4)),
                  const SizedBox(height: 6),
                  Text(
                      'Signed in as $role. Review new concerns, prepare requested documents, '
                      'and keep residents informed.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 15, height: 1.5)),
                ]),
              ),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: KbColors.navy900,
                      minimumSize: const Size(0, 46)),
                  onPressed: () => context.go('/admin/announcements/new'),
                  icon: const Icon(Icons.add_comment_outlined, size: 20),
                  label: const Text('New Announcement'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                      minimumSize: const Size(0, 46)),
                  onPressed: () => context.go('/admin/concerns'),
                  icon: const Icon(Icons.report_outlined, size: 20),
                  label: const Text('Review Concerns'),
                ),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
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

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.t});
  final Map<String, dynamic> t;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: "Today's Activity",
        icon: Icons.today_rounded,
        child: Row(children: [
          Expanded(child: _todayStat(Icons.report_outlined, 'New concerns', '${t['concernsToday']}', KbColors.teal600)),
          const SizedBox(width: 12),
          Expanded(
              child: _todayStat(Icons.description_outlined, 'Document requests',
                  '${t['documentRequestsToday']}', KbColors.info)),
        ]),
      );

  Widget _todayStat(IconData icon, String label, String value, Color color) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(color: color, fontSize: 28, height: 1.1, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
        ]),
      );
}

class _RecentConcerns extends StatelessWidget {
  const _RecentConcerns({required this.items});
  final List<dynamic> items;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Recent Concerns',
        icon: Icons.report_outlined,
        action: TextButton(
            onPressed: () => context.go('/admin/concerns'), child: const Text('View all')),
        child: items.isEmpty
            ? const EmptyState(icon: Icons.inbox_outlined, message: 'No concerns submitted yet.')
            : Column(children: [
                for (final c in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => context.go('/admin/concerns/${c['referenceNo']}'),
                    leading: KbIconTile(
                        c['channel'] == 'sms' ? Icons.sms_outlined : Icons.report_outlined,
                        color: KbColors.teal600, size: 42),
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
        icon: Icons.description_outlined,
        action: TextButton(
            onPressed: () => context.go('/admin/documents'), child: const Text('View all')),
        child: items.isEmpty
            ? const EmptyState(
                icon: Icons.description_outlined, message: 'No document requests yet.')
            : Column(children: [
                for (final d in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => context.go('/admin/documents/${d['referenceNo']}'),
                    leading: const KbIconTile(Icons.description_outlined, color: KbColors.info, size: 42),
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
        icon: Icons.history_rounded,
        action: TextButton(
            onPressed: () => context.go('/admin/logs'), child: const Text('Full log')),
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
        icon: Icons.insights_rounded,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _group('Concerns', [
            for (final s in ConcernStatus.values)
              (s.label, StatusBadge.concernColor(s), (concerns[s.code] as num?)?.toInt() ?? 0),
          ]),
          const SizedBox(height: KbSpace.lg),
          _group('Document requests', [
            for (final s in DocumentRequestStatus.values)
              (s.label, StatusBadge.documentColor(s), (documents[s.code] as num?)?.toInt() ?? 0),
          ]),
        ]),
      );

  Widget _group(String title, List<(String, Color, int)> rows) {
    final total = rows.fold<int>(0, (a, r) => a + r.$3);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const Spacer(),
        Text('$total total', style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
      ]),
      const SizedBox(height: 10),
      // One stacked bar showing the share of each status.
      ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: 10,
          child: total == 0
              ? Container(color: KbColors.border)
              : Row(children: [
                  for (final r in rows)
                    if (r.$3 > 0) Expanded(flex: r.$3, child: Container(color: r.$2)),
                ]),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 16, runSpacing: 8, children: [
        for (final r in rows)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: r.$2, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(r.$1, style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
            const SizedBox(width: 4),
            Text('${r.$3}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
      ]),
    ]);
  }
}
