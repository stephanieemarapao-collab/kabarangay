import 'dart:convert';

import 'package:postgres/postgres.dart' show Type, TypedValue;
import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';
import '../services.dart';
import 'document_templates.dart';
import 'documents_routes.dart' show maxDocumentBytes, templateFor;

/// Largest .docx accepted.
const maxDocxBytes = 10 * 1024 * 1024;

const _docxType = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

/// Document Template Management (officials only): /api/admin/document-templates
Router adminDocumentTemplateRoutes(Db db) => Router()
  // Every document type and the template it uses.
  ..get('/', (Request r) async {
    requireAdmin(r);
    final rows = await db.query('''
      SELECT t.id, t.name, t.is_active, t.requires_payment, t.fee_amount,
             x.source_name, x.source_size, x.source_file IS NOT NULL AS has_file,
             x.updated_at, u.full_name AS editor, x.document_type_id IS NOT NULL AS has_template
      FROM document_types t
      LEFT JOIN document_templates x ON x.document_type_id = t.id
      LEFT JOIN users u ON u.id = x.updated_by
      ORDER BY t.name''');
    return json({
      'items': [
        for (final t in rows)
          {
            'documentType': _type(t),
            'source': t['has_template'] != true
                ? 'builtin'
                : (t['has_file'] == true ? 'upload' : 'custom'),
            'fileName': t['source_name'],
            'fileSize': t['source_size'],
            'updatedAt': t['updated_at'],
            'updatedBy': t['editor'],
          }
      ],
    });
  })
  ..get('/<id|[0-9]+>', (Request r, String id) async {
    requireAdmin(r);
    final t = await _typeRow(db, int.parse(id));
    final meta = await db.one('''
      SELECT x.source_name, x.source_size, x.updated_at, u.full_name AS editor
      FROM document_templates x LEFT JOIN users u ON u.id = x.updated_by
      WHERE x.document_type_id = @id''', params: {'id': t['id']});
    final (html, source) = await templateFor(db, t['id'] as int, t['name'] as String);
    return json({
      'documentType': _type(t),
      'source': source,
      'html': html,
      'builtInHtml': builtInTemplateHtml(templateKeyFor(t['name'] as String), t['name'] as String),
      'fileName': meta?['source_name'],
      'fileSize': meta?['source_size'],
      'updatedAt': meta?['updated_at'],
      'updatedBy': meta?['editor'],
      'fields': [for (final f in templateFields) {'key': f.key, 'label': f.label}],
    });
  })
  // Save the template page; with `file` also store (replace) the uploaded .docx.
  ..put('/<id|[0-9]+>', (Request r, String id) async {
    final admin = requireAdmin(r);
    final b = await readJson(r, maxBytes: maxDocumentBytes + maxDocxBytes * 2);
    final t = await _typeRow(db, int.parse(id));
    final html = b['html'];
    if (html is! String || html.trim().isEmpty) {
      throw ApiError(422, 'Please correct the highlighted fields.',
          fields: {'html': 'The template is empty.'});
    }
    if (html.length > maxDocumentBytes) throw ApiError(413, 'The template is too large.');
    final clean = sanitizeDocumentHtml(html);

    String? fileName;
    List<int>? fileBytes;
    final file = b['file'];
    if (file != null) {
      if (file is! Map || file['name'] is! String || file['data'] is! String) {
        throw ApiError.badRequest('file must have a name and data.');
      }
      fileName = (file['name'] as String).split(RegExp(r'[\\/]')).last.trim();
      try {
        fileBytes = base64Decode(file['data'] as String);
      } on FormatException {
        throw ApiError.badRequest('The file could not be read.');
      }
      final problem = !fileName.toLowerCase().endsWith('.docx')
          ? 'Upload a Word document (.docx).'
          : fileBytes.length > maxDocxBytes
              ? 'The file must be 10 MB or smaller.'
              : !looksLikeDocx(fileBytes)
                  ? 'This file is not a valid Word (.docx) document.'
                  : null;
      if (problem != null) {
        throw ApiError(422, 'Please correct the highlighted fields.', fields: {'file': problem});
      }
      if (fileName.length > 200) fileName = fileName.substring(fileName.length - 200);
    }

    await db.tx((s) async {
      await db.query('''
        INSERT INTO document_templates(document_type_id, html, source_file, source_name, source_size, updated_by)
        VALUES (@id, @h, @f, @n, @z, @a)
        ON CONFLICT (document_type_id) DO UPDATE SET
          html = EXCLUDED.html,
          source_file = CASE WHEN @replace::boolean THEN EXCLUDED.source_file ELSE document_templates.source_file END,
          source_name = CASE WHEN @replace::boolean THEN EXCLUDED.source_name ELSE document_templates.source_name END,
          source_size = CASE WHEN @replace::boolean THEN EXCLUDED.source_size ELSE document_templates.source_size END,
          updated_by = EXCLUDED.updated_by, updated_at = now()''',
          params: {
            'id': t['id'],
            'h': clean,
            'f': fileBytes == null ? null : TypedValue(Type.byteArray, fileBytes),
            'n': fileName,
            'z': fileBytes?.length,
            'a': admin.id,
            'replace': fileBytes != null,
          },
          session: s);
      await audit(db,
          actorId: admin.id,
          action: fileBytes != null ? 'document_template_uploaded' : 'document_template_edited',
          entityType: 'document_type',
          entityId: t['id'] as int,
          details: {'name': t['name'], 'file': ?fileName},
          ip: clientIp(r),
          session: s);
    });
    return json({'ok': true});
  })
  // The original uploaded .docx (used to restore its formatting).
  ..get('/<id|[0-9]+>/file', (Request r, String id) async {
    requireAdmin(r);
    final f = await db.one('''
      SELECT source_file, source_name FROM document_templates
      WHERE document_type_id = @id AND source_file IS NOT NULL''', params: {'id': int.parse(id)});
    if (f == null) throw ApiError.notFound('No uploaded file for this template.');
    final name = (f['source_name'] as String? ?? 'template.docx').replaceAll('"', '');
    return Response.ok(f['source_file'] as List<int>, headers: {
      'content-type': _docxType,
      'content-disposition': 'attachment; filename="$name"',
      'cache-control': 'no-store',
    });
  })
  // Delete the uploaded/customized template: the type goes back to its built-in format.
  ..delete('/<id|[0-9]+>', (Request r, String id) async {
    final admin = requireAdmin(r);
    final t = await _typeRow(db, int.parse(id));
    final gone = await db.one(
        'DELETE FROM document_templates WHERE document_type_id = @id RETURNING source_name',
        params: {'id': t['id']});
    if (gone == null) throw ApiError.notFound('This document type has no saved template.');
    await audit(db,
        actorId: admin.id,
        action: 'document_template_deleted',
        entityType: 'document_type',
        entityId: t['id'] as int,
        details: {'name': t['name'], 'file': ?gone['source_name']},
        ip: clientIp(r));
    return json({'ok': true});
  });

Map<String, Object?> _type(Row t) => {
      'id': t['id'],
      'name': t['name'],
      'isActive': t['is_active'],
      'requiresPayment': t['requires_payment'] == true,
      'feeAmount': feeAmountOf(t['fee_amount']),
    };

Future<Row> _typeRow(Db db, int id) async {
  final t = await db.one(
      'SELECT id, name, is_active, requires_payment, fee_amount FROM document_types WHERE id = @id',
      params: {'id': id});
  if (t == null) throw ApiError.notFound('Document type not found.');
  return t;
}
