import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';

const _userSql = '''
  SELECT u.id, u.username, u.full_name, u.email, u.role_code, u.must_change_password, u.created_at,
         p.purok, p.address_line, p.birth_date, p.mobile_number,
         p.mobile_verified_at, p.sms_opt_in
  FROM users u LEFT JOIN resident_profiles p ON p.user_id = u.id
  WHERE u.id = @id''';

Map<String, Object?> userJson(Row r) => {
      'id': r['id'],
      'fullName': r['full_name'],
      if (r['username'] != null) 'username': r['username'],
      'email': r['email'],
      'role': r['role_code'],
      'mustChangePassword': r['must_change_password'],
      'createdAt': r['created_at'],
      if (r['role_code'] == UserRole.resident.code)
        'profile': {
          'purok': r['purok'],
          'address': r['address_line'],
          'birthDate': (r['birth_date'] as DateTime?)
              ?.toIso8601String()
              .substring(0, 10),
          'mobileNumber': r['mobile_number'],
          'mobileVerified': r['mobile_verified_at'] != null,
          'smsOptIn': r['sms_opt_in'],
        },
    };

DateTime? _birthDate(String? v) {
  if (v == null) return null;
  final d = DateTime.tryParse(v);
  if (d == null || d.isAfter(DateTime.now()) || d.year < 1900) {
    throw ApiError(422, 'Please correct the highlighted fields.',
        fields: {'birthDate': 'Enter a valid date (YYYY-MM-DD).'});
  }
  return d;
}

