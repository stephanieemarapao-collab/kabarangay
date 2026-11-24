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

/// Sidebar collapsed to icons (medium screens); kept across page changes.
final _collapsed = ValueNotifier<bool>(false);

class _NavItem {
  const _NavItem(this.path, this.icon, this.activeIcon, this.label);
  final String path;
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

const _sections = [
  ('OVERVIEW', [
    _NavItem('/admin', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Dashboard'),
  ]),
  ('SERVICES', [
    _NavItem('/admin/concerns', Icons.report_outlined, Icons.report_rounded, 'Manage Concerns'),
    _NavItem('/admin/documents', Icons.description_outlined, Icons.description_rounded, 'Document Requests'),
    _NavItem('/admin/announcements', Icons.campaign_outlined, Icons.campaign_rounded, 'Announcements'),
  ]),
  ('COMMUNITY', [
    _NavItem('/admin/residents', Icons.groups_outlined, Icons.groups_rounded, 'Residents'),
    _NavItem('/admin/sms', Icons.sms_outlined, Icons.sms_rounded, 'SMS'),
  ]),
  ('ACCOUNT', [
    _NavItem('/admin/logs', Icons.fact_check_outlined, Icons.fact_check_rounded, 'Activity Logs'),
    _NavItem('/admin/account', Icons.manage_accounts_outlined, Icons.manage_accounts_rounded,
        'Profile & Password'),
  ]),
];

/// Officials' layout: navy sidebar (full on large screens, collapsible to
/// icons on laptops/tablets), drawer on phones.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final simulated = ref.watch(smsSimulatedProvider).value ?? false;
    final content = Column(children: [
      if (simulated) const SimulationBanner(),
      Expanded(child: child),
    ]);

    if (width >= 760) {
      return Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: _collapsed,
          builder: (context, collapsedPref, _) {
            // Large screens default to the full sidebar; the toggle still works.
            final collapsed = width < 1200 ? !collapsedPref : collapsedPref;
            return Row(children: [
              AnimatedContainer(
                duration: KbMotion.normal,
                curve: KbMotion.curve,
                width: collapsed ? 84 : 272,
                child: _Sidebar(
                  location: location,
                  collapsed: collapsed,
                  onToggle: () => _collapsed.value = !_collapsed.value,
                ),
              ),
              Expanded(child: content),
            ]);
          },
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const KbLogo(size: 32, showPlace: false),
        toolbarHeight: 62,
        actions: [_UserAvatar(compact: true), const SizedBox(width: 12)],
      ),
      drawer: Drawer(
        width: 288,
        shape: const RoundedRectangleBorder(),
        child: _Sidebar(location: location, collapsed: false, closeOnTap: true),
      ),
      body: content,
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar(
      {required this.location, required this.collapsed, this.closeOnTap = false, this.onToggle});
  final String location;
  final bool collapsed;
  final bool closeOnTap;
  final VoidCallback? onToggle;

  bool _active(String path) =>
      path == '/admin' ? location == '/admin' : location.startsWith(path);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [KbColors.navy900, KbColors.navy950],
        ),
      ),
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Brand + collapse toggle
          Padding(
            padding: EdgeInsets.fromLTRB(collapsed ? 0 : 20, 22, collapsed ? 0 : 12, 18),
            child: collapsed
                ? Column(children: [
                    const KbMark(size: 40),
                    if (onToggle != null) ...[
                      const SizedBox(height: 12),
                      _ToggleButton(collapsed: true, onTap: onToggle!),
                    ],
                  ])
                : Row(children: [
                    const Expanded(child: KbLogo(size: 40)),
                    if (onToggle != null) _ToggleButton(collapsed: false, onTap: onToggle!),
                  ]),
          ),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: collapsed ? 14 : 14, vertical: 8),
              children: [
                for (final (label, items) in _sections) ...[
                  if (!collapsed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                      child: Text(label,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.42),
                              fontSize: 11,
                              letterSpacing: 1.4,
                              fontWeight: FontWeight.w700)),
                    )
                  else
                    const SizedBox(height: 14),
                  for (final item in items)
                    _NavTile(
                      item: item,
                      active: _active(item.path),
                      collapsed: collapsed,
                      onTap: () {
                        if (closeOnTap) Navigator.of(context).pop();
                        context.go(item.path);
                      },
                    ),
                ],
              ],
            ),
          ),
          // Signed-in official + security note + log out
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (user != null && !collapsed)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                  ),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: KbColors.teal600,
                      foregroundColor: Colors.white,
                      child: Text(user.initials,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(user.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                        Text(user.role.label,
                            style: const TextStyle(color: KbColors.teal500, fontSize: 12)),
                      ]),
                    ),
                    const Tooltip(
                      message: 'Signed out automatically after 15 minutes of inactivity',
                      child: Icon(Icons.verified_user_outlined, color: Colors.white38, size: 18),
                    ),
                  ]),
                ),
              const SizedBox(height: 8),
              _NavTile(
                item: const _NavItem('', Icons.logout_rounded, Icons.logout_rounded, 'Log Out'),
                active: false,
                collapsed: collapsed,
                onTap: () async {
                  final ok = await confirm(context,
                      title: 'Log out?',
                      message: 'You will need to sign in again to use the dashboard.',
                      action: 'Log Out');
                  if (ok) await ref.read(sessionProvider.notifier).signOut();
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  const _ToggleButton({required this.collapsed, required this.onTap});
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: collapsed ? 'Expand menu' : 'Collapse menu',
        onPressed: onTap,
        style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.06)),
        icon: Icon(collapsed ? Icons.keyboard_double_arrow_right_rounded
                : Icons.keyboard_double_arrow_left_rounded,
            color: Colors.white70, size: 20),
      );
}

