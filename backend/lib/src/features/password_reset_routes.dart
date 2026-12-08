import 'dart:io';

import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../email/email.dart';
import '../http/api.dart';
import '../services.dart';

/// The same answer whether or not an account uses the address, so the form
/// never tells anyone who is registered.
const forgotPasswordReply = 'If an account uses this email address, we sent it a link to reset the password. '
    'The link works for 30 minutes. Check your Spam folder too.';

/// One message for every unusable link (unknown, expired, used, replaced).
const badResetLink = 'This reset link is invalid or has expired. Ask for a new one.';

const resetLinkMinutes = 30;

/// Forgot password, mounted at /api/auth/password-reset. A one-time link goes
/// to the email address saved on the account; opening it proves the person
/// owns that address. Residents and officials alike; no barangay code needed.
Router passwordResetRoutes(Db db, EmailSender mailer, String appUrl) => Router()
  ..post('/request', (Request r) async {
    final raw = str(await readJson(r), 'email');
    validate({'email': Validators.email(raw)});
    final email = Validators.normalizeEmail(raw)!;
    final u = await db.one('''
      SELECT id, full_name, email FROM users WHERE lower(email) = @e AND is_active''', params: {'e': email});
    if (u == null) return json({'ok': true, 'message': forgotPasswordReply});
    final userId = u['id'] as int;

    // Limits: one link a minute and five a day per account. Over the limit
    // nothing is sent, but the answer stays the same.
    final recent = await db.one('''
      SELECT count(*) FILTER (WHERE created_at > now() - interval '60 seconds') AS minute,
             count(*) FILTER (WHERE created_at > now() - interval '1 day') AS day
      FROM password_resets WHERE user_id = @u''', params: {'u': userId});
    if ((recent!['minute'] as int) > 0 || (recent['day'] as int) >= 5) {
      return json({'ok': true, 'message': forgotPasswordReply});
    }

    final token = newToken();
    await db.tx((s) async {
      // Only the newest link works.
      await db.query('''UPDATE password_resets SET expires_at = now()
          WHERE user_id = @u AND used_at IS NULL AND expires_at > now()''', params: {'u': userId}, session: s);
      await db.query('''
        INSERT INTO password_resets(user_id, email, token_hash, expires_at)
        VALUES (@u, @e, @h, now() + make_interval(mins => $resetLinkMinutes))''',
          params: {'u': userId, 'e': u['email'], 'h': hashToken(token)}, session: s);
      await audit(db, actorId: userId, action: 'password_reset_link_sent', ip: clientIp(r), session: s);
    });
    final link = '$appUrl/#/reset-password?token=$token';
    try {
      await mailer.send(resetEmail(to: u['email'] as String, name: u['full_name'] as String, link: link));
    } catch (e) {
      // Same answer either way; the failure goes to the server log.
      stderr.writeln('Password reset email to user $userId failed: $e');
    }
    return json({'ok': true, 'message': forgotPasswordReply});
  })
  // Lets the Reset Password page say early that a link is no longer usable.
  ..post('/check', (Request r) async {
    final token = str(await readJson(r), 'token') ?? '';
    return json({'valid': await _usable(db, token) != null});
  })
  ..post('/confirm', (Request r) async {
    final b = await readJson(r);
    final token = str(b, 'token') ?? '';
    final next = b['newPassword'] is String ? b['newPassword'] as String : null;
    validate({'newPassword': Validators.password(next)});
    final reset = await _usable(db, token);
    if (reset == null) throw ApiError(410, badResetLink);
    final userId = reset['user_id'] as int;
    final done = await db.tx((s) async {
      // Mark the link used first; a second use of the same link changes nothing.
      final claimed = await db.query('''UPDATE password_resets SET used_at = now()
          WHERE id = @id AND used_at IS NULL RETURNING id''', params: {'id': reset['id']}, session: s);
      if (claimed.isEmpty) return false;
      await db.query('''UPDATE users SET password_hash = @p, must_change_password = FALSE,
          failed_logins = 0, locked_until = NULL, updated_at = now() WHERE id = @u''',
          params: {'p': hashPassword(next!), 'u': userId}, session: s);
      // Sign out every device: whoever had the old password is out.
      await db.query('UPDATE sessions SET revoked_at = now() WHERE user_id = @u AND revoked_at IS NULL',
          params: {'u': userId}, session: s);
      await audit(db, actorId: userId, action: 'password_reset_by_email', ip: clientIp(r), session: s);
      return true;
    });
    if (!done) throw ApiError(410, badResetLink);
    return json({'ok': true, 'message': 'Your password was changed. Sign in with your new password.'});
  });

/// The reset for [token] if it can still be used: not used, not expired, and
/// still for the email address on the (active) account.
Future<Row?> _usable(Db db, String token) async {
  if (token.length < 20 || token.length > 100) return null;
  return db.one('''
    SELECT r.id, r.user_id FROM password_resets r
    JOIN users u ON u.id = r.user_id AND u.is_active AND lower(u.email) = lower(r.email)
    WHERE r.token_hash = @h AND r.used_at IS NULL AND r.expires_at > now()''',
      params: {'h': hashToken(token)});
}

/// The reset email. It never contains a password.
Email resetEmail({required String to, required String name, required String link}) {
  final safeName = escapeHtml(name);
  return Email(
    to: to,
    subject: 'Reset your KaBarangay password',
    text: 'Hello $name,\n\n'
        'We received a request to reset the password of your KaBarangay account. '
        'Open this link to choose a new password (it works for $resetLinkMinutes minutes, once):\n\n'
        '$link\n\n'
        'If you did not ask for this, ignore this email; your password stays the same.\n\n'
        'Barangay San Andres, Panaon',
    html: '''
<div style="font-family:Arial,Helvetica,sans-serif;max-width:520px;margin:auto;color:#10243E">
  <h2 style="color:#0B8A7E;margin-bottom:4px">KaBarangay</h2>
  <p>Hello $safeName,</p>
  <p>We received a request to reset the password of your KaBarangay account.
     Press the button to choose a new password. The link works for $resetLinkMinutes minutes, once.</p>
  <p style="margin:28px 0">
    <a href="$link" style="background:#0FA99A;color:#fff;padding:12px 22px;border-radius:8px;
       text-decoration:none;font-weight:bold">Reset Password</a>
  </p>
  <p style="font-size:13px;color:#64748B">Or copy this link into your browser:<br>$link</p>
  <p style="font-size:13px;color:#64748B">If you did not ask for this, ignore this email; your password stays the same.</p>
  <p style="font-size:13px;color:#64748B">Barangay San Andres, Panaon</p>
</div>''',
  );
}
