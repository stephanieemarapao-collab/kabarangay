import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';
import '../sms/sms.dart';

Map<String, Object?> announcementJson(Row r, {bool admin = false}) => {
      'id': r['id'],
      'title': r['title'],
      'body': r['body'],
      'category': r['category'],
      'publishedAt': r['published_at'],
      if (r.containsKey('read_at')) ...{
        'read': r['read_at'] != null,
        'readAt': r['read_at'],
      },
      if (admin) ...{
        'readCount': r['read_count'],
        'audienceCount': r['audience_count'],
        'status': r['status'],
        'sendSms': r['send_sms'],
        'smsText': r['sms_text'],
        'author': r['author_name'],
        'createdAt': r['created_at'],
        'updatedAt': r['updated_at'],
      },
    };

/// Audience = active residents. Read count = how many of them opened it.
const _adminSelect = '''
  SELECT a.*, u.full_name AS author_name,
    (SELECT count(*) FROM announcement_reads ar
       JOIN users ru ON ru.id = ar.user_id
     WHERE ar.announcement_id = a.id AND ru.role_code = 'resident' AND ru.is_active) AS read_count,
    (SELECT count(*) FROM users WHERE role_code = 'resident' AND is_active) AS audience_count
  FROM announcements a JOIN users u ON u.id = a.author_id''';

/// Escapes LIKE wildcards in user search text.
String _like(String s) =>
    '%${s.trim().replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

const _categories = {'general', 'meeting', 'health', 'assistance', 'activity', 'emergency'};

/// Residents: GET /api/announcements — published only.
Router residentAnnouncementRoutes(Db db) => Router()
  ..get('/', (Request r) async {
    final u = requireUser(r);
    final p = paging(r);
    final rows = await db.query('''
      SELECT a.*, ar.read_at FROM announcements a
      LEFT JOIN announcement_reads ar ON ar.announcement_id = a.id AND ar.user_id = @u
      WHERE a.status = 'published'
      ORDER BY a.published_at DESC LIMIT @l OFFSET @o''',
        params: {'u': u.id, 'l': p.limit, 'o': p.offset});
    final unread = await db.one('''
      SELECT count(*) AS n FROM announcements a
      WHERE a.status = 'published' AND NOT EXISTS (
        SELECT 1 FROM announcement_reads ar
        WHERE ar.announcement_id = a.id AND ar.user_id = @u)''',
        params: {'u': u.id});
    return json({
      'items': rows.map(announcementJson).toList(),
      'unread': unread!['n'],
      'page': p.page,
    });
  })
  ..get('/<id|[0-9]+>', (Request r, String id) async {
    final u = requireUser(r);
    final a = await db.one(
        "SELECT * FROM announcements WHERE id = @id AND status = 'published'",
        params: {'id': int.parse(id)});
    if (a == null) throw ApiError.notFound('Announcement not found.');
    // Opening an announcement marks it read for residents (the first time
    // is kept) and clears its notification.
    DateTime? readAt;
    if (u.role == UserRole.resident) {
      final row = await db.one('''
        INSERT INTO announcement_reads(announcement_id, user_id) VALUES (@a, @u)
        ON CONFLICT (announcement_id, user_id)
          DO UPDATE SET read_at = announcement_reads.read_at
        RETURNING read_at''', params: {'a': a['id'], 'u': u.id});
      readAt = row!['read_at'] as DateTime;
      await db.query('''UPDATE notifications SET read_at = now()
          WHERE user_id = @u AND target_ref = @ref AND read_at IS NULL''',
          params: {'u': u.id, 'ref': 'ANN-${a['id']}'});
    }
    return json({
      'announcement': {
        ...announcementJson(a),
        if (readAt != null) ...{'read': true, 'readAt': readAt},
      }
    });
  });

({String title, String body, String category, bool sendSms, String? smsText})
    _readBody(Map<String, dynamic> b) {
  final title = str(b, 'title');
  final body = str(b, 'body');
  final category = str(b, 'category') ?? 'general';
  final sendSms = b['sendSms'] == true;
  final smsText = str(b, 'smsText');
  validate({
    'title': Validators.lengthBetween(title, 3, 150, 'Title'),
    'body': Validators.lengthBetween(body, 10, 5000, 'Details'),
    'category': _categories.contains(category) ? null : 'Choose a category.',
    'smsText': sendSms && smsText == null
        ? 'Write the short text message to send.'
        : (smsText != null && smsText.length > 160
            ? 'SMS text must be at most 160 characters (one message).'
            : null),
  });
  return (
    title: title!,
    body: body!,
    category: category,
    sendSms: sendSms,
    smsText: sendSms ? smsText : null,
  );
}

