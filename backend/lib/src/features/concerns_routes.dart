import 'dart:io';
import 'dart:typed_data';

import 'package:postgres/postgres.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';

const maxAttachmentBytes = 5 * 1024 * 1024;
const maxAttachmentsPerConcern = 3;

Map<String, Object?> concernJson(Row r, {bool admin = false}) => {
      'id': r['id'],
      'referenceNo': r['reference_no'],
      'title': r['title'],
      'category': r['category'],
      'description': r['description'],
      'location': r['location'],
      'channel': r['channel'],
      'status': r['status'],
      'createdAt': r['created_at'],
      'updatedAt': r['updated_at'],
      if (admin) ...{
        'priority': r['priority'],
        'resident': {
          'id': r['resident_id'],
          'fullName': r['resident_name'],
          'purok': r['purok'],
          'mobileNumber': r['mobile_number'],
        },
      },
    };

Map<String, Object?> historyJson(Row r) => {
      'fromStatus': r['from_status'],
      'toStatus': r['to_status'],
      'remarks': r['remarks'],
      'actor': r['actor_name'],
      'createdAt': r['created_at'],
    };

const _adminSelect = '''
  SELECT c.*, u.full_name AS resident_name, p.purok, p.mobile_number
  FROM concerns c JOIN users u ON u.id = c.resident_id
  LEFT JOIN resident_profiles p ON p.user_id = c.resident_id''';

/// Inserts a concern + its first history row and returns the reference number.
/// Shared by the app endpoint and SMS Mode (Phase 7).
Future<Row> createConcern(
  Db db,
  Session s, {
  required int residentId,
  required String title,
  required String category,
  required String description,
  String? location,
  required String channel,
}) async {
  final seq = await db.one("SELECT nextval('concern_ref_seq') AS n", session: s);
  final ref = ReferenceNumber.create(
          ReferenceKind.concern, DateTime.now().year, seq!['n'] as int)
      .toString();
  final row = await db.one('''
    INSERT INTO concerns(reference_no, resident_id, title, category, description, location, channel)
    VALUES (@ref, @rid, @t, @c, @d, @l, @ch) RETURNING *''',
      params: {
        'ref': ref,
        'rid': residentId,
        't': title,
        'c': category,
        'd': description,
        'l': location,
        'ch': channel,
      },
      session: s);
  await db.query('''
    INSERT INTO concern_status_history(concern_id, from_status, to_status, remarks, actor_id)
    VALUES (@id, NULL, 'submitted', @rem, @rid)''',
      params: {
        'id': row!['id'],
        'rem': channel == 'sms' ? 'Submitted by text message.' : null,
        'rid': residentId,
      },
      session: s);
  return row;
}

Future<Map<String, Object?>> _details(Db db, Row c, {required bool admin}) async {
  final history = await db.query('''
    SELECT h.*, r.label AS actor_name
    FROM concern_status_history h
    LEFT JOIN users u ON u.id = h.actor_id LEFT JOIN roles r ON r.code = u.role_code
    WHERE h.concern_id = @id ORDER BY h.created_at, h.id''',
      params: {'id': c['id']});
  final files = await db.query('''
    SELECT id, mime_type, size_bytes, created_at FROM concern_attachments
    WHERE concern_id = @id ORDER BY id''', params: {'id': c['id']});
  return {
    ...concernJson(c, admin: admin),
    'statusExplanation': ConcernStatus.fromCode(c['status'] as String).explanation,
    'history': [
      for (final h in history) historyJson(h),
    ],
    'attachments': [
      for (final f in files)
        {
          'id': f['id'],
          'mimeType': f['mime_type'],
          'sizeBytes': f['size_bytes'],
          'url': '/api/attachments/${f['id']}',
        }
    ],
  };
}

