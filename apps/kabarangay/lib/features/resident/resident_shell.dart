import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import 'resident_widgets.dart';

const _tabs = [
  ('/home', Icons.home_outlined, Icons.home_rounded, 'Home'),
  ('/concerns', Icons.report_outlined, Icons.report_rounded, 'Concerns'),
  ('/documents', Icons.description_outlined, Icons.description_rounded, 'Documents'),
  ('/announcements', Icons.campaign_outlined, Icons.campaign_rounded, 'News'),
  ('/profile', Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
];

/// Resident layout: top bar with notification bell, bottom navigation.
class ResidentShell extends ConsumerWidget {
  const ResidentShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  int get _index {
    for (var i = _tabs.length - 1; i >= 0; i--) {
      if (location.startsWith(_tabs[i].$1)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const KbLogo(size: 34),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                minimumSize: const Size(46, 46)),
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 26),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: AnimatedSwitcher(
        duration: KbMotion.normal,
        switchInCurve: KbMotion.curve,
        child: KeyedSubtree(key: ValueKey(_index), child: child),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: KbColors.border)),
          boxShadow: [BoxShadow(color: Color(0x0F0B1F3A), blurRadius: 16, offset: Offset(0, -4))],
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => context.go(_tabs[i].$1),
          destinations: [
            for (final t in _tabs)
              NavigationDestination(icon: Icon(t.$2), selectedIcon: Icon(t.$3), label: t.$4),
          ],
        ),
      ),
    );
  }
}
