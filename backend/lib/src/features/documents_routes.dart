import 'dart:convert';

import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';
import 'document_templates.dart';

Map<String, Object?> docTypeJson(Row r) => {
      'id': r['id'],
      'name': r['name'],
      'description': r['description'],
      'requirements': r['requirements'],
      'feeNote': r['fee_note'],
      'requiresPayment': r['requires_payment'] == true,
      'isActive': r['is_active'],
    };

Map<String, Object?> requestJson(Row r, {bool admin = false}) => {
      'id': r['id'],
      'referenceNo': r['reference_no'],
      'documentType': {
        'id': r['document_type_id'],
        'name': r['type_name'],
        'requiresPayment': r['requires_payment'] == true,
      },
      'purpose': r['purpose'],
      'details': r['details'],
      'status': r['status'],
      'statusExplanation':
          DocumentRequestStatus.fromCode(r['status'] as String).explanation,
      'readyAt': r['ready_at'],
      'claimedAt': r['claimed_at'],
      'createdAt': r['created_at'],
      'updatedAt': r['updated_at'],
      if (admin)
        'resident': {
          'id': r['resident_id'],
          'fullName': r['resident_name'],
          'purok': r['purok'],
          'mobileNumber': r['mobile_number'],
        },
    };

const _select = '''
  SELECT d.*, t.name AS type_name, t.requires_payment,
         u.full_name AS resident_name, p.purok, p.mobile_number, p.address_line, p.birth_date
  FROM document_requests d
  JOIN document_types t ON t.id = d.document_type_id
  JOIN users u ON u.id = d.resident_id
  LEFT JOIN resident_profiles p ON p.user_id = d.resident_id''';

Future<List<Map<String, Object?>>> _history(Db db, int id) async => [
      for (final h in await db.query('''
        SELECT h.*, r.label AS actor_name FROM document_request_status_history h
        LEFT JOIN users u ON u.id = h.actor_id LEFT JOIN roles r ON r.code = u.role_code
        WHERE h.document_request_id = @id ORDER BY h.created_at, h.id''',
          params: {'id': id}))
        {
          'fromStatus': h['from_status'],
          'toStatus': h['to_status'],
          'remarks': h['remarks'],
          'actor': h['actor_name'],
          'createdAt': h['created_at'],
        }
    ];

/// Validates free-form extra details: up to 10 short string fields.
Map<String, String> _details(Object? v) {
  if (v == null) return {};
  if (v is! Map) throw ApiError.badRequest('details must be an object.');
  if (v.length > 10) throw ApiError.badRequest('Too many detail fields.');
  final out = <String, String>{};
  for (final e in v.entries) {
    final val = e.value;
    if (val is! String || e.key.toString().length > 40 || val.length > 300) {
      throw ApiError.badRequest('Invalid detail field: ${e.key}.');
    }
    if (val.trim().isNotEmpty) out[e.key.toString()] = val.trim();
  }
  return out;
}

/// Public to signed-in residents: GET /api/document-types
Router documentTypeRoutes(Db db) => Router()
  ..get('/', (Request r) async {
    requireUser(r);
    final rows = await db.query(
        'SELECT * FROM document_types WHERE is_active ORDER BY name');
    return json({'items': rows.map(docTypeJson).toList()});
  });

