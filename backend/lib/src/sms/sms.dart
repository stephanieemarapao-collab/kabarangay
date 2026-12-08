import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:shared_models/shared_models.dart';

import '../config.dart';
import '../db.dart';
import '../features/concerns_routes.dart' show createConcern;
import '../services.dart';

final _log = Logger('sms');

/// `sms_messages.command` of password reset codes.
const resetCommand = 'password_reset';

/// Sends one text message. Returns the gateway's message id, or throws.
abstract class SmsGateway {
  String get channel;
  Future<String?> send(String phone, String body);
}

/// Development: nothing leaves the server. Messages only appear in the
/// officials' "SMS Simulator" page, labelled SIMULATION.
class SimulatedGateway implements SmsGateway {
  @override
  String get channel => 'simulated';
  @override
  Future<String?> send(String phone, String body) async => null;
}

/// A spare Android phone with a prepaid SIM running an SMS-gateway app with a
/// local HTTP server (e.g. "SMS Gateway for Android", local-server mode):
/// `POST {url}/message` with basic auth. Inbound texts come back through the
/// webhook `/api/sms/webhook?token=...`.
class AndroidGateway implements SmsGateway {
  AndroidGateway(this.url, this.user, this.password, {http.Client? client})
      : _client = client ?? http.Client();
  final String url;
  final String user;
  final String password;
  final http.Client _client;

  @override
  String get channel => 'android_gateway';

  @override
  Future<String?> send(String phone, String body) async {
    final res = await _client
        .post(Uri.parse('${url.replaceAll(RegExp(r'/+$'), '')}/message'),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Basic ${base64Encode(utf8.encode('$user:$password'))}',
            },
            body: jsonEncode({
              'textMessage': {'text': body},
              'phoneNumbers': [phone],
            }))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode >= 300) {
      throw StateError('Gateway answered ${res.statusCode}');
    }
    try {
      final j = jsonDecode(res.body);
      return j is Map ? j['id']?.toString() : null;
    } catch (_) {
      return null;
    }
  }
}

SmsGateway gatewayFor(AppConfig c) => c.isSmsSimulated
    ? SimulatedGateway()
    : AndroidGateway(c.smsGatewayUrl!, c.smsGatewayUser ?? '', c.smsGatewayPassword ?? '');

/// Replies are kept within one SMS (160 characters) where possible.
abstract final class SmsText {
  static const help = 'KaBarangay: REPORT <problem>, STATUS <CN-ref>, '
      'DOCSTATUS <DR-ref>, STOP (no SMS news), START. Regular SMS rates apply.';
  static const unknownNumber = 'KaBarangay: This number is not registered. '
      'Register in the KaBarangay app or at the barangay hall, then verify your number.';
  static const unverified = 'KaBarangay: Please verify this number first: '
      'open the app > Profile > Verify number for SMS.';
  static const notFound = 'KaBarangay: Reference number not found for this number. '
      'Check it and try again.';
  static const reportTooShort =
      'KaBarangay: Please describe the problem. Example: REPORT Baha sa Purok 3, barado ang kanal';
  static const badConcernRef = 'KaBarangay: Use STATUS with a concern number. Example: STATUS CN-2026-000124';
  static const badDocRef = 'KaBarangay: Use DOCSTATUS with a request number. Example: DOCSTATUS DR-2026-000031';
  static const stopped = 'KaBarangay: You will no longer get SMS announcements. Text START to turn them back on.';
  static const started = 'KaBarangay: SMS announcements are on. Text STOP to turn them off.';
  static String received(String ref) =>
      'KaBarangay: Concern received. Ref $ref. Text STATUS $ref to check.';
  static String verifyCode(String code) =>
      'KaBarangay code: $code. Enter it in the app within 10 minutes. Do not share this code.';
  static String resetCode(String code) =>
      'KaBarangay password reset code: $code. It expires in 10 minutes. '
      'Never share it, not even with barangay staff.';
}

String _date(DateTime d) {
  final l = d.toLocal();
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${m[l.month - 1]} ${l.day}';
}

class SmsService {
  SmsService(this.db, this.gateway);
  final Db db;
  final SmsGateway gateway;
  Timer? _retry;