class _NavTile extends StatefulWidget {
  const _NavTile(
      {required this.item, required this.active, required this.collapsed, required this.onTap});
  final _NavItem item;
  final bool active;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final fg = active ? Colors.white : Colors.white.withValues(alpha: _hover ? 0.95 : 0.7);
    final tile = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: KbMotion.fast,
          margin: const EdgeInsets.only(bottom: 4),
          padding: EdgeInsets.symmetric(horizontal: widget.collapsed ? 0 : 12, vertical: 11),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(colors: [
                    KbColors.teal600.withValues(alpha: 0.95),
                    KbColors.teal700.withValues(alpha: 0.85),
                  ])
                : null,
            color: active ? null : Colors.white.withValues(alpha: _hover ? 0.07 : 0),
            borderRadius: BorderRadius.circular(KbSpace.radiusSm),
            boxShadow: active
                ? [BoxShadow(color: KbColors.teal600.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))]
                : null,
          ),
          child: Row(
            mainAxisAlignment: widget.collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(active ? widget.item.activeIcon : widget.item.icon, color: fg, size: 22),
              if (!widget.collapsed) ...[
                const SizedBox(width: 14),
                Expanded(
                  child: Text(widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: fg,
                          fontSize: 14.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: active,
      label: widget.item.label,
      child: widget.collapsed
          ? Tooltip(message: widget.item.label, preferBelow: false, child: tile)
          : tile,
    );
  }
}

class _UserAvatar extends ConsumerWidget {
  const _UserAvatar({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    if (user == null) return const SizedBox.shrink();
    final avatar = CircleAvatar(
      radius: compact ? 17 : 19,
      backgroundColor: KbColors.teal600,
      foregroundColor: Colors.white,
      child: Text(user.initials, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
    );
    if (compact) return Tooltip(message: '${user.fullName} · ${user.role.label}', child: avatar);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: KbColors.border),
        boxShadow: KbShadows.card,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        avatar,
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
          Text(user.role.label, style: const TextStyle(color: KbColors.textMuted, fontSize: 12)),
        ]),
      ]),
    );
  }
}

/// Page title + subtitle with the signed-in official's chip on the right.
class AdminPageHeader extends ConsumerWidget {
  const AdminPageHeader({super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Padding(
      padding: const EdgeInsets.only(bottom: KbSpace.lg),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: KbSpace.md,
        spacing: KbSpace.md,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(subtitle!,
                    style: const TextStyle(color: KbColors.textMuted, fontSize: 15)),
              ),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            ...actions.expand((a) => [a, const SizedBox(width: KbSpace.sm)]),
            if (wide) const _UserAvatar(),
          ]),
        ],
      ),
    );
  }
}

/// Scrollable page body with responsive padding and a maximum width.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pad = w >= 1100 ? 36.0 : (w >= 700 ? 24.0 : 16.0);
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 48),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
  }
}
