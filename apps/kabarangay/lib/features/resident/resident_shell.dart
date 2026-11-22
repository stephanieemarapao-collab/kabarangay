import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import 'resident_widgets.dart';

const _tabs = [
  ('/home', Icons.home_outlined, Icons.home, 'Home'),
  ('/concerns', Icons.report_outlined, Icons.report, 'Concerns'),
  ('/documents', Icons.description_outlined, Icons.description, 'Documents'),
  ('/announcements', Icons.campaign_outlined, Icons.campaign, 'News'),
  ('/profile', Icons.person_outline, Icons.person, 'Profile'),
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
        backgroundColor: KbColors.navy900,
        foregroundColor: Colors.white,
        toolbarHeight: 64,
        title: const KbLogo(size: 30),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            iconSize: 28,
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => context.go(_tabs[i].$1),
        indicatorColor: KbColors.teal600.withValues(alpha: 0.18),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(icon: Icon(t.$2), selectedIcon: Icon(t.$3), label: t.$4),
        ],
      ),
    );
  }
}
