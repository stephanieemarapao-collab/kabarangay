import 'dart:convert';

import 'package:kabarangay_backend/kabarangay_backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  test('/health works without a database and reports simulated SMS', () async {
    final handler = buildHandler(AppConfig.load(), null);
    final res = await handler(Request('GET', Uri.parse('http://localhost/health')));
    expect(res.statusCode, 200);
    final body = jsonDecode(await res.readAsString()) as Map;
    expect(body['database'], 'unavailable');
    expect(body['smsSimulated'], isTrue);
  });
}