  bool get simulated => gateway is SimulatedGateway;

  /// Retries failed outbound messages (up to 3 tries) every 5 minutes.
  void startRetryLoop() {
    _retry ??= Timer.periodic(const Duration(minutes: 5), (_) => retryFailed());
  }

  void dispose() => _retry?.cancel();

  /// Logs and sends one message. Never throws; failures are logged and retried.
  /// [logBody] replaces [body] in the message log, to hide a one-time code.
  /// Password reset codes ([resetCommand]) are never retried: the log holds
  /// only the hidden text, and the resident can ask for a new code.
  Future<int> send(String phone, String body,
      {int? userId, String? relatedRef, String? command, String? logBody}) async {
    final row = await db.one('''
      INSERT INTO sms_messages(direction, channel, phone_number, user_id, body, command, status, related_ref)
      VALUES ('outbound', @ch, @p, @u, @b, @cmd, 'queued', @ref) RETURNING id''', params: {
      'ch': gateway.channel, 'p': phone, 'u': userId, 'b': logBody ?? body, 'cmd': command, 'ref': relatedRef,
    });
    final id = row!['id'] as int;
    await _deliver(id, phone, body);
    return id;
  }

  Future<void> _deliver(int id, String phone, String body) async {
    try {
      final gid = await gateway.send(phone, body);
      await db.query('''UPDATE sms_messages SET status = 'sent', error = NULL,
          attempts = attempts + 1, gateway_message_id = COALESCE(@g, gateway_message_id)
          WHERE id = @id''', params: {'g': gid, 'id': id});
    } catch (e) {
      _log.warning('SMS $id to gateway failed: $e');
      await db.query('''UPDATE sms_messages SET status = 'failed', error = left(@e, 300),
          attempts = attempts + 1 WHERE id = @id''', params: {'e': '$e', 'id': id});
    }
  }

  Future<void> retryFailed() async {
    final rows = await db.query('''
      SELECT id, phone_number, body FROM sms_messages
      WHERE direction = 'outbound' AND status = 'failed' AND attempts < 3
        AND command IS DISTINCT FROM '$resetCommand'
      ORDER BY id LIMIT 50''');
    for (final r in rows) {
      await _deliver(r['id'] as int, r['phone_number'] as String, r['body'] as String);
    }
  }

  /// Handles one inbound text and sends the reply. Returns the reply text, or
  /// null for a duplicate delivery from the gateway.
  Future<String?> handleInbound(String rawPhone, String body, {String? gatewayMessageId}) async {
    final phone = Validators.normalizePhMobile(rawPhone) ?? rawPhone.trim();
    final user = await db.one('''
      SELECT u.id, u.is_active, p.mobile_verified_at
      FROM resident_profiles p JOIN users u ON u.id = p.user_id
      WHERE p.mobile_number = @m''', params: {'m': phone});
    final cmd = SmsCommand.parse(body);
    final cmdName = switch (cmd) {
      SimpleSmsCommand(:final keyword) => keyword.name,
      ReportSmsCommand() => 'report',
      StatusSmsCommand(:final keyword) => keyword.name,
      InvalidSmsCommand(:final reason) => 'invalid:$reason',
    };
    final inbound = await db.one('''
      INSERT INTO sms_messages(direction, channel, gateway_message_id, phone_number, user_id, body, command, status)
      VALUES ('inbound', @ch, @g, @p, @u, left(@b, 1000), @cmd, 'received')
      ON CONFLICT DO NOTHING RETURNING id''', params: {
      'ch': gateway.channel, 'g': gatewayMessageId, 'p': phone,
      'u': user?['id'], 'b': body, 'cmd': cmdName,
    });
    if (inbound == null) return null; // the gateway delivered it twice
    final inId = inbound['id'] as int;

    final (reply, ref, ok) = await _answer(cmd, user);
    await db.query('''UPDATE sms_messages SET status = @s, related_ref = @r WHERE id = @id''',
        params: {'s': ok ? 'processed' : 'rejected', 'r': ref, 'id': inId});
    await send(phone, reply, userId: user?['id'] as int?, relatedRef: ref, command: 'reply:$cmdName');
    return reply;
  }

