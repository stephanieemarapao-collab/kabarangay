import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;
import 'package:shared_ui/shared_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

/// Barangay hotline shown in the offline alert.
/// TODO: replace with the official number once the barangay provides it.
const barangayContactNumber = '09XX XXX XXXX';

/// Watches the connection and confirms real internet access (not just that
/// Wi-Fi or mobile data is switched on).
class ConnectionMonitor extends ChangeNotifier {
  ConnectionMonitor(this._apiBase) {
    _sub = Connectivity().onConnectivityChanged.listen((_) => check());
    check();
  }

  final String _apiBase;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _poll;
  bool _online = true;
  bool _checking = false;

  bool get online => _online;
  bool get checking => _checking;

  /// Returns true when the internet is reachable.
  Future<bool> check() async {
    if (_checking) return _online;
    _checking = true;
    notifyListeners();
    bool ok;
    try {
      final types = await Connectivity().checkConnectivity();
      ok = !types.every((t) => t == ConnectivityResult.none) && await _reachable();
    } catch (_) {
      ok = await _reachable();
    }
    _checking = false;
    _set(ok);
    return ok;
  }

  Future<bool> _reachable() async {
    // The KaBarangay server; on Android also a neutral public address, so a
    // server outage is not mistaken for "no internet".
    final targets = [
      Uri.parse('$_apiBase/health'),
      if (!kIsWeb) Uri.parse('https://clients3.google.com/generate_204'),
    ];
    for (final u in targets) {
      try {
        final r = await http.get(u).timeout(const Duration(seconds: 8));
        if (r.statusCode < 500) return true;
      } catch (_) {}
    }
    return false;
  }

  void _set(bool ok) {
    if (ok != _online) _online = ok;
    // While offline, check again every 10 s so the alert closes by itself.
    _poll?.cancel();
    if (!ok) _poll = Timer(const Duration(seconds: 10), check);
    notifyListeners();
  }

  /// Called by the API client when a request could not reach the server.
  void reportNetworkError() {
    if (_online) check();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}

final connectionProvider = ChangeNotifierProvider<ConnectionMonitor>((ref) {
  final api = ref.read(apiClientProvider);
  final m = ConnectionMonitor(api.baseUrl);
  api.onNetworkError = m.reportNetworkError;
  return m;
});

/// Wraps the whole app: shows one "You're Offline" alert while there is no
/// internet, and removes it as soon as the connection returns.
class OfflineGate extends ConsumerWidget {
  const OfflineGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conn = ref.watch(connectionProvider);
    return Stack(children: [
      child,
      if (!conn.online) const Positioned.fill(child: _OfflineAlert()),
    ]);
  }
}

class _OfflineAlert extends ConsumerStatefulWidget {
  const _OfflineAlert();

  @override
  ConsumerState<_OfflineAlert> createState() => _OfflineAlertState();
}

class _OfflineAlertState extends ConsumerState<_OfflineAlert> {
  String? _note;

  Future<void> _sendSms() async {
    // Opens the messaging app with the number filled in; the resident writes
    // and sends the message themselves.
    final number = barangayContactNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri(scheme: 'sms', path: number),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      setState(() => _note = 'Could not open your messaging app. '
          'Please text $barangayContactNumber directly.');
    }
  }

  Future<void> _retry() async {
    setState(() => _note = null);
    final ok = await ref.read(connectionProvider).check();
    if (!ok && mounted) {
      setState(() => _note = 'Still no internet connection. Check that Wi-Fi or mobile data '
          'is turned on, then try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final checking = ref.watch(connectionProvider).checking;
    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KbSpace.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(KbSpace.lg),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(KbSpace.radiusLg),
                  boxShadow: KbShadows.raised,
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const KbIconTile(Icons.wifi_off_rounded, color: KbColors.warning, size: 56),
                  const SizedBox(height: KbSpace.md),
                  Text("You're Offline",
                      style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: KbSpace.sm),
                  const Text(
                    'No internet connection detected. You can still contact your barangay '
                    'through SMS for concerns or assistance.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: KbColors.textMuted, height: 1.5),
                  ),
                  const SizedBox(height: KbSpace.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: KbColors.background,
                      borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                    ),
                    child: Column(children: [
                      const Text('Barangay Contact Number',
                          style: TextStyle(color: KbColors.textMuted, fontSize: 13)),
                      const SizedBox(height: 4),
                      SelectableText(barangayContactNumber,
                          style: Theme.of(context).textTheme.titleLarge),
                    ]),
                  ),
                  if (_note != null) ...[
                    const SizedBox(height: KbSpace.md),
                    KbAlert(message: _note!, color: KbColors.warning, icon: Icons.info_outline),
                  ],
                  const SizedBox(height: KbSpace.lg),
                  FilledButton.icon(
                    onPressed: _sendSms,
                    icon: const Icon(Icons.sms_outlined),
                    label: const Text('Send SMS'),
                  ),
                  const SizedBox(height: KbSpace.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: checking ? null : _retry,
                      icon: checking
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded),
                      label: Text(checking ? 'Checking…' : 'Retry Connection'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