/// Detects the real image type from magic bytes; never trust the header alone.
String? sniffImage(Uint8List b) {
  if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (b.length > 8 &&
      b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    return 'image/png';
  }
  if (b.length > 12 &&
      String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

Future<Uint8List> _readLimited(Request r, int max) async {
  if ((r.contentLength ?? 0) > max) {
    throw ApiError(413, 'Image must be 5 MB or smaller.');
  }
  final out = BytesBuilder(copy: false);
  await for (final chunk in r.read()) {
    out.add(chunk);
    if (out.length > max) throw ApiError(413, 'Image must be 5 MB or smaller.');
  }
  return out.takeBytes();
}

/// Resident endpoints, mounted at /api/concerns.
Router residentConcernRoutes(Db db, Directory uploads) => Router()
  ..post('/', (Request r) async {
    final u = requireResident(r);
    final b = await readJson(r);
    final title = str(b, 'title');
    final description = str(b, 'description');
    final category = str(b, 'category');
    final location = str(b, 'location');
    validate({
      'title': Validators.concernTitle(title),
      'description': Validators.concernDescription(description),
      'category': ConcernCategory.tryCode(category) == null
          ? 'Choose a category.'
          : null,
      if (location != null)
        'location': Validators.lengthBetween(location, 2, 200, 'Location'),
    });
    final c = await db.tx((s) async {
      final c = await createConcern(db, s,
          residentId: u.id,
          title: title!,
          category: category!,
          description: description!,
          location: location,
          channel: 'app');
      await notify(db,
          userId: u.id,
          kind: 'concern_status',
          title: 'Concern received',
          body: 'Your concern ${c['reference_no']} was submitted.',
          targetRef: c['reference_no'] as String,
          session: s);
      return c;
    });
    return json({'concern': concernJson(c)}, status: 201);
  })
  ..get('/', (Request r) async {
    final u = requireResident(r);
    final p = paging(r);
    final rows = await db.query('''
      SELECT * FROM concerns WHERE resident_id = @u
      ORDER BY created_at DESC LIMIT @l OFFSET @o''',
        params: {'u': u.id, 'l': p.limit, 'o': p.offset});
    return json({'items': rows.map(concernJson).toList(), 'page': p.page});
  })
  ..get('/<ref>', (Request r, String ref) async {
    final u = requireResident(r);
    final c = await db.one(
        'SELECT * FROM concerns WHERE reference_no = @ref AND resident_id = @u',
        params: {'ref': ref.toUpperCase(), 'u': u.id});
    if (c == null) throw ApiError.notFound('Concern not found.');
    return json({'concern': await _details(db, c, admin: false)});
  })
  ..post('/<ref>/attachments', (Request r, String ref) async {
    final u = requireResident(r);
    final c = await db.one('''
      SELECT c.id, c.status, (SELECT count(*) FROM concern_attachments a WHERE a.concern_id = c.id) AS n
      FROM concerns c WHERE c.reference_no = @ref AND c.resident_id = @u''',
        params: {'ref': ref.toUpperCase(), 'u': u.id});
    if (c == null) throw ApiError.notFound('Concern not found.');
    if ((c['n'] as int) >= maxAttachmentsPerConcern) {
      throw ApiError.conflict('You can attach up to $maxAttachmentsPerConcern photos.');
    }
    if (ConcernStatus.fromCode(c['status'] as String).isFinal) {
      throw ApiError.conflict('This concern is already closed.');
    }
    final bytes = await _readLimited(r, maxAttachmentBytes);
    final mime = sniffImage(bytes);
    if (mime == null) {
      throw ApiError(415, 'Only JPEG, PNG or WebP photos are allowed.');
    }
    // Stored in the database (never under the client's filename), so photos
    // survive server restarts on hosting without a persistent disk.
    final a = await db.one('''
      INSERT INTO concern_attachments(concern_id, data, mime_type, size_bytes)
      VALUES (@c, @d, @m, @s) RETURNING id''',
        params: {
          'c': c['id'],
          'd': TypedValue(Type.byteArray, bytes),
          'm': mime,
          's': bytes.length,
        });
    return json({
      'attachment': {'id': a!['id'], 'url': '/api/attachments/${a['id']}'}
    }, status: 201);
  });

/// Authenticated download, mounted at /api/attachments. Owner or admin only.
Router attachmentRoutes(Db db, Directory uploads) => Router()
  ..get('/<id|[0-9]+>', (Request r, String id) async {
    final u = requireUser(r);
    final a = await db.one('''
      SELECT a.storage_key, a.data, a.mime_type, c.resident_id
      FROM concern_attachments a JOIN concerns c ON c.id = a.concern_id
      WHERE a.id = @id''', params: {'id': int.parse(id)});
    if (a == null || (!u.role.isAdmin && a['resident_id'] != u.id)) {
      throw ApiError.notFound();
    }
    final headers = {
      'content-type': a['mime_type'] as String,
      'cache-control': 'private, max-age=3600',
      'x-content-type-options': 'nosniff',
    };
    final data = a['data'];
    if (data is List<int>) return Response.ok(data, headers: headers);
    // Photos uploaded before migration 0004 are files on disk.
    final key = a['storage_key'] as String?;
    final f = key == null ? null : File('${uploads.path}${Platform.pathSeparator}$key');
    if (f == null || !await f.exists()) throw ApiError.notFound();
    return Response.ok(f.openRead(), headers: headers);
  });

/// Admin endpoints, mounted at /api/admin/concerns.
Router adminConcernRoutes(Db db) => Router()
  ..get('/', (Request r) async {
    requireAdmin(r);
    final q = r.url.queryParameters;
    final p = paging(r);
    final where = <String>[];
    final params = <String, Object?>{'l': p.limit, 'o': p.offset};
    if (q['status'] case final s? when s.isNotEmpty) {
      where.add('c.status = @status');
      params['status'] = s;
    }
    if (q['category'] case final s? when s.isNotEmpty) {
      where.add('c.category = @cat');
      params['cat'] = s;
    }
    if (q['priority'] case final s? when s.isNotEmpty) {
      where.add('c.priority = @prio');
      params['prio'] = s;
    }
    if (q['q'] case final s? when s.trim().isNotEmpty) {
      where.add('(c.reference_no ILIKE @q OR c.title ILIKE @q OR u.full_name ILIKE @q)');
      params['q'] = '%${s.trim().replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    }
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.query('''
      $_adminSelect $w
      ORDER BY CASE c.priority WHEN 'urgent' THEN 0 WHEN 'high' THEN 1 ELSE 2 END,
               c.created_at DESC
      LIMIT @l OFFSET @o''', params: params);
    final total = await db.one('''
      SELECT count(*) AS n FROM concerns c JOIN users u ON u.id = c.resident_id $w''',
        params: params..removeWhere((k, _) => k == 'l' || k == 'o'));
    return json({
      'items': [for (final c in rows) concernJson(c, admin: true)],
      'page': p.page,
      'total': total!['n'],
    });
  })
  ..get('/<ref>', (Request r, String ref) async {
    requireAdmin(r);
    final c = await db.one('$_adminSelect WHERE c.reference_no = @ref',
        params: {'ref': ref.toUpperCase()});
    if (c == null) throw ApiError.notFound('Concern not found.');
    return json({'concern': await _details(db, c, admin: true)});
  })
  ..patch('/<ref>/status', (Request r, String ref) async {
    final admin = requireAdmin(r);
    final b = await readJson(r);
    final code = str(b, 'status');
    final remarks = str(b, 'remarks');
    final ConcernStatus to;
    try {
      to = ConcernStatus.fromCode(code ?? '');
    } on ArgumentError {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'status': 'Choose a valid status.'});
    }
    validate({
      'remarks': (to == ConcernStatus.rejected || to == ConcernStatus.closed) &&
              remarks == null
          ? 'Please give a reason.'
          : (remarks != null && remarks.length > 1000
              ? 'Remarks must be at most 1000 characters.'
              : null),
    });
    final updated = await db.tx((s) async {
      final c = await db.one(
          'SELECT id, status, resident_id, reference_no FROM concerns WHERE reference_no = @ref FOR UPDATE',
          params: {'ref': ref.toUpperCase()}, session: s);
      if (c == null) throw ApiError.notFound('Concern not found.');
      final from = ConcernStatus.fromCode(c['status'] as String);
      if (!from.next.contains(to)) {
        throw ApiError.conflict(
            'Cannot change status from ${from.label} to ${to.label}.');
      }
      await db.query(
          'UPDATE concerns SET status = @s, updated_at = now() WHERE id = @id',
          params: {'s': to.code, 'id': c['id']}, session: s);
      await db.query('''
        INSERT INTO concern_status_history(concern_id, from_status, to_status, remarks, actor_id)
        VALUES (@id, @f, @t, @rem, @a)''',
          params: {'id': c['id'], 'f': from.code, 't': to.code, 'rem': remarks, 'a': admin.id},
          session: s);
      await notify(db,
          userId: c['resident_id'] as int,
          kind: 'concern_status',
          title: 'Concern ${to.label}',
          body: 'Your concern ${c['reference_no']} is now ${to.label}.'
              '${remarks == null ? '' : ' Remarks: $remarks'}',
          targetRef: c['reference_no'] as String,
          session: s);
      await audit(db,
          actorId: admin.id,
          action: 'concern_status_changed',
          entityType: 'concern',
          entityId: c['id'] as int,
          details: {'ref': c['reference_no'], 'from': from.code, 'to': to.code},
          ip: clientIp(r),
          session: s);
      return db.one('$_adminSelect WHERE c.id = @id',
          params: {'id': c['id']}, session: s);
    });
    return json({'concern': await _details(db, updated!, admin: true)});
  })
  ..patch('/<ref>/priority', (Request r, String ref) async {
    final admin = requireAdmin(r);
    final prio = str(await readJson(r), 'priority');
    if (!ConcernPriority.values.any((p) => p.name == prio)) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'priority': 'Choose low, normal, high or urgent.'});
    }
    final c = await db.one('''
      UPDATE concerns SET priority = @p, updated_at = now()
      WHERE reference_no = @ref RETURNING id, reference_no''',
        params: {'p': prio, 'ref': ref.toUpperCase()});
    if (c == null) throw ApiError.notFound('Concern not found.');
    await audit(db,
        actorId: admin.id,
        action: 'concern_priority_changed',
        entityType: 'concern',
        entityId: c['id'] as int,
        details: {'ref': c['reference_no'], 'priority': prio},
        ip: clientIp(r));
    return json({'ok': true});
  });