/// Resident endpoints: /api/document-requests
Router residentDocumentRoutes(Db db) => Router()
  ..post('/', (Request r) async {
    final u = requireResident(r);
    final b = await readJson(r);
    final typeId = b['documentTypeId'];
    final purpose = str(b, 'purpose');
    validate({
      'documentTypeId': typeId is int ? null : 'Choose a document.',
      'purpose': Validators.lengthBetween(purpose, 3, 300, 'Purpose'),
    });
    final details = _details(b['details']);
    final t = await db.one(
        'SELECT id, name FROM document_types WHERE id = @id AND is_active',
        params: {'id': typeId});
    if (t == null) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'documentTypeId': 'This document is not available.'});
    }
    final row = await db.tx((s) async {
      final seq =
          await db.one("SELECT nextval('document_ref_seq') AS n", session: s);
      final ref = ReferenceNumber.create(ReferenceKind.documentRequest,
              DateTime.now().year, seq!['n'] as int)
          .toString();
      final d = await db.one('''
        INSERT INTO document_requests(reference_no, resident_id, document_type_id, purpose, details)
        VALUES (@ref, @u, @t, @p, @d::jsonb) RETURNING id''',
          params: {
            'ref': ref,
            'u': u.id,
            't': typeId,
            'p': purpose,
            'd': jsonEncode(details),
          },
          session: s);
      await db.query('''
        INSERT INTO document_request_status_history(document_request_id, to_status, actor_id)
        VALUES (@id, 'submitted', @u)''',
          params: {'id': d!['id'], 'u': u.id}, session: s);
      await notify(db,
          userId: u.id,
          kind: 'document_status',
          title: 'Request received',
          body: 'Your ${t['name']} request $ref was submitted.',
          targetRef: ref,
          session: s);
      return db.one('$_select WHERE d.id = @id',
          params: {'id': d['id']}, session: s);
    });
    return json({'request': requestJson(row!)}, status: 201);
  })
  ..get('/', (Request r) async {
    final u = requireResident(r);
    final p = paging(r);
    final rows = await db.query('''
      $_select WHERE d.resident_id = @u ORDER BY d.created_at DESC
      LIMIT @l OFFSET @o''', params: {'u': u.id, 'l': p.limit, 'o': p.offset});
    return json({'items': rows.map(requestJson).toList(), 'page': p.page});
  })
  ..get('/<ref>', (Request r, String ref) async {
    final u = requireResident(r);
    final d = await db.one(
        '$_select WHERE d.reference_no = @ref AND d.resident_id = @u',
        params: {'ref': ref.toUpperCase(), 'u': u.id});
    if (d == null) throw ApiError.notFound('Request not found.');
    return json({
      'request': {
        ...requestJson(d),
        'history': await _history(db, d['id'] as int),
        'pickup': _pickup(d),
      }
    });
  })
  ..post('/<ref>/cancel', (Request r, String ref) async {
    final u = requireResident(r);
    await db.tx((s) async {
      final d = await db.one('''
        SELECT id, status FROM document_requests
        WHERE reference_no = @ref AND resident_id = @u FOR UPDATE''',
          params: {'ref': ref.toUpperCase(), 'u': u.id}, session: s);
      if (d == null) throw ApiError.notFound('Request not found.');
      if (d['status'] != DocumentRequestStatus.submitted.code) {
        throw ApiError.conflict(
            'Only requests that are not yet being reviewed can be cancelled.');
      }
      await db.query('''UPDATE document_requests SET status = 'cancelled',
          updated_at = now() WHERE id = @id''', params: {'id': d['id']}, session: s);
      await db.query('''
        INSERT INTO document_request_status_history(document_request_id, from_status, to_status, remarks, actor_id)
        VALUES (@id, 'submitted', 'cancelled', 'Cancelled by resident.', @u)''',
          params: {'id': d['id'], 'u': u.id}, session: s);
    });
    return json({'ok': true});
  });

Map<String, Object?>? _pickup(Row d) =>
    d['status'] == DocumentRequestStatus.readyForPickup.code
        ? {
            'instructions':
                'Claim your document in person at the Barangay San Andres hall during office hours. '
                    'Bring a valid ID and your reference number ${d['reference_no']}. '
                    'Any applicable fee is paid at the hall. Documents are not issued electronically.',
          }
        : null;