Router authRoutes(Db db) => Router()
  // ---------------------------------------------------------------- register
  ..post('/register', (Request r) async {
    final b = await readJson(r);
    final password = b['password'] is String ? b['password'] as String : null;
    final fullName = str(b, 'fullName');
    final purok = str(b, 'purok');
    final mobileRaw = str(b, 'mobileNumber');
    final email = str(b, 'email');
    validate({
      'fullName': Validators.fullName(fullName),
      'mobileNumber': Validators.phMobile(mobileRaw),
      'email': Validators.optionalEmail(email),
      'purok': Validators.purok(purok),
      'password': Validators.password(password),
    });
    final mobile = Validators.normalizePhMobile(mobileRaw)!;
    final birth = _birthDate(str(b, 'birthDate'));
    final client = str(b, 'client') == 'web' ? 'web' : 'app';

    final token = newToken();
    final user = await db.tx((s) async {
      final key = await ensureNameFree(db, s, fullName!);
      await _ensureMobileFree(db, s, mobile);
      await _ensureEmailFree(db, s, Validators.normalizeEmail(email));
      final u = await db.one('''
        INSERT INTO users(name_key, password_hash, role_code, full_name, email)
        VALUES (@k, @p, 'resident', @n, @e) RETURNING id''',
          params: {'k': key, 'p': hashPassword(password!), 'n': fullName, 'e': Validators.normalizeEmail(email)},
          session: s);
      final id = u!['id'] as int;
      await db.query('''
        INSERT INTO resident_profiles(user_id, purok, address_line, birth_date, mobile_number)
        VALUES (@id, @purok, @addr, @bd, @m)''',
          params: {
            'id': id,
            'purok': purok,
            'addr': str(b, 'address'),
            'bd': birth,
            'm': mobile,
          },
          session: s);
      await _createSession(db, s, id, client, UserRole.resident, token);
      await audit(db,
          actorId: id, action: 'resident_registered', ip: clientIp(r), session: s);
      return db.one(_userSql, params: {'id': id}, session: s);
    });
    return json({'token': token, 'user': userJson(user!)}, status: 201);
  })
  // ------------------------------------------------------------------- login
  ..post('/login', (Request r) async {
    final b = await readJson(r);
    // Officials sign in with their username; residents with their full name.
    // A resident's mobile number is also accepted as a fallback.
    final login = str(b, 'login') ?? '';
    final mobile = Validators.normalizePhMobile(login);
    final password = b['password'] is String ? b['password'] as String : '';
    final client = str(b, 'client');
    if (client != 'app' && client != 'web') {
      throw ApiError.badRequest('client must be app or web.');
    }
    final where = mobile != null
        ? 'id = (SELECT user_id FROM resident_profiles WHERE mobile_number = @u)'
        : '(username = lower(@raw) OR name_key = @u)';
    final row = await db.one('''
      SELECT id, password_hash, role_code, is_active, failed_logins, locked_until
      FROM users WHERE $where
      ${mobile == null ? 'ORDER BY (username IS NOT DISTINCT FROM lower(@raw)) DESC' : ''}
      LIMIT 1''',
        params: {'u': mobile ?? Validators.nameKey(login), if (mobile == null) 'raw': login.trim()});

    const invalid = 'Incorrect name/username or password.';
    if (row == null) {
      checkPassword(password, dummyHash); // equalize timing
      throw ApiError(401, invalid);
    }
    final id = row['id'] as int;
    final lockedUntil = row['locked_until'] as DateTime?;
    if (lockedUntil != null && lockedUntil.isAfter(DateTime.now())) {
      final mins = lockedUntil.difference(DateTime.now()).inMinutes + 1;
      throw ApiError(423,
          'Account locked after repeated failed attempts. Try again in $mins minute(s).');
    }
    if (!checkPassword(password, row['password_hash'] as String)) {
      final failed = (row['failed_logins'] as int) + 1;
      final lock = failed >= maxFailedLogins;
      await db.query('''
        UPDATE users SET failed_logins = @f,
          locked_until = CASE WHEN @lock THEN now() + make_interval(mins => @m) ELSE NULL END
        WHERE id = @id''', params: {
        'f': lock ? 0 : failed,
        'lock': lock,
        'm': lockDuration.inMinutes,
        'id': id,
      });
      await audit(db,
          actorId: id,
          action: lock ? 'account_locked' : 'login_failed',
          details: {'attempt': failed, 'of': maxFailedLogins},
          ip: clientIp(r));
      if (lock) {
        throw ApiError(423,
            'Account locked after $maxFailedLogins failed attempts. Try again in ${lockDuration.inMinutes} minutes.');
      }
      throw ApiError(401,
          '$invalid ${maxFailedLogins - failed} attempt(s) left.');
    }
    if (row['is_active'] != true) {
      throw ApiError(403, 'This account is deactivated. Please visit the barangay hall.');
    }
    // Residents and officials share one sign-in on both the website and the
    // app; the returned `user.role` decides which screens the client shows.
    final role = UserRole.fromCode(row['role_code'] as String);
    final token = newToken();
    final user = await db.tx((s) async {
      await db.query(
          'UPDATE users SET failed_logins = 0, locked_until = NULL WHERE id = @id',
          params: {'id': id}, session: s);
      await _createSession(db, s, id, client!, role, token);
      await audit(db,
          actorId: id,
          action: 'login_success',
          details: {'client': client},
          ip: clientIp(r),
          session: s);
      return db.one(_userSql, params: {'id': id}, session: s);
    });
    return json({'token': token, 'user': userJson(user!)});
  })
  // ------------------------------------------------------------------ logout
  ..post('/logout', (Request r) async {
    final u = requireUser(r, allowPendingPasswordChange: true);
    await db.query('UPDATE sessions SET revoked_at = now() WHERE id = @id',
        params: {'id': u.sessionId});
    await audit(db, actorId: u.id, action: 'logout', ip: clientIp(r));
    return json({'ok': true});
  })
  // ---------------------------------------------------------------------- me
  ..get('/me', (Request r) async {
    final u = requireUser(r, allowPendingPasswordChange: true);
    final row = await db.one(_userSql, params: {'id': u.id});
    return json({'user': userJson(row!)});
  })
  // --------------------------------------------------------- change password
  ..post('/change-password', (Request r) async {
    final u = requireUser(r, allowPendingPasswordChange: true);
    final b = await readJson(r);
    final current = b['currentPassword'] is String ? b['currentPassword'] as String : '';
    final next = b['newPassword'] is String ? b['newPassword'] as String : null;
    validate({'newPassword': Validators.password(next)});
    final row = await db.one('SELECT password_hash FROM users WHERE id = @id',
        params: {'id': u.id});
    if (!checkPassword(current, row!['password_hash'] as String)) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'currentPassword': 'Current password is incorrect.'});
    }
    if (current == next) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'newPassword': 'Choose a password different from the current one.'});
    }
    await db.tx((s) async {
      await db.query('''UPDATE users SET password_hash = @p,
          must_change_password = FALSE, updated_at = now() WHERE id = @id''',
          params: {'p': hashPassword(next!), 'id': u.id}, session: s);
      // Sign out every other device.
      await db.query('''UPDATE sessions SET revoked_at = now()
          WHERE user_id = @id AND id <> @sid AND revoked_at IS NULL''',
          params: {'id': u.id, 'sid': u.sessionId}, session: s);
      await audit(db,
          actorId: u.id, action: 'password_changed', ip: clientIp(r), session: s);
    });
    return json({'ok': true});
  })
  // ---------------------------------------------------------- resident profile
  ..patch('/me/profile', (Request r) async {
    final u = requireResident(r);
    final b = await readJson(r);
    final fullName = str(b, 'fullName');
    final purok = str(b, 'purok');
    final mobileRaw = str(b, 'mobileNumber');
    // Older app versions do not send an email: leave it as it is.
    final hasEmail = b.containsKey('email');
    final email = Validators.normalizeEmail(str(b, 'email'));
    validate({
      'fullName': Validators.fullName(fullName),
      'purok': Validators.purok(purok),
      'mobileNumber': Validators.phMobile(mobileRaw),
      'email': Validators.optionalEmail(email),
    });
    final mobile = Validators.normalizePhMobile(mobileRaw)!;
    final birth = _birthDate(str(b, 'birthDate'));
    final smsOptIn = b['smsOptIn'] is bool ? b['smsOptIn'] as bool : true;
    final user = await db.tx((s) async {
      final key = await ensureNameFree(db, s, fullName!, exceptUserId: u.id);
      await _ensureMobileFree(db, s, mobile, exceptUserId: u.id);
      if (hasEmail) await _ensureEmailFree(db, s, email, exceptUserId: u.id);
      await db.query('''UPDATE users SET full_name = @n, name_key = @k,
          email = CASE WHEN @he::boolean THEN @e ELSE email END,
          updated_at = now() WHERE id = @id''',
          params: {'n': fullName, 'k': key, 'he': hasEmail, 'e': email, 'id': u.id}, session: s);
      // Changing the number removes its SMS verification.
      await db.query('''
        UPDATE resident_profiles SET purok = @purok, address_line = @addr,
          birth_date = @bd, sms_opt_in = @opt,
          mobile_verified_at = CASE WHEN mobile_number IS NOT DISTINCT FROM @m
                                    THEN mobile_verified_at ELSE NULL END,
          mobile_number = @m, updated_at = now()
        WHERE user_id = @id''', params: {
        'purok': purok,
        'addr': str(b, 'address'),
        'bd': birth,
        'opt': smsOptIn,
        'm': mobile,
        'id': u.id,
      }, session: s);
      return db.one(_userSql, params: {'id': u.id}, session: s);
    });
    return json({'user': userJson(user!)});
  })
  // ------------------------------------------------------ own email address
  // Residents and officials: the address for password reset links.
  ..patch('/me/email', (Request r) async {
    final u = requireUser(r);
    final email = Validators.normalizeEmail(str(await readJson(r), 'email'));
    validate({'email': Validators.optionalEmail(email)});
    final user = await db.tx((s) async {
      await _ensureEmailFree(db, s, email, exceptUserId: u.id);
      await db.query('UPDATE users SET email = @e, updated_at = now() WHERE id = @id',
          params: {'e': email, 'id': u.id}, session: s);
      await audit(db,
          actorId: u.id, action: email == null ? 'email_removed' : 'email_changed', ip: clientIp(r), session: s);
      return db.one(_userSql, params: {'id': u.id}, session: s);
    });
    return json({'user': userJson(user!)});
  })
  // ------------------------------------------------- push device registration
  ..post('/me/devices', (Request r) async {
    final u = requireUser(r);
    final token = str(await readJson(r), 'fcmToken');
    if (token == null || token.length > 4096) {
      throw ApiError.badRequest('fcmToken is required.');
    }
    await db.query('''
      INSERT INTO device_tokens(user_id, fcm_token) VALUES (@u, @t)
      ON CONFLICT (fcm_token) DO UPDATE SET user_id = EXCLUDED.user_id''',
        params: {'u': u.id, 't': token});
    return json({'ok': true});
  });

