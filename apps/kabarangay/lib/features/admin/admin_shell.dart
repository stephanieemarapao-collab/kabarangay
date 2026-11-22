import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';

/// Whether the server runs with simulated SMS (shows the yellow strip).
final smsSimulatedProvider = FutureProvider<bool>((ref) async {
  try {
    final h = await ref.read(apiClientProvider).get('/health');
    return h['smsSimulated'] == true;
  } catch (_) {
    return false;
  }
});

class _NavItem {
  const _NavItem(this.path, this.icon, this.label);
  final String path;
  final IconData icon;
  final String label;
}

const _nav = [
  _NavItem('/admin', Icons.dashboard_rounded, 'Dashboard'),
  _NavItem('/admin/concerns', Icons.report_outlined, 'Manage Concerns'),
  _NavItem('/admin/documents', Icons.description_outlined, 'Document Requests'),
  _NavItem('/admin/announcements', Icons.campaign_outlined, 'Announcements'),
  _NavItem('/admin/residents', Icons.groups_outlined, 'Residents'),
  _NavItem('/admin/sms', Icons.sms_outlined, 'SMS'),
  _NavItem('/admin/logs', Icons.verified_user_outlined, 'Activity Logs'),
  _NavItem('/admin/account', Icons.key_outlined, 'Profile & Password'),
];

/// Officials' layout: navy sidebar on wide screens, drawer on phones.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final simulated = ref.watch(smsSimulatedProvider).value ?? false;
    final content = Column(children: [
      if (simulated) const SimulationBanner(),
      Expanded(child: child),
    ]);

    if (wide) {
      return Scaffold(
        body: Row(children: [
          SizedBox(width: 272, child: _Sidebar(location: location)),
          Expanded(child: content),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: KbColors.navy900,
        foregroundColor: Colors.white,
        title: const KbLogo(size: 30),
        toolbarHeight: 64,
      ),
      drawer: Drawer(
        width: 280,
        child: _Sidebar(location: location, closeOnTap: true),
      ),
      body: content,
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.location, this.closeOnTap = false});
  final String location;
  final bool closeOnTap;

  bool _active(String path) =>
      path == '/admin' ? location == '/admin' : location.startsWith(path);

  @override
  Widget build(BuildContext context, WidgetRef ref) => Container(
        color: KbColors.navy900,
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: KbLogo(size: 40),
            ),
            const SizedBox(height: KbSpace.lg),
            const Divider(color: Colors.white12),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 16, 12, 8),
              child: Text('ADMINISTRATION',
                  style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w600)),
            ),
            Expanded(
              child: ListView(children: [
                for (final item in _nav)
                  _NavTile(
                    item: item,
                    active: _active(item.path),
                    onTap: () {
                      if (closeOnTap) Navigator.of(context).pop();
                      context.go(item.path);
                    },
                  ),
              ]),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(KbSpace.radiusSm),
              ),
              child: const Row(children: [
                Icon(Icons.shield_outlined, color: KbColors.teal500, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Auto-logout after 15 min of inactivity',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                ),
              ]),
            ),
            const SizedBox(height: KbSpace.sm),
            _NavTile(
              item: const _NavItem('', Icons.logout, 'Log Out'),
              active: false,
              onTap: () async {
                final ok = await confirm(context,
                    title: 'Log out?',
                    message: 'You will need to sign in again to use the dashboard.',
                    action: 'Log Out');
                if (ok) await ref.read(sessionProvider.notifier).signOut();
              },
            ),
          ],
        ),
      );
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.active, required this.onTap});
  final _NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: active ? KbColors.teal600.withValues(alpha: 0.22) : Colors.transparent,
          borderRadius: BorderRadius.circular(KbSpace.radiusSm),
          child: InkWell(
            borderRadius: BorderRadius.circular(KbSpace.radiusSm),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: active
                  ? const BoxDecoration(
                      border: Border(left: BorderSide(color: KbColors.teal500, width: 3)))
                  : null,
              child: Row(children: [
                Icon(item.icon, color: active ? Colors.white : Colors.white70, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(item.label,
                      style: TextStyle(
                          color: active ? Colors.white : Colors.white70,
                          fontSize: 16,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Page title + subtitle with the signed-in official's chip on the right.
class AdminPageHeader extends ConsumerWidget {
  const AdminPageHeader({super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return Padding(
      padding: const EdgeInsets.only(bottom: KbSpace.lg),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: KbSpace.md,
        spacing: KbSpace.md,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(subtitle!,
                    style: const TextStyle(color: KbColors.textMuted, fontSize: 16)),
              ),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            ...actions.expand((a) => [a, const SizedBox(width: KbSpace.sm)]),
            if (user != null && wide)
              Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [BoxShadow(color: Color(0x11000000), blurRadius: 8)],
                ),
                child: Row(children: [
                  CircleAvatar(
                    backgroundColor: KbColors.teal600,
                    foregroundColor: Colors.white,
                    child: Text(user.initials,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(user.role.label,
                        style: const TextStyle(color: KbColors.textMuted, fontSize: 12)),
                  ]),
                ]),
              ),
          ]),
        ],
      ),
    );
  }
}

/// Scrollable page body with responsive padding.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.sizeOf(context).width >= 700 ? 36.0 : 16.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 48),
      children: children,
    );
  }
}
