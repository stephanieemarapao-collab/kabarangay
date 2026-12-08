import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import 'core/popup_routes.dart';
import 'core/session.dart';
import 'features/admin/account_page.dart';
import 'features/admin/activity_logs_page.dart';
import 'features/admin/admin_shell.dart';
import 'features/admin/announcements_page.dart';
import 'features/admin/concerns_page.dart';
import 'features/admin/dashboard_page.dart';
import 'features/admin/document_editor_page.dart';
import 'features/admin/documents_page.dart';
import 'features/admin/templates_page.dart';
import 'features/admin/residents_page.dart';
import 'features/auth/change_password_form.dart';
import 'features/auth/login_page.dart';
import 'features/auth/reset_password_page.dart';
import 'features/resident/announcement_pages.dart';
import 'features/resident/concern_pages.dart';
import 'features/resident/document_pages.dart';
import 'features/resident/home_page.dart';
import 'features/resident/notifications_page.dart';
import 'features/resident/profile_pages.dart';
import 'features/resident/resident_shell.dart';

/// Routes, guarded by the session: signed-out users see /login, officials
/// get /admin/..., residents get /home. Residents can never open /admin
/// pages (and the server refuses their admin API calls anyway).
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    observers: [PopupRouteTracker()],
    refreshListenable: refresh,
    redirect: (context, state) {
      final s = ref.read(sessionProvider);
      final loc = state.matchedLocation;
      // Opened from the emailed link: works signed in or out.
      if (loc == '/reset-password') return null;
      if (s.restoring) return loc == '/' ? null : '/';
      final u = s.user;
      if (u == null) return loc == '/login' ? null : '/login';
      if (u.mustChangePassword) {
        return loc == '/change-password' ? null : '/change-password';
      }
      final home = u.role.isAdmin ? '/admin' : '/home';
      if (loc == '/' || loc == '/login' || loc == '/change-password') return home;
      final adminArea = loc.startsWith('/admin');
      if (adminArea != u.role.isAdmin) return home;
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _Splash()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(
          path: '/reset-password',
          builder: (_, s) => ResetPasswordPage(token: s.uri.queryParameters['token'] ?? '')),
      GoRoute(
          path: '/change-password',
          builder: (_, _) => const ForcedPasswordChangePage()),
      // Resident portal: tabs inside the bottom-navigation shell.
      ShellRoute(
        observers: [PopupRouteTracker()],
        builder: (context, state, child) =>
            ResidentShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, _) => const ResidentHomePage()),
          GoRoute(path: '/concerns', builder: (_, _) => const MyConcernsPage()),
          GoRoute(path: '/documents', builder: (_, _) => const MyDocumentsPage()),
          GoRoute(path: '/announcements', builder: (_, _) => const AnnouncementsListPage()),
          GoRoute(path: '/profile', builder: (_, _) => const ResidentProfilePage()),
        ],
      ),
      // Resident pages opened on top of the tabs.
      GoRoute(path: '/concerns/new', builder: (_, _) => const ReportConcernPage()),
      GoRoute(
          path: '/concerns/:ref',
          builder: (_, s) => ConcernTrackingPage(reference: s.pathParameters['ref']!)),
      GoRoute(path: '/documents/new', builder: (_, _) => const RequestDocumentPage()),
      GoRoute(
          path: '/documents/:ref',
          builder: (_, s) => DocumentTrackingPage(reference: s.pathParameters['ref']!)),
      GoRoute(
          path: '/announcements/:id',
          builder: (_, s) => AnnouncementDetailPage(id: int.parse(s.pathParameters['id']!))),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsPage()),
      GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfilePage()),
      GoRoute(path: '/profile/password', builder: (_, _) => const ResidentPasswordPage()),
      ShellRoute(
        observers: [PopupRouteTracker()],
        builder: (context, state, child) =>
            AdminShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/admin', builder: (_, _) => const DashboardPage()),
          GoRoute(path: '/admin/concerns', builder: (_, _) => const ConcernsPage()),
          GoRoute(
              path: '/admin/concerns/:ref',
              builder: (_, s) => ConcernDetailPage(reference: s.pathParameters['ref']!)),
          GoRoute(path: '/admin/documents', builder: (_, _) => const DocumentsPage()),
          GoRoute(
              path: '/admin/documents/:ref',
              builder: (_, s) => DocumentDetailPage(reference: s.pathParameters['ref']!)),
          GoRoute(
              path: '/admin/documents/:ref/document',
              builder: (_, s) => DocumentEditorPage(
                  reference: s.pathParameters['ref']!,
                  openPreview: s.uri.queryParameters['preview'] == '1')),
          GoRoute(path: '/admin/templates', builder: (_, _) => const TemplatesPage()),
          GoRoute(
              path: '/admin/templates/:id',
              builder: (_, s) => TemplateEditorPage(
                  typeId: int.tryParse(s.pathParameters['id']!) ?? 0,
                  initialFile: s.extra is (String, Uint8List) ? s.extra as (String, Uint8List) : null)),
          GoRoute(
              path: '/admin/announcements',
              builder: (_, _) => const AnnouncementsPage()),
          GoRoute(
              path: '/admin/announcements/new',
              builder: (_, _) => const AnnouncementEditorPage()),
          GoRoute(
              path: '/admin/announcements/:id',
              builder: (_, s) =>
                  AnnouncementEditorPage(id: int.tryParse(s.pathParameters['id']!))),
          GoRoute(path: '/admin/residents', builder: (_, _) => const ResidentsPage()),
          GoRoute(path: '/admin/logs', builder: (_, _) => const ActivityLogsPage()),
          GoRoute(path: '/admin/account', builder: (_, _) => const AccountPage()),
        ],
      ),
    ],
  );
});

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: KbColors.heroGradient),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              KbLogo(size: 56),
              SizedBox(height: KbSpace.xl),
              CircularProgressIndicator(color: KbColors.teal500),
            ]),
          ),
        ),
      );
}
