import 'dart:math';

import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';
import '../sms/sms.dart';

/// Inbound texts from the Android SMS-gateway phone, mounted at /api/sms.
/// The gateway app is set to call `/api/sms/webhook?token=<SMS_WEBHOOK_TOKEN>`.
Router smsWebhookRoutes(SmsService sms, String? webhookToken) => Router()
  ..post('/webhook', (Request r) async {
    final given = r.url.queryParameters['token'] ?? '';
    if (webhookToken == null || webhookToken.isEmpty || !_sameText(given, webhookToken)) {
      throw ApiError.notFound();
    }
    final b = await readJson(r);
    // "SMS Gateway for Android": {event: 'sms:received', payload: {...}}.
    // Other gateway apps: a flat {from, message, id}.
    final p = b['payload'] is Map ? (b['payload'] as Map).cast<String, dynamic>() : b;
    if (b['event'] != null && b['event'] != 'sms:received') return json({'ok': true, 'ignored': true});
    final phone = str(p, 'phoneNumber') ?? str(p, 'from') ?? str(p, 'sender');
    final text = (p['message'] ?? p['text'] ?? p['body'])?.toString();
    if (phone == null || text == null) throw ApiError.badRequest('phoneNumber and message are required.');
    final id = (p['messageId'] ?? p['id'] ?? b['id'])?.toString();
    final reply = await sms.handleInbound(phone, text, gatewayMessageId: id);
    return json({'ok': true, 'duplicate': reply == null});
  });

bool _sameText(String a, String b) {
  if (a.length != b.length) return false;
  var x = 0;
  for (var i = 0; i < a.length; i++) {
    x |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return x == 0;
}

/// Officials: SMS log and, in simulated mode, the SMS simulator.
/// Mounted at /api/admin/sms.
Router adminSmsRoutes(Db db, SmsService sms) => Router()
  ..get('/', (Request r) async {
    requireAdmin(r);
    final p = paging(r);
    final dir = r.url.queryParameters['direction'];
    final q = r.url.queryParameters['q']?.trim();
    final rows = await db.query('''
      SELECT m.id, m.direction, m.channel, m.phone_number, m.body, m.command, m.status,
             m.error, m.related_ref, m.attempts, m.created_at, u.full_name
      FROM sms_messages m LEFT JOIN users u ON u.id = m.user_id
      WHERE (@dir::text IS NULL OR m.direction = @dir)
        AND (@q::text IS NULL OR m.phone_number LIKE '%' || @q || '%'
             OR m.body ILIKE '%' || @q || '%' OR u.full_name ILIKE '%' || @q || '%')
      ORDER BY m.id DESC LIMIT @l OFFSET @o''', params: {
      'dir': (dir == 'inbound' || dir == 'outbound') ? dir : null,
      'q': (q == null || q.isEmpty) ? null : q,
      'l': p.limit,
      'o': p.offset,
    });
    return json({
      'simulated': sms.simulated,
      'items': [
        for (final m in rows)
          {
            'id': m['id'],
            'direction': m['direction'],
            'channel': m['channel'],
            'phoneNumber': m['phone_number'],
            'residentName': m['full_name'],
            'body': m['body'],
            'command': m['command'],
            'status': m['status'],
            'error': m['error'],
            'relatedRef': m['related_ref'],
            'attempts': m['attempts'],
            'createdAt': m['created_at'],
          }
      ],
      'page': p.page,
    });
  })
  // Pretend a resident texted the barangay number. Simulated mode only.
  ..post('/simulate', (Request r) async {
    final admin = requireAdmin(r);
    if (!sms.simulated) {
      throw ApiError.conflict('The simulator works only while SMS_MODE=simulated.');
    }
    final b = await readJson(r);
    final phone = str(b, 'phoneNumber');
    final text = b['message'] is String ? b['message'] as String : '';
    validate({
      'phoneNumber': Validators.phMobile(phone),
      'message': text.trim().isEmpty ? 'Type a message.' : null,
    });
    final reply = await sms.handleInbound(phone!, text);
    await audit(db, actorId: admin.id, action: 'sms_simulated', details: {'phone': phone});
    return json({'reply': reply});
  });

/// Resident phone verification for SMS Mode, mounted at /api/auth/me/phone.
Router phoneVerificationRoutes(Db db, SmsService sms) => Router()
  ..post('/send-code', (Request r) async {
    final u = requireResident(r);
    final p = await db.one('SELECT mobile_number, mobile_verified_at FROM resident_profiles WHERE user_id = @u',
        params: {'u': u.id});
    if (p!['mobile_verified_at'] != null) {
      throw ApiError.conflict('This number is already verified.');
    }
    final recent = await db.one('''
      SELECT count(*) FILTER (WHERE created_at > now() - interval '60 seconds') AS minute,
             count(*) FILTER (WHERE created_at > now() - interval '1 day') AS day
      FROM phone_verifications WHERE purpose = 'verify' AND user_id = @u''', params: {'u': u.id});
    if ((recent!['minute'] as int) > 0) {
      throw ApiError(429, 'Please wait a minute before asking for another code.');
    }
    if ((recent['day'] as int) >= 5) {
      throw ApiError(429, 'Too many codes today. Try again tomorrow or visit the barangay hall.');
    }
    final code = (Random.secure().nextInt(900000) + 100000).toString();
    final mobile = p['mobile_number'] as String;
    await db.query('''
      INSERT INTO phone_verifications(user_id, mobile_number, code_hash, expires_at)
      VALUES (@u, @m, @h, now() + interval '10 minutes')''',
        params: {'u': u.id, 'm': mobile, 'h': hashToken(code)});
    await sms.send(mobile, SmsText.verifyCode(code), userId: u.id, command: 'verify_code');
    return json({
      'ok': true,
      'sentTo': mobile,
      // Simulation only: no real SMS is sent, so show the code to the tester.
      if (sms.simulated) 'simulatedCode': code,
    });
  })
  ..post('/verify', (Request r) async {
    final u = requireResident(r);
    final code = str(await readJson(r), 'code')?.replaceAll(' ', '') ?? '';
    final v = await db.one('''
      SELECT v.id, v.code_hash, v.attempts FROM phone_verifications v
      JOIN resident_profiles p ON p.user_id = v.user_id AND p.mobile_number = v.mobile_number
      WHERE v.user_id = @u AND v.purpose = 'verify' AND v.verified_at IS NULL AND v.expires_at > now()
      ORDER BY v.id DESC LIMIT 1''', params: {'u': u.id});
    const bad = 'Please correct the highlighted fields.';
    if (v == null) {
      throw ApiError(422, bad, fields: {'code': 'The code expired. Ask for a new one.'});
    }
    if ((v['attempts'] as int) >= 5) {
      throw ApiError(422, bad, fields: {'code': 'Too many wrong tries. Ask for a new code.'});
    }
    if (hashToken(code) != v['code_hash']) {
      await db.query('UPDATE phone_verifications SET attempts = attempts + 1 WHERE id = @id',
          params: {'id': v['id']});
      throw ApiError(422, bad, fields: {'code': 'Wrong code. Check the text message and try again.'});
    }
    await db.tx((s) async {
      await db.query('UPDATE phone_verifications SET verified_at = now() WHERE id = @id',
          params: {'id': v['id']}, session: s);
      await db.query('UPDATE resident_profiles SET mobile_verified_at = now() WHERE user_id = @u',
          params: {'u': u.id}, session: s);
      await audit(db, actorId: u.id, action: 'phone_verified', ip: clientIp(r), session: s);
    });
    return json({'ok': true, 'mobileVerified': true});
  });