/// Admin endpoints: /api/admin/document-requests
Router adminDocumentRoutes(Db db) => Router()
  ..get('/', (Request r) async {
    requireAdmin(r);
    final q = r.url.queryParameters;
    final p = paging(r);
    final where = <String>[];
    final params = <String, Object?>{};
    if (q['status'] case final s? when s.isNotEmpty) {
      where.add('d.status = @status');
      params['status'] = s;
    }
    if (intParam(q['typeId']) case final t?) {
      where.add('d.document_type_id = @t');
      params['t'] = t;
    }
    if (q['q'] case final s? when s.trim().isNotEmpty) {
      where.add('(d.reference_no ILIKE @q OR u.full_name ILIKE @q)');
      params['q'] = '%${s.trim().replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    }
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.query(
        '$_select $w ORDER BY d.created_at DESC LIMIT @l OFFSET @o',
        params: {...params, 'l': p.limit, 'o': p.offset});
    final total = await db.one('''SELECT count(*) AS n FROM document_requests d
        JOIN users u ON u.id = d.resident_id $w''', params: params);
    return json({
      'items': [for (final d in rows) requestJson(d, admin: true)],
      'page': p.page,
      'total': total!['n'],
    });
  })
  ..get('/<ref>', (Request r, String ref) async {
    requireAdmin(r);
    final d = await db.one('$_select WHERE d.reference_no = @ref',
        params: {'ref': ref.toUpperCase()});
    if (d == null) throw ApiError.notFound('Request not found.');
    return json({
      'request': {
        ...requestJson(d, admin: true),
        'history': await _history(db, d['id'] as int),
      }
    });
  })
  // The prepared document for one request (generated from its template
  // until an official saves an edited copy).
  ..get('/<ref>/document', (Request r, String ref) async {
    requireAdmin(r);
    final d = await _requestForDocument(db, ref);
    return json(await _documentJson(db, d));
  })
  ..put('/<ref>/document', (Request r, String ref) async {
    final admin = requireAdmin(r);
    final b = await readJson(r);
    final content = validateDocument(b['content']);
    final d = await _requestForDocument(db, ref);
    _ensureDocumentEditable(d);
    final saved = await db.one('''
      SELECT template_key FROM document_request_documents WHERE document_request_id = @id''',
        params: {'id': d['id']});
    final key = saved?['template_key'] as String? ??
        templateKeyFor(d['type_name'] as String);
    await db.tx((s) async {
      await db.query('''
        INSERT INTO document_request_documents(document_request_id, template_key, content, updated_by)
        VALUES (@id, @k, @c::jsonb, @a)
        ON CONFLICT (document_request_id) DO UPDATE
          SET content = EXCLUDED.content, updated_by = EXCLUDED.updated_by, updated_at = now()''',
          params: {'id': d['id'], 'k': key, 'c': jsonEncode(content), 'a': admin.id},
          session: s);
      await audit(db,
          actorId: admin.id,
          action: 'document_edited',
          entityType: 'document_request',
          entityId: d['id'] as int,
          details: {'ref': d['reference_no']},
          ip: clientIp(r),
          session: s);
    });
    return json(await _documentJson(db, d));
  })
  ..post('/<ref>/document/printed', (Request r, String ref) async {
    final admin = requireAdmin(r);
    final d = await _requestForDocument(db, ref);
    _ensureDocumentEditable(d);
    await audit(db,
        actorId: admin.id,
        action: 'document_printed',
        entityType: 'document_request',
        entityId: d['id'] as int,
        details: {'ref': d['reference_no']},
        ip: clientIp(r));
    return json({'ok': true});
  })
  ..patch('/<ref>/status', (Request r, String ref) async {
    final admin = requireAdmin(r);
    final b = await readJson(r);
    final remarks = str(b, 'remarks');
    final DocumentRequestStatus to;
    try {
      to = DocumentRequestStatus.fromCode(str(b, 'status') ?? '');
    } on ArgumentError {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'status': 'Choose a valid status.'});
    }
    validate({
      'remarks': to == DocumentRequestStatus.rejected && remarks == null
          ? 'Please give a reason.'
          : (remarks != null && remarks.length > 1000
              ? 'Remarks must be at most 1000 characters.'
              : null),
    });
    final updated = await db.tx((s) async {
      final d = await db.one('''
        SELECT d.id, d.status, d.resident_id, d.reference_no, t.name AS type_name
        FROM document_requests d JOIN document_types t ON t.id = d.document_type_id
        WHERE d.reference_no = @ref FOR UPDATE OF d''',
          params: {'ref': ref.toUpperCase()}, session: s);
      if (d == null) throw ApiError.notFound('Request not found.');
      final from = DocumentRequestStatus.fromCode(d['status'] as String);
      if (!from.next.contains(to) || to == DocumentRequestStatus.cancelled) {
        throw ApiError.conflict(
            'Cannot change status from ${from.label} to ${to.label}.');
      }
      await db.query('''
        UPDATE document_requests SET status = @s, updated_at = now(),
          ready_at = CASE WHEN @s = 'ready_for_pickup' THEN now() ELSE ready_at END,
          claimed_at = CASE WHEN @s = 'claimed' THEN now() ELSE claimed_at END
        WHERE id = @id''', params: {'s': to.code, 'id': d['id']}, session: s);
      await db.query('''
        INSERT INTO document_request_status_history(document_request_id, from_status, to_status, remarks, actor_id)
        VALUES (@id, @f, @t, @rem, @a)''',
          params: {'id': d['id'], 'f': from.code, 't': to.code, 'rem': remarks, 'a': admin.id},
          session: s);
      final ready = to == DocumentRequestStatus.readyForPickup;
      await notify(db,
          userId: d['resident_id'] as int,
          kind: 'document_status',
          title: ready ? 'Ready for pickup' : 'Request ${to.label}',
          body: ready
              ? 'Your ${d['type_name']} (${d['reference_no']}) is ready. Claim it at the barangay hall with a valid ID.'
              : 'Your ${d['type_name']} request ${d['reference_no']} is now ${to.label}.'
                  '${remarks == null ? '' : ' Remarks: $remarks'}',
          targetRef: d['reference_no'] as String,
          session: s);
      await audit(db,
          actorId: admin.id,
          action: 'document_status_changed',
          entityType: 'document_request',
          entityId: d['id'] as int,
          details: {'ref': d['reference_no'], 'from': from.code, 'to': to.code},
          ip: clientIp(r),
          session: s);
      return db.one('$_select WHERE d.id = @id',
          params: {'id': d['id']}, session: s);
    });
    return json({
      'request': {
        ...requestJson(updated!, admin: true),
        'history': await _history(db, updated['id'] as int),
      }
    });
  });

