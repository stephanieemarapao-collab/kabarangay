import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_models/shared_models.dart';

import 'api_client.dart';

/// The signed-in person, as returned by `/api/auth/me`.
class AppUser {
  AppUser.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        fullName = j['fullName'] as String,
        username = j['username'] as String?,
        email = j['email'] as String?,
        role = UserRole.fromCode(j['role'] as String),
        mustChangePassword = j['mustChangePassword'] == true,
        profile = (j['profile'] as Map?)?.cast<String, dynamic>() ?? const {};

  final int id;
  final String fullName;

  /// Officials only.
  final String? username;

  /// Used for password reset links; optional.
  final String? email;
  final UserRole role;
  final bool mustChangePassword;
  final Map<String, dynamic> profile;

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}

class SessionState {
  const SessionState({this.restoring = false, this.user, this.notice});

  /// True while the saved session is being checked at app start.
  final bool restoring;
  final AppUser? user;

  /// Message to show on the sign-in page (e.g. signed out after inactivity).
  final String? notice;
}

const _tokenKey = 'kb_session_token';

final secureStorageProvider =
    Provider<FlutterSecureStorage>((ref) => const FlutterSecureStorage());

final sessionProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

class SessionController extends Notifier<SessionState> {
  ApiClient get _api => ref.read(apiClientProvider);
  FlutterSecureStorage get _storage => ref.read(secureStorageProvider);

  @override
  SessionState build() {
    _api.onUnauthorized = () {
      if (state.user != null) {
        _clear(notice:
            'You were signed out after a period of inactivity. Please sign in again.');
      }
    };
    Future.microtask(_restore);
    return const SessionState(restoring: true);
  }

  Future<void> _restore() async {
    String? token;
    try {
      token = await _storage.read(key: _tokenKey);
    } catch (_) {
      token = null; // storage unavailable (e.g. private window)
    }
    if (token == null) {
      state = const SessionState();
      return;
    }
    _api.token = token;
    try {
      final me = await _api.get('/api/auth/me');
      state = SessionState(user: AppUser.fromJson(me['user'] as Map<String, dynamic>));
    } on ApiException catch (e) {
      await _clear(
          notice: e.status == 401 ? null : 'Could not restore your session: ${e.message}');
    }
  }

  /// Signs in with a full name (or a resident's mobile number) and password.
  Future<void> signIn(String login, String password) async {
    final res = await _api.post('/api/auth/login',
        {'login': login.trim(), 'password': password, 'client': clientKind});
    final token = res['token'] as String;
    _api.token = token;
    try {
      await _storage.write(key: _tokenKey, value: token);
    } catch (_) {
      // Still signed in for this visit, just not remembered.
    }
    state = SessionState(user: AppUser.fromJson(res['user'] as Map<String, dynamic>));
  }

  /// Reloads the current user (e.g. after changing a temporary password).
  Future<void> refresh() async {
    final me = await _api.get('/api/auth/me');
    state = SessionState(user: AppUser.fromJson(me['user'] as Map<String, dynamic>));
  }

  Future<void> signOut() async {
    try {
      await _api.post('/api/auth/logout');
    } catch (_) {
      // Sign out locally even if the server cannot be reached.
    }
    await _clear(notice: 'You have been signed out.');
  }

  /// Forgets this device's session (the server already ended it, e.g. after a
  /// password reset) and shows [notice] on the sign-in page.
  Future<void> endSession(String notice) => _clear(notice: notice);

  Future<void> _clear({String? notice}) async {
    _api.token = null;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
    state = SessionState(notice: notice);
  }
}
