import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

/// An error that is safe to show to the client.
class ApiError implements Exception {
  ApiError(this.status, this.message, {this.fields});

  final int status;
  final String message;

  /// Field name -> validation message, for form errors (HTTP 422).
  final Map<String, String>? fields;

  factory ApiError.badRequest(String m) => ApiError(400, m);
  factory ApiError.unauthorized([String m = 'Please sign in again.']) =>
      ApiError(401, m);
  factory ApiError.forbidden(
          [String m = 'You do not have permission to do this.']) =>
      ApiError(403, m);
  factory ApiError.notFound([String m = 'Record not found.']) =>
      ApiError(404, m);
  factory ApiError.conflict(String m) => ApiError(409, m);

  @override
  String toString() => 'ApiError($status, $message)';
}

/// Throws a 422 with every failing field when any check returns a message.
void validate(Map<String, String?> checks) {
  final errors = {
    for (final e in checks.entries)
      if (e.value != null) e.key: e.value!,
  };
  if (errors.isNotEmpty) {
    throw ApiError(422, 'Please correct the highlighted fields.',
        fields: errors);
  }
}

Response json(Object? body, {int status = 200}) => Response(status,
    body: jsonEncode(body, toEncodable: _encode),
    headers: {'content-type': 'application/json; charset=utf-8'});

Object? _encode(Object? v) {
  if (v is DateTime) return v.toUtc().toIso8601String();
  if (v is Duration) return v.inSeconds;
  return v.toString();
}

const _maxJsonBytes = 64 * 1024;

/// Reads a JSON object body. [maxBytes] is raised only for the few endpoints
/// that carry documents (templates and prepared pages).
Future<Map<String, dynamic>> readJson(Request r, {int maxBytes = _maxJsonBytes}) async {
  final len = r.contentLength;
  if (len != null && len > maxBytes) {
    throw ApiError(413, 'Request is too large.');
  }
  final text = await r.readAsString();
  if (text.length > maxBytes) throw ApiError(413, 'Request is too large.');
  if (text.isEmpty) return {};
  try {
    final v = jsonDecode(text);
    if (v is Map<String, dynamic>) return v;
  } on FormatException {
    // fall through
  }
  throw ApiError.badRequest('Invalid JSON body.');
}

/// Reads an optional trimmed string; rejects non-strings.
String? str(Map<String, dynamic> b, String key) {
  final v = b[key];
  if (v == null) return null;
  if (v is! String) throw ApiError.badRequest('$key must be text.');
  final t = v.trim();
  return t.isEmpty ? null : t;
}

int? intParam(String? v) => v == null ? null : int.tryParse(v);

/// `?page=1&pageSize=20` -> (limit, offset, page).
({int limit, int offset, int page}) paging(Request r, {int max = 100}) {
  final page = (intParam(r.url.queryParameters['page']) ?? 1).clamp(1, 100000);
  final size =
      (intParam(r.url.queryParameters['pageSize']) ?? 20).clamp(1, max);
  return (limit: size, offset: (page - 1) * size, page: page);
}

String? clientIp(Request r) {
  final info = r.context['shelf.io.connection_info'];
  return info is HttpConnectionInfo ? info.remoteAddress.address : null;
}