/// Admin document type management: /api/admin/document-types
Router adminDocumentTypeRoutes(Db db) => Router()
  ..get('/', (Request r) async {
    requireAdmin(r);
    final rows = await db.query('SELECT * FROM document_types ORDER BY name');
    return json({'items': rows.map(docTypeJson).toList()});
  })
  ..post('/', (Request r) async {
    final admin = requireAdmin(r);
    final b = await readJson(r);
    final name = str(b, 'name');
    validate({'name': Validators.lengthBetween(name, 3, 100, 'Name')});
    final dup = await db.one('SELECT 1 FROM document_types WHERE lower(name) = lower(@n)',
        params: {'n': name});
    if (dup != null) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'name': 'A document with this name already exists.'});
    }
    final row = await db.one('''
      INSERT INTO document_types(name, description, requirements, fee_note, requires_payment)
      VALUES (@n, @d, @r, @f, @p) RETURNING *''', params: {
      'n': name,
      'd': str(b, 'description'),
      'r': str(b, 'requirements'),
      'f': str(b, 'feeNote'),
      'p': b['requiresPayment'] == true,
    });
    await audit(db,
        actorId: admin.id,
        action: 'document_type_created',
        entityType: 'document_type',
        entityId: row!['id'] as int,
        details: {'name': name},
        ip: clientIp(r));
    return json({'item': docTypeJson(row)}, status: 201);
  })
  ..patch('/<id|[0-9]+>', (Request r, String id) async {
    final admin = requireAdmin(r);
    final b = await readJson(r);
    final name = str(b, 'name');
    validate({'name': Validators.lengthBetween(name, 3, 100, 'Name')});
    final row = await db.one('''
      UPDATE document_types SET name = @n, description = @d, requirements = @r,
        fee_note = @f, is_active = @a,
        requires_payment = COALESCE(@p::boolean, requires_payment), updated_at = now()
      WHERE id = @id RETURNING *''', params: {
      'n': name,
      'd': str(b, 'description'),
      'r': str(b, 'requirements'),
      'f': str(b, 'feeNote'),
      'a': b['isActive'] is bool ? b['isActive'] : true,
      'p': b['requiresPayment'] is bool ? b['requiresPayment'] : null,
      'id': int.parse(id),
    });
    if (row == null) throw ApiError.notFound();
    await audit(db,
        actorId: admin.id,
        action: 'document_type_updated',
        entityType: 'document_type',
        entityId: row['id'] as int,
        details: {
          'name': name,
          'isActive': row['is_active'],
          'requiresPayment': row['requires_payment'],
        },
        ip: clientIp(r));
    return json({'item': docTypeJson(row)});
  });

