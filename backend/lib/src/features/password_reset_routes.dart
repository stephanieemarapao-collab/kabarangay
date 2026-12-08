import 'dart:io';
import 'dart:math';

import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';
import '../sms/sms.dart';

/// The same answer whether or not the number is registered, so the form
/// never tells anyone who has an account.
const forgotPasswordReply = 'If this mobile number is registered, a 6-digit code was sent to it by SMS. '
    'It expires in 10 minutes.';

/// One message for every failed code check (wrong, expired, used, too many
/// tries, unknown number), for the same reason.
const badResetCode = 'The code is wrong or has expired. Check the text message, or ask for a new code.';

const _purpose = 'password_reset';

String _codeHash(int userId, String code) => hashToken('$_purpose:$userId:$code');

/// Forgot password for residents, mounted at /api/auth/password-reset.
/// A one-time code goes by SMS to the account's registered mobile number;
/// receiving it proves the resident owns the number. No barangay code needed.
Router passwordResetRoutes(Db db, SmsService sms) => Router()
  ..post('/request', (Request r) async {
    final b = await readJson(r);
    final raw = str(b, 'mobileNumber');
    validate({'mobileNumber': Validators.phMobile(raw)});
    final mobile = Validators.normalizePhMobile(raw)!;
    final u = await db.one('''
      SELECT u.id FROM users u JOIN resident_profiles p ON p.user_id = u.id
      WHERE p.mobile_number = @m AND u.is_active''', params: {'m': mobile});
    if (u == null) return json({'ok': true, 'message': forgotPasswordReply});
    final userId = u['id'] as int;

    // Limits: one code a minute and five a day per account. Over the limit
    // nothing is sent, but the answer stays the same.
    final recent = await db.one('''
      SELECT count(*) FILTER (WHERE created_at > now() - interval '60 seconds') AS minute,
             count(*) FILTER (WHERE created_at > now() - interval '1 day') AS day
      FROM phone_verifications WHERE user_id = @u AND purpose = '$_purpose'
    ''', params: {'u': userId});
    if ((recent!['minute'] as int) > 0 || (recent['day'] as int) >= 5) {
      return json({'ok': true, 'message': forgotPasswordReply});
    }

    final code = (Random.secure().nextInt(900000) + 100000).toString();
    await db.tx((s) async {
      // Only the newest code works.
      await db.query('''UPDATE phone_verifications SET expires_at = now()
          WHERE user_id = @u AND purpose = '$_purpose' AND verified_at IS NULL AND expires_at > now()''',
          params: {'u': userId}, session: s);
      await db.query('''
        INSERT INTO phone_verifications(user_id, mobile_number, code_hash, expires_at, purpose)
        VALUES (@u, @m, @h, now() + interval '10 minutes', '$_purpose')''',
          params: {'u': userId, 'm': mobile, 'h': _codeHash(userId, code)}, session: s);
      await audit(db,
          actorId: userId, action: 'password_reset_code_sent', ip: clientIp(r), session: s);
    });
    await sms.send(mobile, SmsText.resetCode(code),
        userId: userId, command: resetCommand, logBody: SmsText.resetCode('******'));
    if (sms.simulated) {
      // No real SMS in simulation: the code is only in the server log, never
      // in the reply or the officials' SMS log.
      stdout.writeln('[SMS SIMULATION] Password reset code for $mobile: $code');
    }
    return json({'ok': true, 'message': forgotPasswordReply});
  })
  ..post('/confirm', (Request r) async {
    final b = await readJson(r);
    final raw = str(b, 'mobileNumber');
    final code = (str(b, 'code') ?? '').replaceAll(RegExp(r'\s'), '');
    final next = b['newPassword'] is String ? b['newPassword'] as String : null;
    validate({
      'mobileNumber': Validators.phMobile(raw),
      'code': RegExp(r'^\d{6}$').hasMatch(code) ? null : 'Enter the 6-digit code from the text message.',
      'newPassword': Validators.password(next),
    });
    final mobile = Validators.normalizePhMobile(raw)!;
    final v = await db.one('''
      SELECT v.id, v.user_id, v.code_hash, v.attempts FROM phone_verifications v
      JOIN users u ON u.id = v.user_id AND u.is_active
      JOIN resident_profiles p ON p.user_id = v.user_id AND p.mobile_number = v.mobile_number
      WHERE p.mobile_number = @m AND v.purpose = '$_purpose'
        AND v.verified_at IS NULL AND v.expires_at > now()
      ORDER BY v.id DESC LIMIT 1''', params: {'m': mobile});
    Never fail() => throw ApiError(422, 'Please correct the highlighted fields.', fields: {'code': badResetCode});
    if (v == null || (v['attempts'] as int) >= 5) fail();
    final userId = v['user_id'] as int;
    if (_codeHash(userId, code) != v['code_hash']) {
      await db.query('UPDATE phone_verifications SET attempts = attempts + 1 WHERE id = @id',
          params: {'id': v['id']});
      fail();
    }
    final used = await db.tx((s) async {
      // Mark the code used first; a second use of the same code changes nothing.
      final claimed = await db.query('''UPDATE phone_verifications SET verified_at = now()
          WHERE id = @id AND verified_at IS NULL RETURNING id''', params: {'id': v['id']}, session: s);
      if (claimed.isEmpty) return false;
      await db.query('''UPDATE users SET password_hash = @p, must_change_password = FALSE,
          failed_logins = 0, locked_until = NULL, updated_at = now() WHERE id = @u''',
          params: {'p': hashPassword(next!), 'u': userId}, session: s);
      // The code proved the resident has the phone.
      await db.query('''UPDATE resident_profiles SET mobile_verified_at = COALESCE(mobile_verified_at, now())
          WHERE user_id = @u''', params: {'u': userId}, session: s);
      // Sign out every device: whoever had the old password is out.
      await db.query('UPDATE sessions SET revoked_at = now() WHERE user_id = @u AND revoked_at IS NULL',
          params: {'u': userId}, session: s);
      await audit(db, actorId: userId, action: 'password_reset_by_sms', ip: clientIp(r), session: s);
      return true;
    });
    if (!used) fail();
    return json({'ok': true, 'message': 'Your password was changed. Sign in with your new password.'});
  });
