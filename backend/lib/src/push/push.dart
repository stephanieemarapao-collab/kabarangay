import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../db.dart';

final _log = Logger('push');

/// Delivers in-app notifications as Android push notifications through
/// Firebase Cloud Messaging (HTTP v1). Runs only when
/// FIREBASE_SERVICE_ACCOUNT points to a service-account JSON file; without it
/// the in-app inbox still works and rows stay `push_status = 'pending'`.
class PushSender {
  PushSender._(this.db, this._client, this._projectId);
  final Db db;
  final http.Client _client;
  final String _projectId;
  Timer? _timer;
  bool _busy = false;

  static Future<PushSender?> start(Db db, String? serviceAccountPath) async {
    if (serviceAccountPath == null || serviceAccountPath.isEmpty) return null;
    final file = File(serviceAccountPath);
    if (!file.existsSync()) {
      _log.warning('FIREBASE_SERVICE_ACCOUNT file not found; push disabled.');
      return null;
    }
    final text = await file.readAsString();
    final projectId = (jsonDecode(text) as Map)['project_id'] as String;
    final client = await clientViaServiceAccount(ServiceAccountCredentials.fromJson(text),
        ['https://www.googleapis.com/auth/firebase.messaging']);
    final p = PushSender._(db, client, projectId);
    p._timer = Timer.periodic(const Duration(seconds: 15), (_) => p.deliverPending());
    _log.info('Push notifications on (Firebase project $projectId).');
    return p;
  }

  void dispose() {
    _timer?.cancel();
    _client.close();
  }

  Future<void> deliverPending() async {
    if (_busy) return;
    _busy = true;
    try {
      final rows = await db.query('''
        SELECT id, user_id, kind, title, body, target_ref FROM notifications
        WHERE push_status = 'pending' AND created_at > now() - interval '1 day'
        ORDER BY id LIMIT 200''');
      for (final n in rows) {
        final tokens = await db.query('SELECT fcm_token FROM device_tokens WHERE user_id = @u',
            params: {'u': n['user_id']});
        var status = tokens.isEmpty ? 'skipped' : 'failed';
        for (final t in tokens) {
          final token = t['fcm_token'] as String;
          final res = await _client.post(
              Uri.parse('https://fcm.googleapis.com/v1/projects/$_projectId/messages:send'),
              headers: {'content-type': 'application/json'},
              body: jsonEncode({
                'message': {
                  'token': token,
                  'notification': {'title': n['title'], 'body': n['body']},
                  'data': {'kind': n['kind'], if (n['target_ref'] != null) 'targetRef': n['target_ref']},
                  'android': {'priority': 'high'},
                }
              }));
          if (res.statusCode == 200) {
            status = 'sent';
          } else if (res.statusCode == 404 || res.body.contains('UNREGISTERED')) {
            // The app was uninstalled or the token expired.
            await db.query('DELETE FROM device_tokens WHERE fcm_token = @t', params: {'t': token});
          } else {
            _log.warning('FCM ${res.statusCode} for notification ${n['id']}');
          }
        }
        await db.query('UPDATE notifications SET push_status = @s WHERE id = @id',
            params: {'s': status, 'id': n['id']});
      }
    } catch (e) {
      _log.warning('Push delivery failed: $e');
    } finally {
      _busy = false;
    }
  }
}