  Future<(String, String?, bool)> _answer(SmsCommand cmd, Row? user) async {
    if (cmd case SimpleSmsCommand(keyword: SmsKeyword.help)) return (SmsText.help, null, true);
    if (user == null || user['is_active'] != true) return (SmsText.unknownNumber, null, false);
    final uid = user['id'] as int;
    final verified = user['mobile_verified_at'] != null;

    switch (cmd) {
      case SimpleSmsCommand(:final keyword):
        final on = keyword == SmsKeyword.start;
        await db.query('UPDATE resident_profiles SET sms_opt_in = @o, updated_at = now() WHERE user_id = @u',
            params: {'o': on, 'u': uid});
        await audit(db, actorId: uid, action: on ? 'sms_opt_in' : 'sms_opt_out');
        return (on ? SmsText.started : SmsText.stopped, null, true);
      case InvalidSmsCommand(:final reason):
        return (
          switch (reason) {
            'report_too_short' => SmsText.reportTooShort,
            'bad_concern_ref' => SmsText.badConcernRef,
            'bad_doc_ref' => SmsText.badDocRef,
            _ => SmsText.help,
          },
          null,
          false
        );
      case _ when !verified:
        return (SmsText.unverified, null, false);
      case ReportSmsCommand(:final details):
        final title = details.length <= 80 ? details : '${details.substring(0, 77)}...';
        final c = await db.tx((s) async {
          final c = await createConcern(db, s,
              residentId: uid,
              title: title.length >= 5 ? title : 'SMS report: $title',
              category: 'others',
              description: details,
              channel: 'sms');
          await notify(db,
              userId: uid,
              kind: 'concern_status',
              title: 'Concern received (SMS)',
              body: 'Your text report ${c['reference_no']} was submitted.',
              targetRef: c['reference_no'] as String,
              session: s);
          await audit(db,
              actorId: uid,
              action: 'concern_submitted_sms',
              entityType: 'concern',
              entityId: c['id'] as int,
              session: s);
          return c;
        });
        final ref = c['reference_no'] as String;
        return (SmsText.received(ref), ref, true);
      case StatusSmsCommand(:final keyword, :final reference):
        final ref = reference.toString();
        final concern = keyword == SmsKeyword.status;
        final row = await db.one(
            concern
                ? '''SELECT c.status, COALESCE(MAX(h.created_at), c.created_at) AS at
                     FROM concerns c LEFT JOIN concern_status_history h ON h.concern_id = c.id
                     WHERE c.reference_no = @r AND c.resident_id = @u GROUP BY c.id'''
                : '''SELECT status, updated_at AS at FROM document_requests
                     WHERE reference_no = @r AND resident_id = @u''',
            params: {'r': ref, 'u': uid});
        if (row == null) return (SmsText.notFound, null, false);
        final at = _date(row['at'] as DateTime);
        final code = row['status'] as String;
        final text = concern
            ? 'KaBarangay: $ref is ${ConcernStatus.fromCode(code).label} (updated $at). '
                'Details in the app.'
            : code == DocumentRequestStatus.readyForPickup.code
                ? 'KaBarangay: $ref is Ready for Pickup. Claim it in person at the barangay hall; any fee is paid there.'
                : 'KaBarangay: $ref is ${DocumentRequestStatus.fromCode(code).label} (updated $at).';
        return (text, ref, true);
    }
  }

  /// Sends an announcement to residents with a verified number who did not
  /// text STOP. Runs in the background; returns how many were queued.
  Future<int> broadcastAnnouncement(int announcementId, String text) async {
    final rows = await db.query('''
      SELECT u.id, p.mobile_number FROM users u JOIN resident_profiles p ON p.user_id = u.id
      WHERE u.role_code = 'resident' AND u.is_active AND p.sms_opt_in
        AND p.mobile_verified_at IS NOT NULL''');
    unawaited(() async {
      for (final r in rows) {
        await send(r['mobile_number'] as String, text,
            userId: r['id'] as int, relatedRef: 'ANN-$announcementId', command: 'announcement');
      }
    }());
    return rows.length;
  }
}
