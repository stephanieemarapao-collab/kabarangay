import 'dart:convert';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';

import '../db.dart';
import '../http/api.dart';

/// The signed-in user, attached to the request by [authMiddleware].
class AuthUser {
  AuthUser({
    required this.id,
    required this.role,
    required this.fullName,
    required this.sessionId,
    required this.mustChangePassword,
  });

  final int id;
  final UserRole role;
  final String fullName;
  final int sessionId;
  final bool mustChangePassword;
}

const _ctxKey = 'kb.auth';

/// Admin sessions end after this much inactivity (VaultWise-style auto-logout).
const adminIdleTimeout = Duration(minutes: 15);
const adminSessionLifetime = Duration(hours: 12);
const residentAppSessionLifetime = Duration(days: 30);
const residentWebSessionLifetime = Duration(days: 7);

const maxFailedLogins = 5;
const lockDuration = Duration(minutes: 15);

final _rng = Random.secure();

String newToken() =>
    base64Url.encode(List<int>.generate(32, (_) => _rng.nextInt(256)))
        .replaceAll('=', '');

String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

String hashPassword(String password) =>
    BCrypt.hashpw(password, BCrypt.gensalt(logRounds: 12));

bool checkPassword(String password, String hash) {
  try {
    return BCrypt.checkpw(password, hash);
  } catch (_) {
    return false;
  }
}

/// A hash to compare against when the username does not exist, so the
/// response time does not reveal which usernames are registered.
final dummyHash = hashPassword('not-a-real-password-0');

/// Random temporary password for admin-assisted recovery, e.g. `kb-7f3k9q2m`.
String temporaryPassword() {
  const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
  final s = List.generate(8, (_) => chars[_rng.nextInt(chars.length)]).join();
  return 'kb-${s.substring(0, 4)}${_rng.nextInt(10)}${s.substring(4)}';
}

/// Resolves the bearer token (if any) and attaches the [AuthUser].
/// It never rejects by itself; handlers call [requireUser] / [requireAdmin].
Middleware authMiddleware(Db db) => (inner) => (req) async {
      final header = req.headers['authorization'];
      if (header == null || !header.startsWith('Bearer ')) return inner(req);
      final row = await db.one('''
        SELECT s.id AS sid, s.client, s.last_seen_at, s.expires_at,
               u.id, u.role_code, u.full_name, u.is_active, u.must_change_password
        FROM sessions s JOIN users u ON u.id = s.user_id
        WHERE s.token_hash = @h AND s.revoked_at IS NULL''',
          params: {'h': hashToken(header.substring(7).trim())});
      if (row == null || row['is_active'] != true) return inner(req);

      final now = DateTime.now().toUtc();
      final lastSeen = (row['last_seen_at'] as DateTime).toUtc();
      final expired = now.isAfter((row['expires_at'] as DateTime).toUtc()) ||
          (row['role_code'] != 'resident' &&
              now.difference(lastSeen) > adminIdleTimeout);
      if (expired) {
        await db.query('UPDATE sessions SET revoked_at = now() WHERE id = @id',
            params: {'id': row['sid']});
        if (row['role_code'] != 'resident') {
          await db.query('''INSERT INTO activity_logs(actor_id, action, details)
              VALUES (@a, 'session_timeout', '{}'::jsonb)''',
              params: {'a': row['id']});
        }
        return inner(req);
      }
      if (now.difference(lastSeen) > const Duration(seconds: 30)) {
        await db.query(
            'UPDATE sessions SET last_seen_at = now() WHERE id = @id',
            params: {'id': row['sid']});
      }
      final user = AuthUser(
        id: row['id'] as int,
        role: UserRole.fromCode(row['role_code'] as String),
        fullName: row['full_name'] as String,
        sessionId: row['sid'] as int,
        mustChangePassword: row['must_change_password'] as bool,
      );
      return inner(req.change(context: {_ctxKey: user}));
    };

AuthUser requireUser(Request r, {bool allowPendingPasswordChange = false}) {
  final u = r.context[_ctxKey];
  if (u is! AuthUser) throw ApiError.unauthorized();
  if (u.mustChangePassword && !allowPendingPasswordChange) {
    throw ApiError(403, 'Please change your temporary password first.');
  }
  return u;
}

AuthUser requireResident(Request r) {
  final u = requireUser(r);
  if (u.role != UserRole.resident) throw ApiError.forbidden();
  return u;
}

AuthUser requireAdmin(Request r) {
  final u = requireUser(r);
  if (!u.role.isAdmin) throw ApiError.forbidden();
  return u;
}

AuthUser requirePunongBarangay(Request r) {
  final u = requireUser(r);
  if (u.role != UserRole.punongBarangay) {
    throw ApiError.forbidden('Only the Punong Barangay can do this.');
  }
  return u;
}
