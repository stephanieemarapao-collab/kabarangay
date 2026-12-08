import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';

/// Dashboard statistics, residents, activity logs and official accounts.
Router adminRoutes(Db db) => Router()
  // ---------------------------------------------------------------- stats
  ..get('/stats', (Request r) async {
    requireAdmin(r);
    final counts = await db.one('''
      SELECT
        (SELECT count(*) FROM users WHERE role_code = 'resident') AS residents,
        (SELECT count(*) FROM concerns) AS concerns,
        (SELECT count(*) FROM concerns WHERE status IN ('submitted','under_review','in_progress')) AS pending_concerns,
        (SELECT count(*) FROM document_requests WHERE status IN ('submitted','under_review','processing','printing')) AS pending_documents,
        (SELECT count(*) FROM document_requests WHERE status = 'ready_for_pickup') AS ready_for_pickup,
        (SELECT count(*) FROM announcements WHERE status = 'published') AS published_announcements,
        (SELECT count(*) FROM concerns WHERE created_at >= date_trunc('day', now())) AS concerns_today,
        (SELECT count(*) FROM document_requests WHERE created_at >= date_trunc('day', now())) AS documents_today''');
    final byConcern = await db.query(
        'SELECT status, count(*) AS n FROM concerns GROUP BY status');
    final byDoc = await db.query(
        'SELECT status, count(*) AS n FROM document_requests GROUP BY status');
    final recentConcerns = await db.query('''
      SELECT c.reference_no, c.title, c.status, c.priority, c.channel, c.created_at, u.full_name
      FROM concerns c JOIN users u ON u.id = c.resident_id
      ORDER BY c.created_at DESC LIMIT 5''');
    final recentDocs = await db.query('''
      SELECT d.reference_no, d.status, d.created_at, t.name AS type_name, u.full_name
      FROM document_requests d JOIN document_types t ON t.id = d.document_type_id
      JOIN users u ON u.id = d.resident_id
      ORDER BY d.created_at DESC LIMIT 5''');
    return json({
      'totals': {
        'residents': counts!['residents'],
        'concerns': counts['concerns'],
        'pendingConcerns': counts['pending_concerns'],
        'pendingDocumentRequests': counts['pending_documents'],
        'readyForPickup': counts['ready_for_pickup'],
        'publishedAnnouncements': counts['published_announcements'],
        'concernsToday': counts['concerns_today'],
        'documentRequestsToday': counts['documents_today'],
      },
      'concernsByStatus': {for (final s in ConcernStatus.values) s.code: 0}
        ..addAll({for (final x in byConcern) x['status'] as String: x['n']}),
      'documentRequestsByStatus': {
        for (final s in DocumentRequestStatus.values) s.code: 0
      }..addAll({for (final x in byDoc) x['status'] as String: x['n']}),
      'recentConcerns': [
        for (final c in recentConcerns)
          {
            'referenceNo': c['reference_no'],
            'title': c['title'],
            'status': c['status'],
            'priority': c['priority'],
            'channel': c['channel'],
            'residentName': c['full_name'],
            'createdAt': c['created_at'],
          }
      ],
      'recentDocumentRequests': [
        for (final d in recentDocs)
          {
            'referenceNo': d['reference_no'],
            'documentType': d['type_name'],
            'status': d['status'],
            'residentName': d['full_name'],
            'createdAt': d['created_at'],
          }
      ],
    });
  })
  // --------------------------------------------------------- activity logs
  ..get('/activity-logs', (Request r) async {
    requireAdmin(r);
    final p = paging(r);
    final q = r.url.queryParameters;
    final where = <String>[];
    final params = <String, Object?>{};
    if (q['action'] case final a? when a.isNotEmpty) {
      where.add('l.action = @act');
      params['act'] = a;
    }
    if (q['scope'] == 'officials') where.add("u.role_code <> 'resident'");
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.query('''
      SELECT l.id, l.action, l.entity_type, l.entity_id, l.details, l.ip_address, l.created_at,
             u.full_name, u.role_code
      FROM activity_logs l LEFT JOIN users u ON u.id = l.actor_id
      $w ORDER BY l.created_at DESC, l.id DESC LIMIT @l OFFSET @o''',
        params: {...params, 'l': p.limit, 'o': p.offset});
    return json({
      'items': [
        for (final l in rows)
          {
            'id': l['id'],
            'action': l['action'],
            'entityType': l['entity_type'],
            'entityId': l['entity_id'],
            'details': l['details'],
            'ipAddress': l['ip_address'],
            'actorName': l['full_name'],
            'actorRole': l['role_code'],
            'createdAt': l['created_at'],
          }
      ],
      'page': p.page,
    });
  })
  // -------------------------------------------------------------- residents
  ..get('/residents', (Request r) async {
    requireAdmin(r);
    final p = paging(r);
    final q = r.url.queryParameters;
    final params = <String, Object?>{'l': p.limit, 'o': p.offset};
    var w = "WHERE u.role_code = 'resident'";
    if (q['q'] case final s? when s.trim().isNotEmpty) {
      w += ' AND (u.full_name ILIKE @q OR p.mobile_number ILIKE @q OR p.purok ILIKE @q)';
      params['q'] = '%${s.trim().replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    }
    if (q['purok'] case final s? when s.isNotEmpty) {
      w += ' AND p.purok = @purok';
      params['purok'] = s;
    }
    final rows = await db.query('''
      SELECT u.id, u.full_name, u.is_active, u.created_at,
             p.purok, p.mobile_number, p.mobile_verified_at,
             (SELECT count(*) FROM concerns c WHERE c.resident_id = u.id) AS concerns,
             (SELECT count(*) FROM document_requests d WHERE d.resident_id = u.id) AS documents
      FROM users u LEFT JOIN resident_profiles p ON p.user_id = u.id
      $w ORDER BY u.created_at DESC LIMIT @l OFFSET @o''', params: params);
    return json({
      'items': [for (final x in rows) _residentJson(x)],
      'page': p.page,
    });
  })
  ..get('/residents/<id|[0-9]+>', (Request r, String id) async {
    requireAdmin(r);
    final x = await db.one('''
      SELECT u.id, u.full_name, u.is_active, u.created_at,
             p.purok, p.address_line, p.birth_date, p.mobile_number, p.mobile_verified_at,
             (SELECT count(*) FROM concerns c WHERE c.resident_id = u.id) AS concerns,
             (SELECT count(*) FROM document_requests d WHERE d.resident_id = u.id) AS documents
      FROM users u LEFT JOIN resident_profiles p ON p.user_id = u.id
      WHERE u.id = @id AND u.role_code = 'resident' ''', params: {'id': int.parse(id)});
    if (x == null) throw ApiError.notFound('Resident not found.');
    return json({
      'resident': {
        ..._residentJson(x),
        'address': x['address_line'],
        'birthDate': (x['birth_date'] as DateTime?)?.toIso8601String().substring(0, 10),
      }
    });
  })
  ..patch('/residents/<id|[0-9]+>/active', (Request r, String id) async {
    final admin = requireAdmin(r);
    final active = (await readJson(r))['isActive'];
    if (active is! bool) throw ApiError.badRequest('isActive must be true or false.');
    final x = await db.one('''
      UPDATE users SET is_active = @a, updated_at = now()
      WHERE id = @id AND role_code = 'resident' RETURNING id''',
        params: {'a': active, 'id': int.parse(id)});
    if (x == null) throw ApiError.notFound('Resident not found.');
    if (!active) {
      await db.query('''UPDATE sessions SET revoked_at = now()
          WHERE user_id = @id AND revoked_at IS NULL''', params: {'id': x['id']});
    }
    await audit(db,
        actorId: admin.id,
        action: active ? 'resident_activated' : 'resident_deactivated',
        entityType: 'user',
        entityId: x['id'] as int,
        ip: clientIp(r));
    return json({'ok': true});
  })
  // Admin-assisted password recovery: the official verifies the resident in
  // person, then hands over the temporary password shown once here.
  ..post('/residents/<id|[0-9]+>/reset-password', (Request r, String id) async {
    final admin = requireAdmin(r);
    final temp = temporaryPassword();
    final x = await db.one('''
      UPDATE users SET password_hash = @p, must_change_password = TRUE,
        failed_logins = 0, locked_until = NULL, updated_at = now()
      WHERE id = @id AND role_code = 'resident' RETURNING id''',
        params: {'p': hashPassword(temp), 'id': int.parse(id)});
    if (x == null) throw ApiError.notFound('Resident not found.');
    await db.query('''UPDATE sessions SET revoked_at = now()
        WHERE user_id = @id AND revoked_at IS NULL''', params: {'id': x['id']});
    await audit(db,
        actorId: admin.id,
        action: 'resident_password_reset',
        entityType: 'user',
        entityId: x['id'] as int,
        ip: clientIp(r));
    return json({
      'temporaryPassword': temp,
      'note': 'Give this to the resident in person. They must change it at next sign-in.',
    });
  })
  // ------------------------------------------- official accounts (PB only)
  ..get('/officials', (Request r) async {
    requireAdmin(r);
    final rows = await db.query('''
      SELECT id, username, full_name, role_code, is_active, created_at
      FROM users WHERE role_code <> 'resident' ORDER BY id''');
    return json({
      'items': [
        for (final o in rows)
          {
            'id': o['id'],
            'username': o['username'],
            'fullName': o['full_name'],
            'role': o['role_code'],
            'isActive': o['is_active'],
            'createdAt': o['created_at'],
          }
      ]
    });
  })
  ..post('/officials', (Request r) async {
    final pb = requirePunongBarangay(r);
    final b = await readJson(r);
    final fullName = str(b, 'fullName');
    final username = str(b, 'username')?.toLowerCase();
    final password = b['password'] is String ? b['password'] as String : null;
    final role = str(b, 'role');
    validate({
      'fullName': Validators.fullName(fullName),
      'username': Validators.username(username),
      'password': Validators.password(password),
      'role': role == UserRole.secretary.code || role == UserRole.punongBarangay.code
          ? null
          : 'Choose Punong Barangay or Barangay Secretary.',
    });
    await ensureUsernameFree(db, null, username!);
    final key = await ensureNameFree(db, null, fullName!);
    // The Punong Barangay assigns the password; no registration needed.
    final row = await db.one('''
      INSERT INTO users(username, name_key, password_hash, role_code, full_name)
      VALUES (@un, @k, @p, @r, @n) RETURNING id''',
        params: {'un': username, 'k': key, 'p': hashPassword(password!), 'r': role, 'n': fullName});
    await audit(db,
        actorId: pb.id,
        action: 'official_created',
        entityType: 'user',
        entityId: row!['id'] as int,
        details: {'fullName': fullName, 'username': username, 'role': role},
        ip: clientIp(r));
    return json({'id': row['id'], 'username': username}, status: 201);
  })
  // The Punong Barangay and the Secretary reset each other's forgotten
  // password. Your own password is changed from Profile & Password instead.
  ..post('/officials/<id|[0-9]+>/reset-password', (Request r, String id) async {
    final admin = requireAdmin(r);
    if (int.parse(id) == admin.id) {
      throw ApiError.conflict(
          'Use Change Password for your own account. Another official must reset it if you forgot it.');
    }
    final temp = temporaryPassword();
    final x = await db.one('''
      UPDATE users SET password_hash = @p, must_change_password = TRUE,
        failed_logins = 0, locked_until = NULL, updated_at = now()
      WHERE id = @id AND role_code <> 'resident' RETURNING id''',
        params: {'p': hashPassword(temp), 'id': int.parse(id)});
    if (x == null) throw ApiError.notFound('Official not found.');
    await db.query('''UPDATE sessions SET revoked_at = now()
        WHERE user_id = @id AND revoked_at IS NULL''', params: {'id': x['id']});
    await audit(db,
        actorId: admin.id,
        action: 'official_password_reset',
        entityType: 'user',
        entityId: x['id'] as int,
        ip: clientIp(r));
    return json({
      'temporaryPassword': temp,
      'note': 'Give this to the official in person. They must change it at next sign-in.',
    });
  })
  ..patch('/officials/<id|[0-9]+>/active', (Request r, String id) async {
    final pb = requirePunongBarangay(r);
    final active = (await readJson(r))['isActive'];
    if (active is! bool) throw ApiError.badRequest('isActive must be true or false.');
    if (int.parse(id) == pb.id) {
      throw ApiError.conflict('You cannot deactivate your own account.');
    }
    final x = await db.one('''
      UPDATE users SET is_active = @a, updated_at = now()
      WHERE id = @id AND role_code <> 'resident' RETURNING id''',
        params: {'a': active, 'id': int.parse(id)});
    if (x == null) throw ApiError.notFound('Official not found.');
    if (!active) {
      await db.query('''UPDATE sessions SET revoked_at = now()
          WHERE user_id = @id AND revoked_at IS NULL''', params: {'id': x['id']});
    }
    await audit(db,
        actorId: pb.id,
        action: active ? 'official_activated' : 'official_deactivated',
        entityType: 'user',
        entityId: x['id'] as int,
        ip: clientIp(r));
    return json({'ok': true});
  });

Map<String, Object?> _residentJson(Row x) => {
      'id': x['id'],
      'fullName': x['full_name'],
      'purok': x['purok'],
      'mobileNumber': x['mobile_number'],
      'mobileVerified': x['mobile_verified_at'] != null,
      'isActive': x['is_active'],
      'concernCount': x['concerns'],
      'documentRequestCount': x['documents'],
      'createdAt': x['created_at'],
    };
