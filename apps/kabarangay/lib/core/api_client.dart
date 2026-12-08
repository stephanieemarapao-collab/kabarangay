import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Error from the KaBarangay API, safe to show to the user.
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.fields = const {}});

  final String message;
  final int status;

  /// Field name -> message, for highlighting form fields.
  final Map<String, String> fields;

  @override
  String toString() => message;
}

/// Server address. Override with `--dart-define=API_URL=https://...`, or
/// `API_URL=same-origin` for the hosted website (served by the API itself).
/// Defaults: web -> localhost; Android emulator -> 10.0.2.2 (the PC).
String defaultApiUrl() {
  const fromEnv = String.fromEnvironment('API_URL');
  if (fromEnv == 'same-origin' && kIsWeb) return Uri.base.origin;
  if (fromEnv.isNotEmpty) return fromEnv;
  if (kIsWeb) return 'http://localhost:8080';
  return 'http://10.0.2.2:8080';
}

/// `web` or `app`, sent at sign-in so the server knows where it came from.
String get clientKind => kIsWeb ? 'web' : 'app';

/// Builds `?a=1&b=2`, skipping null/empty values.
String qs(Map<String, Object?> params) {
  final entries = params.entries
      .where((e) => e.value != null && e.value.toString().isNotEmpty)
      .map((e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}');
  return entries.isEmpty ? '' : '?${entries.join('&')}';
}

class ApiClient {
  ApiClient(this.baseUrl, {http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  final http.Client _http;
  String? token;

  /// Called when a signed-in request gets 401 (session expired or revoked).
  void Function()? onUnauthorized;

  /// Called when the server could not be reached (shows the offline alert).
  void Function()? onNetworkError;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(String path, [Map<String, Object?>? body]) =>
      _send('POST', path, body);

  Future<Map<String, dynamic>> patch(String path, Map<String, Object?> body) =>
      _send('PATCH', path, body);

  Future<Map<String, dynamic>> put(String path, Map<String, Object?> body) =>
      _send('PUT', path, body);

  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  /// Uploads raw bytes (e.g. a concern photo). The server checks the real type.
  Future<Map<String, dynamic>> postBytes(String path, List<int> bytes, String contentType) async {
    final req = http.Request('POST', Uri.parse('$baseUrl$path'))
      ..headers['content-type'] = contentType
      ..bodyBytes = bytes;
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    final http.Response res;
    try {
      res = await http.Response.fromStream(
          await _http.send(req).timeout(const Duration(seconds: 60)));
    } catch (_) {
      onNetworkError?.call();
      throw ApiException('Could not upload the photo. Check your internet connection.');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return _json(res);
    throw _error(res);
  }

  /// Downloads a protected file (e.g. a concern photo) with the session token.
  Future<Uint8List> getBytes(String path) async {
    final res = await _raw('GET', path);
    if (res.statusCode == 200) return res.bodyBytes;
    throw _error(res);
  }

  Future<http.Response> _raw(String method, String path,
      [Map<String, Object?>? body]) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['content-type'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);
    try {
      final res = await http.Response.fromStream(
          await _http.send(req).timeout(const Duration(seconds: 20)));
      if (res.statusCode == 401 && token != null && !path.startsWith('/api/auth/login')) {
        onUnauthorized?.call();
      }
      return res;
    } on TimeoutException {
      onNetworkError?.call();
      throw ApiException('The server took too long to respond. Please try again.');
    } catch (e) {
      if (e is ApiException) rethrow;
      onNetworkError?.call();
      throw ApiException(
          'Cannot reach the KaBarangay server. Check your internet connection.');
    }
  }

  Future<Map<String, dynamic>> _send(String method, String path,
      [Map<String, Object?>? body]) async {
    final res = await _raw(method, path, body);
    if (res.statusCode >= 200 && res.statusCode < 300) return _json(res);
    throw _error(res);
  }

  Map<String, dynamic> _json(http.Response res) {
    if (res.body.isEmpty) return {};
    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  ApiException _error(http.Response res) {
    final data = _json(res);
    return ApiException(
      data['error'] as String? ?? 'Something went wrong. Please try again.',
      status: res.statusCode,
      fields: {
        for (final e in ((data['fields'] as Map?) ?? {}).entries)
          e.key.toString(): e.value.toString(),
      },
    );
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(defaultApiUrl()));
