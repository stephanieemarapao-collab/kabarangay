import 'dart:convert';

import 'package:postgres/postgres.dart';

import 'package:shared_models/shared_models.dart';

import 'db.dart';
import 'http/api.dart';

/// Full names are the sign-in ID, so each may be registered only once.
Future<String> ensureNameFree(Db db, Session? s, String fullName,
    {int? exceptUserId}) async {
  final key = Validators.nameKey(fullName);
  final taken = await db.one('''
    SELECT 1 FROM users WHERE (name_key = @k OR username = @k)
      AND id IS DISTINCT FROM @except''',
      params: {'k': key, 'except': exceptUserId}, session: s);
  if (taken != null) {
    throw ApiError(422, 'Please correct the highlighted fields.', fields: {
      'fullName':
          'This name is already registered. If it is not you, add your middle '
              'initial or Jr./Sr. If it is you, sign in instead.'
    });
  }
  return key;
}

/// Officials' usernames must be unique and must not look like a resident's
/// name, so sign-in is never ambiguous.
Future<void> ensureUsernameFree(Db db, Session? s, String username) async {
  final taken = await db.one('''
    SELECT 1 FROM users WHERE username = @u OR name_key = @u''',
      params: {'u': username.toLowerCase()}, session: s);
  if (taken != null) {
    throw ApiError(422, 'Please correct the highlighted fields.',
        fields: {'username': 'This username is already taken. Choose another.'});
  }
}

/// Writes an administrative/security audit entry (RA 10173 accountability).
Future<void> audit(
  Db db, {
  required int? actorId,
  required String action,
  String? entityType,
  int? entityId,
  Map<String, Object?> details = const {},
  String? ip,
  Session? session,
}) =>
    db.query('''
      INSERT INTO activity_logs(actor_id, action, entity_type, entity_id, details, ip_address)
      VALUES (@a, @act, @et, @eid, @d::jsonb, @ip)''',
        params: {
          'a': actorId,
          'act': action,
          'et': entityType,
          'eid': entityId,
          'd': jsonEncode(details),
          'ip': ip,
        },
        session: session);

/// Creates an in-app notification. `push_status = 'pending'` rows are delivered
/// by the FCM sender added in Phase 7; the in-app inbox works without it.
Future<void> notify(
  Db db, {
  required int userId,
  required String kind,
  required String title,
  required String body,
  String? targetRef,
  Session? session,
}) =>
    db.query('''
      INSERT INTO notifications(user_id, kind, title, body, target_ref)
      VALUES (@u, @k, @t, @b, @r)''',
        params: {'u': userId, 'k': kind, 't': title, 'b': body, 'r': targetRef},
        session: session);