Future<Row> _requestForDocument(Db db, String ref) async {
  final d = await db.one('$_select WHERE d.reference_no = @ref',
      params: {'ref': ref.toUpperCase()});
  if (d == null) throw ApiError.notFound('Request not found.');
  return d;
}

bool _documentEditable(Row d) =>
    d['status'] != DocumentRequestStatus.rejected.code &&
    d['status'] != DocumentRequestStatus.cancelled.code;

void _ensureDocumentEditable(Row d) {
  if (!_documentEditable(d)) {
    throw ApiError.conflict(
        'This request was ${DocumentRequestStatus.fromCode(d['status'] as String).label.toLowerCase()}, '
        'so its document can no longer be prepared or printed.');
  }
}

Future<Map<String, Object?>> _documentJson(Db db, Row d) async {
  final saved = await db.one('''
    SELECT x.*, u.full_name AS editor FROM document_request_documents x
    LEFT JOIN users u ON u.id = x.updated_by
    WHERE x.document_request_id = @id''', params: {'id': d['id']});
  final key = saved?['template_key'] as String? ?? templateKeyFor(d['type_name'] as String);
  final pb = await db.one('''
    SELECT full_name FROM users WHERE role_code = 'punong_barangay' AND is_active
    ORDER BY id LIMIT 1''');
  final defaults = defaultDocument(
    key,
    TemplateInput(
      typeName: d['type_name'] as String,
      referenceNo: d['reference_no'] as String,
      residentName: d['resident_name'] as String,
      purpose: d['purpose'] as String,
      purok: d['purok'] as String?,
      addressLine: d['address_line'] as String?,
      birthDate: d['birth_date'] as DateTime?,
      mobileNumber: d['mobile_number'] as String?,
      punongBarangay: pb?['full_name'] as String?,
    ),
  );
  final content = saved == null
      ? defaults
      : {
          // Fields added to a template later still get their default.
          ...defaults,
          for (final e in (saved['content'] as Map).entries) e.key.toString(): '${e.value}',
        };
  return {
    'request': requestJson(d, admin: true),
    'templateKey': key,
    'templateName': templateKeys[key],
    'content': content,
    'defaultContent': defaults,
    'customized': saved != null,
    'updatedAt': saved?['updated_at'],
    'updatedBy': saved?['editor'],
    'editable': _documentEditable(d),
  };
}