/// Admins: /api/admin/announcements
Router adminAnnouncementRoutes(Db db, SmsService sms) => Router()
  ..get('/', (Request r) async {
    requireAdmin(r);
    final status = r.url.queryParameters['status'];
    final p = paging(r);
    final hasStatus =
        AnnouncementStatus.values.any((s) => s.name == status);
    final rows = await db.query('''
      $_adminSelect ${hasStatus ? 'WHERE a.status = @s' : ''}
      ORDER BY a.updated_at DESC LIMIT @l OFFSET @o''',
        params: {if (hasStatus) 's': status, 'l': p.limit, 'o': p.offset});
    return json({
      'items': [for (final a in rows) announcementJson(a, admin: true)],
      'page': p.page,
    });
  })
  ..get('/<id|[0-9]+>', (Request r, String id) async {
    requireAdmin(r);
    final a = await db.one('$_adminSelect WHERE a.id = @id',
        params: {'id': int.parse(id)});
    if (a == null) throw ApiError.notFound('Announcement not found.');
    return json({'announcement': announcementJson(a, admin: true)});
  })
  ..post('/', (Request r) async {
    final admin = requireAdmin(r);
    final v = _readBody(await readJson(r));
    final row = await db.one('''
      INSERT INTO announcements(title, body, category, send_sms, sms_text, author_id)
      VALUES (@t, @b, @c, @s, @st, @a) RETURNING id''', params: {
      't': v.title,
      'b': v.body,
      'c': v.category,
      's': v.sendSms,
      'st': v.smsText,
      'a': admin.id,
    });
    await audit(db,
        actorId: admin.id,
        action: 'announcement_created',
        entityType: 'announcement',
        entityId: row!['id'] as int,
        details: {'title': v.title},
        ip: clientIp(r));
    final a = await db.one('$_adminSelect WHERE a.id = @id', params: {'id': row['id']});
    return json({'announcement': announcementJson(a!, admin: true)}, status: 201);
  })
  ..patch('/<id|[0-9]+>', (Request r, String id) async {
    final admin = requireAdmin(r);
    final v = _readBody(await readJson(r));
    final row = await db.one('''
      UPDATE announcements SET title = @t, body = @b, category = @c,
        send_sms = CASE WHEN status = 'draft' THEN @s ELSE send_sms END,
        sms_text = CASE WHEN status = 'draft' THEN @st ELSE sms_text END,
        updated_at = now()
      WHERE id = @id AND status <> 'archived' RETURNING id''', params: {
      't': v.title,
      'b': v.body,
      'c': v.category,
      's': v.sendSms,
      'st': v.smsText,
      'id': int.parse(id),
    });
    if (row == null) {
      throw ApiError.notFound('Announcement not found or already archived.');
    }
    await audit(db,
        actorId: admin.id,
        action: 'announcement_updated',
        entityType: 'announcement',
        entityId: row['id'] as int,
        details: {'title': v.title},
        ip: clientIp(r));
    final a = await db.one('$_adminSelect WHERE a.id = @id', params: {'id': row['id']});
    return json({'announcement': announcementJson(a!, admin: true)});
  })
  // Who read it and who has not: ?status=read|unread&q=&purok=&page=
  ..get('/<id|[0-9]+>/readers', (Request r, String id) async {
    requireAdmin(r);
    final annId = int.parse(id);
    final q = r.url.queryParameters;
    final p = paging(r, max: 200);
    final exists = await db.one('SELECT 1 FROM announcements WHERE id = @id',
        params: {'id': annId});
    if (exists == null) throw ApiError.notFound('Announcement not found.');

    final where = ["u.role_code = 'resident'", 'u.is_active'];
    final params = <String, Object?>{'a': annId};
    if (q['status'] == 'read') where.add('ar.read_at IS NOT NULL');
    if (q['status'] == 'unread') where.add('ar.read_at IS NULL');
    if (q['purok'] case final s? when s.isNotEmpty) {
      where.add('pr.purok = @purok');
      params['purok'] = s;
    }
    if (q['q'] case final s? when s.trim().isNotEmpty) {
      where.add('u.full_name ILIKE @q');
      params['q'] = _like(s);
    }
    final rows = await db.query('''
      SELECT u.id, u.full_name, pr.purok, pr.mobile_number, ar.read_at
      FROM users u
      LEFT JOIN resident_profiles pr ON pr.user_id = u.id
      LEFT JOIN announcement_reads ar ON ar.announcement_id = @a AND ar.user_id = u.id
      WHERE ${where.join(' AND ')}
      ORDER BY ar.read_at DESC NULLS LAST, u.full_name
      LIMIT @l OFFSET @o''', params: {...params, 'l': p.limit, 'o': p.offset});
    final counts = await db.one('''
      SELECT count(*) FILTER (WHERE ar.read_at IS NOT NULL) AS read,
             count(*) FILTER (WHERE ar.read_at IS NULL) AS unread
      FROM users u
      LEFT JOIN announcement_reads ar ON ar.announcement_id = @a AND ar.user_id = u.id
      WHERE u.role_code = 'resident' AND u.is_active''', params: {'a': annId});
    return json({
      'readCount': counts!['read'],
      'unreadCount': counts['unread'],
      'items': [
        for (final x in rows)
          {
            'residentId': x['id'],
            'fullName': x['full_name'],
            'purok': x['purok'],
            'mobileNumber': x['mobile_number'],
            'read': x['read_at'] != null,
            'readAt': x['read_at'],
          }
      ],
      'page': p.page,
    });
  })
  ..post('/<id|[0-9]+>/publish', (Request r, String id) async {
    final admin = requireAdmin(r);
    final a = await db.tx((s) async {
      final a = await db.one('''
        UPDATE announcements SET status = 'published', published_at = now(), updated_at = now()
        WHERE id = @id AND status = 'draft' RETURNING *''',
          params: {'id': int.parse(id)}, session: s);
      if (a == null) {
        throw ApiError.conflict('Only draft announcements can be published.');
      }
      // In-app notification for every active resident (also sent as push).
      await db.query('''
        INSERT INTO notifications(user_id, kind, title, body, target_ref)
        SELECT id, 'announcement', @t, left(@b, 200), @ref
        FROM users WHERE role_code = 'resident' AND is_active''',
          params: {'t': a['title'], 'b': a['body'], 'ref': 'ANN-${a['id']}'},
          session: s);
      await audit(db,
          actorId: admin.id,
          action: 'announcement_published',
          entityType: 'announcement',
          entityId: a['id'] as int,
          details: {'title': a['title'], 'sendSms': a['send_sms']},
          ip: clientIp(r),
          session: s);
      return a;
    });
    // Text residents with a verified number who did not text STOP.
    final smsText = (a['sms_text'] as String?)?.trim();
    final queued = a['send_sms'] == true
        ? await sms.broadcastAnnouncement(a['id'] as int,
            (smsText != null && smsText.isNotEmpty) ? smsText : _smsFallback(a['title'] as String))
        : 0;
    return json({
      'ok': true,
      'smsQueued': queued,
      'smsSimulated': sms.simulated,
      'announcementId': a['id'],
    });
  })
  ..post('/<id|[0-9]+>/archive', (Request r, String id) async {
    final admin = requireAdmin(r);
    final a = await db.one('''
      UPDATE announcements SET status = 'archived', updated_at = now()
      WHERE id = @id AND status <> 'archived' RETURNING id, title''',
        params: {'id': int.parse(id)});
    if (a == null) throw ApiError.notFound('Announcement not found or already archived.');
    await audit(db,
        actorId: admin.id,
        action: 'announcement_archived',
        entityType: 'announcement',
        entityId: a['id'] as int,
        details: {'title': a['title']},
        ip: clientIp(r));
    return json({'ok': true});
  });

String _smsFallback(String title) {
  final t = 'KaBarangay: $title. Details in the KaBarangay app.';
  return t.length <= 160 ? t : '${t.substring(0, 157)}...';
}
