import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_ui/shared_ui.dart';

import 'core/offline.dart';
import 'router.dart';

/// One app for residents and barangay officials, built for Android and web.
/// After sign-in, the account's role decides which screens appear:
/// residents get the resident portal, officials get the admin dashboard.
void main() => runApp(const ProviderScope(child: KaBarangayApp()));

class KaBarangayApp extends ConsumerWidget {
  const KaBarangayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        title: 'KaBarangay',
        debugShowCheckedModeBanner: false,
        theme: buildKbTheme(),
        routerConfig: ref.watch(routerProvider),
        builder: (context, child) => OfflineGate(child: child ?? const SizedBox.shrink()),
      );
}