Future<void> _createSession(
    Db db, dynamic s, int userId, String client, UserRole role, String token) {
  final life = role.isAdmin
      ? adminSessionLifetime
      : (client == 'web' ? residentWebSessionLifetime : residentAppSessionLifetime);
  return db.query('''
    INSERT INTO sessions(user_id, token_hash, client, expires_at)
    VALUES (@u, @h, @c, now() + make_interval(secs => @secs))''',
      params: {
        'u': userId,
        'h': hashToken(token),
        'c': client,
        'secs': life.inSeconds.toDouble(),
      },
      session: s);
}

/// One account per mobile number: it is the resident's sign-in ID and the
/// number SMS Mode recognizes.
/// One account per email address (ignoring case).
Future<void> _ensureEmailFree(Db db, dynamic s, String? email, {int? exceptUserId}) async {
  if (email == null) return;
  final taken = await db.one('''
    SELECT 1 FROM users WHERE lower(email) = lower(@e) AND id IS DISTINCT FROM @except''',
      params: {'e': email, 'except': exceptUserId}, session: s);
  if (taken != null) {
    throw ApiError(422, 'Please correct the highlighted fields.',
        fields: {'email': 'This email is already used by another account.'});
  }
}

Future<void> _ensureMobileFree(Db db, dynamic s, String mobile,
    {int? exceptUserId}) async {
  final taken = await db.one('''
    SELECT 1 FROM resident_profiles
    WHERE mobile_number = @m AND user_id IS DISTINCT FROM @except''',
      params: {'m': mobile, 'except': exceptUserId}, session: s);
  if (taken != null) {
    throw ApiError(422, 'Please correct the highlighted fields.', fields: {
      'mobileNumber':
          'This number is already registered. Sign in instead, or visit the barangay hall if you forgot your password.'
    });
  }
}
