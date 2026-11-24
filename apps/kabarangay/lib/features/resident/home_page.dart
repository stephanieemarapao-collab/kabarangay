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
        _WelcomeHeader(first: first, purok: '${user.profile['purok'] ?? ''}'),
        const SizedBox(height: KbSpace.lg),
        const _SectionTitle('Services'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: MediaQuery.sizeOf(context).width < 360 ? 1.0 : 1.18,
          children: [
            _QuickAction(Icons.report_gmailerrorred_rounded, 'Report a Concern',
                'Drainage, lights, garbage…', KbColors.teal600, () => context.push('/concerns/new')),
            _QuickAction(Icons.description_outlined, 'Request a Document',
                'Clearance, certificates', KbColors.info, () => context.push('/documents/new')),
            _QuickAction(Icons.timeline_rounded, 'Track My Status', 'See every update',
                KbColors.warning, () => context.go('/concerns')),
            _QuickAction(Icons.campaign_outlined, 'Announcements', 'News from the barangay',
                KbColors.navy700, () => context.go('/announcements')),
          ],
        ),
        const SizedBox(height: 12),
        TapCard(
          onTap: () => context.push('/sms-mode'),
          color: const Color(0xFFFFFBEB),
          child: const Row(children: [
            KbIconTile(Icons.sms_outlined, color: KbColors.warning, size: 42),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('No mobile data?', style: TextStyle(fontWeight: FontWeight.w800)),
                Text('Use SMS Mode to report and check status by text.',
                    style: TextStyle(color: KbColors.textMuted, fontSize: 13)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: KbColors.textMuted),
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
              _SectionTitle('My recent submissions',
                  action: updates.isEmpty ? null : ('See all', () => context.go('/concerns'))),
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
                      KbIconTile(u.icon, color: KbColors.teal600, size: 42),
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
              _SectionTitle('Latest announcements',
                  badge: d.unreadNews > 0 ? '${d.unreadNews} new' : null,
                  action: d.news.isEmpty ? null : ('See all', () => context.go('/announcements'))),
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
                      Stack(clipBehavior: Clip.none, children: [
                        const KbIconTile(Icons.campaign_outlined, color: KbColors.navy700, size: 42),
                        if (a['read'] != true)
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: KbColors.teal600,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                      ]),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['title']}',
                              style: TextStyle(
                                  fontWeight: a['read'] == true ? FontWeight.w500 : FontWeight.w800)),
                          Text(formatDate(a['publishedAt']),
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: KbColors.textMuted),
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
  const _SectionTitle(this.text, {this.badge, this.action});
  final String text;
  final String? badge;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Text(text, style: Theme.of(context).textTheme.titleLarge),
          if (badge != null) ...[
            const SizedBox(width: 8),
            StatusBadge(label: badge!, color: KbColors.teal700, dot: false),
          ],
          const Spacer(),
          if (action != null)
            TextButton(
              onPressed: action!.$2,
              style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
              child: Text(action!.$1),
            ),
        ]),
      );
}

/// Gradient greeting card at the top of the home screen.
class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({required this.first, required this.purok});
  final String first;
  final String purok;

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final greeting = h < 12 ? 'Maayong buntag' : (h < 18 ? 'Maayong hapon' : 'Maayong gabii');
    return Container(
      decoration: BoxDecoration(
        gradient: KbColors.heroGradient,
        borderRadius: BorderRadius.circular(KbSpace.radiusLg),
        boxShadow: KbShadows.raised,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned(
          right: -40,
          top: -50,
          child: Container(
            width: 170,
            height: 170,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: KbColors.teal500.withValues(alpha: 0.13)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$greeting,',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 15)),
                const SizedBox(height: 2),
                Text('$first!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800,
                        letterSpacing: -0.4)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.location_on_outlined, color: KbColors.teal500, size: 15),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text('$purok · San Andres, Panaon',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            const KbMark(size: 56),
          ]),
        ),
      ]),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(this.icon, this.label, this.hint, this.color, this.onTap);
  final IconData icon;
  final String label;
  final String hint;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KbSpace.radius),
          border: Border.all(color: KbColors.border),
          boxShadow: KbShadows.card,
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(KbSpace.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(children: [
                    KbIconTile(icon, color: color, size: 46, filled: true),
                    const Spacer(),
                    Icon(Icons.arrow_outward_rounded, color: color.withValues(alpha: 0.6), size: 18),
                  ]),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label,
                        maxLines: 2,
                        style: const TextStyle(
                            fontSize: 15.5, height: 1.2, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: KbColors.textMuted, fontSize: 12.5)),
                  ]),
                ],
              ),
            ),
          ),
        ),
      );
}
