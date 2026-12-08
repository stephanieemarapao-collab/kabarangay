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
      'feeAmount': feeAmountOf(r['fee_amount']),
      'isActive': r['is_active'],
      // Admin list only: the type's template (see templates_routes.dart).
      if (r.containsKey('template_file')) ...{
        'templateSource': r['has_template'] != true
            ? 'builtin'
            : r['has_file'] == true
                ? 'upload'
                : 'custom',
        'templateFile': r['template_file'],
      },
    };

Map<String, Object?> requestJson(Row r, {bool admin = false}) => {
      'id': r['id'],
      'referenceNo': r['reference_no'],
      'documentType': {
        'id': r['document_type_id'],
        'name': r['type_name'],
        'requiresPayment': r['requires_payment'] == true,
        'feeAmount': feeAmountOf(r['fee_amount']),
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
  SELECT d.*, t.name AS type_name, t.requires_payment, t.fee_amount,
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
  });

const readyForPickupMessage =
    'Your requested document is ready for pickup. Please visit the Barangay Office to claim your document.';

Map<String, Object?>? _pickup(Row d) =>
    d['status'] == DocumentRequestStatus.readyForPickup.code
        ? {
            'message': readyForPickupMessage,
            'instructions': 'Bring a valid ID and your reference number ${d['reference_no']}. '
                '${feeNoteFor(requiresPayment: d['requires_payment'] == true, amount: d['fee_amount'])} '
                'Documents are not issued electronically.',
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
  // The prepared document for one request: generated from its type's
  // template until an official saves an edited copy.
  ..get('/<ref>/document', (Request r, String ref) async {
    requireAdmin(r);
    final d = await _requestForDocument(db, ref);
    return json(await _documentJson(db, d));
  })
  ..put('/<ref>/document', (Request r, String ref) async {
    final admin = requireAdmin(r);
    final b = await readJson(r, maxBytes: maxDocumentBytes);
    final html = _documentHtml(b['html']);
    final d = await _requestForDocument(db, ref);
    _ensureDocumentEditable(d);
    await db.tx((s) async {
      await db.query('''
        INSERT INTO document_request_documents(document_request_id, template_key, html, updated_by)
        VALUES (@id, @k, @h, @a)
        ON CONFLICT (document_request_id) DO UPDATE
          SET html = EXCLUDED.html, content = NULL, updated_by = EXCLUDED.updated_by,
              updated_at = now()''',
          params: {
            'id': d['id'],
            'k': templateKeyFor(d['type_name'] as String),
            'h': html,
            'a': admin.id
          },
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
              ? '$readyForPickupMessage (${d['type_name']}, ${d['reference_no']})'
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
    final rows = await db.query('''
      SELECT t.*, (dt.document_type_id IS NOT NULL) AS has_template,
             dt.source_file IS NOT NULL AS has_file, dt.source_name AS template_file
      FROM document_types t LEFT JOIN document_templates dt ON dt.document_type_id = t.id
      ORDER BY t.name''');
    return json({'items': rows.map(docTypeJson).toList()});
  })
  ..post('/', (Request r) async {
    final admin = requireAdmin(r);
    final b = await readJson(r);
    final name = str(b, 'name');
    final paid = b['requiresPayment'] == true;
    final fee = _feeFrom(b, paid);
    validate({'name': Validators.lengthBetween(name, 3, 100, 'Name')});
    final dup = await db.one('SELECT 1 FROM document_types WHERE lower(name) = lower(@n)',
        params: {'n': name});
    if (dup != null) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'name': 'A document with this name already exists.'});
    }
    final row = await db.one('''
      INSERT INTO document_types(name, description, requirements, fee_note, requires_payment, fee_amount)
      VALUES (@n, @d, @r, @f, @p, @fee::numeric) RETURNING *''', params: {
      'n': name,
      'd': str(b, 'description'),
      'r': str(b, 'requirements'),
      'f': str(b, 'feeNote'),
      'p': paid,
      'fee': fee?.toString(),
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
    final current = await db.one('SELECT requires_payment, fee_amount FROM document_types WHERE id = @id',
        params: {'id': int.parse(id)});
    if (current == null) throw ApiError.notFound();
    final paid = b['requiresPayment'] is bool ? b['requiresPayment'] as bool : current['requires_payment'] == true;
    final fee = b.containsKey('feeAmount') ? _feeFrom(b, paid) : (paid ? feeAmountOf(current['fee_amount']) : null);
    final row = await db.one('''
      UPDATE document_types SET name = @n, description = @d, requirements = @r,
        fee_note = @f, is_active = @a,
        requires_payment = @p, fee_amount = @fee::numeric, updated_at = now()
      WHERE id = @id RETURNING *''', params: {
      'n': name,
      'd': str(b, 'description'),
      'r': str(b, 'requirements'),
      'f': str(b, 'feeNote'),
      'a': b['isActive'] is bool ? b['isActive'] : true,
      'p': paid,
      'fee': fee?.toString(),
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
          'feeAmount': feeAmountOf(row['fee_amount']),
        },
        ip: clientIp(r));
    return json({'item': docTypeJson(row)});
  });

/// The fee sent with a document type: a number or text such as "50.00".
/// Free documents have no fee.
double? _feeFrom(Map<String, dynamic> b, bool requiresPayment) {
  final raw = b['feeAmount'];
  final text = raw == null ? '' : '$raw'.trim();
  if (!requiresPayment || text.isEmpty) return null;
  final fee = parseFeeAmount(text);
  if (fee == null) {
    throw ApiError(422, 'Please correct the highlighted fields.',
        fields: {'feeAmount': validateFeeAmount(text) ?? 'Enter a valid amount.'});
  }
  return fee;
}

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

/// Largest template or prepared page accepted (embedded pictures included).
const maxDocumentBytes = 20 * 1024 * 1024;

String _documentHtml(Object? v) {
  if (v is! String || v.trim().isEmpty) {
    throw ApiError(422, 'Please correct the highlighted fields.',
        fields: {'html': 'The document is empty.'});
  }
  return sanitizeDocumentHtml(v);
}

/// The template page for a document type: its saved template, or the
/// built-in format. Returns (html, source) where source is upload/custom/builtin.
Future<(String, String)> templateFor(Db db, int typeId, String typeName) async {
  final t = await db.one('''
    SELECT html, source_file IS NOT NULL AS has_file FROM document_templates
    WHERE document_type_id = @id''', params: {'id': typeId});
  if (t == null) return (builtInTemplateHtml(templateKeyFor(typeName), typeName), 'builtin');
  return (t['html'] as String, t['has_file'] == true ? 'upload' : 'custom');
}

Future<Map<String, Object?>> _documentJson(Db db, Row d) async {
  final saved = await db.one('''
    SELECT x.html, x.updated_at, u.full_name AS editor FROM document_request_documents x
    LEFT JOIN users u ON u.id = x.updated_by
    WHERE x.document_request_id = @id AND x.html IS NOT NULL''', params: {'id': d['id']});
  final officials = await db.query('''
    SELECT DISTINCT ON (role_code) role_code, full_name FROM users
    WHERE role_code IN ('punong_barangay', 'secretary') AND is_active
    ORDER BY role_code, id''');
  String? official(String role) =>
      officials.where((o) => o['role_code'] == role).firstOrNull?['full_name'] as String?;
  final (template, source) =
      await templateFor(db, d['document_type_id'] as int, d['type_name'] as String);
  final generated = fillTemplate(
    template,
    fieldValues(
      typeName: d['type_name'] as String,
      referenceNo: d['reference_no'] as String,
      residentName: d['resident_name'] as String,
      purpose: d['purpose'] as String,
      purok: d['purok'] as String?,
      addressLine: d['address_line'] as String?,
      birthDate: d['birth_date'] as DateTime?,
      mobileNumber: d['mobile_number'] as String?,
      requiresPayment: d['requires_payment'] == true,
      feeAmount: d['fee_amount'],
      punongBarangay: official('punong_barangay'),
      secretary: official('secretary'),
    ),
  );
  return {
    'request': requestJson(d, admin: true),
    'templateSource': source,
    'html': saved?['html'] ?? generated,
    'generatedHtml': generated,
    'customized': saved != null,
    'updatedAt': saved?['updated_at'],
    'updatedBy': saved?['editor'],
    'editable': _documentEditable(d),
  };
}
