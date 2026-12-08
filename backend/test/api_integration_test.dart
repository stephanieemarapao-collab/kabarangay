// End-to-end API tests against a real PostgreSQL test database.
// Needs TEST_DATABASE_URL in backend/.env (see docs/SETUP.md); skipped otherwise.
// WARNING: wipes all data in the TEST_DATABASE_URL database on every run.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kabarangay_backend/kabarangay_backend.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

late Handler handler;
late Pool<void> pool;

Future<(int, Map<String, dynamic>)> call(String method, String path,
    {Object? body, String? token, Uint8List? bytes}) async {
  final res = await handler(Request(method, Uri.parse('http://localhost$path'),
      body: bytes ?? (body == null ? null : jsonEncode(body)),
      headers: {
        if (token != null) 'authorization': 'Bearer $token',
        'content-type': bytes != null ? 'image/png' : 'application/json',
      }));
  final text = await res.readAsString();
  return (res.statusCode, text.isEmpty ? <String, dynamic>{} : jsonDecode(text) as Map<String, dynamic>);
}

/// Demo residents and their (fake) mobile numbers, which are their sign-in IDs.
const mobiles = {
  'alice': '0917 000 0001',
  'bob': '0917 000 0002',
  'lockme': '0917 000 0003',
  'carol': '0917 000 0004',
  'resetme': '0917 555 0005',
};

/// Records emails instead of sending them, so tests can read reset links.
class CapturingEmailSender implements EmailSender {
  final sent = <Email>[];
  @override
  bool get simulated => true;
  @override
  Future<void> send(Email email) async => sent.add(email);

  String lastToken() => RegExp(r'token=([A-Za-z0-9_\-]+)').firstMatch(sent.last.text)!.group(1)!;
}

Future<String> register(String name) async {
  final (s, b) = await call('POST', '/api/auth/register', body: {
    'password': 'Passw0rd123',
    'fullName': 'Demo Resident $name',
    'purok': 'Purok 1',
    'mobileNumber': mobiles[name],
  });
  expect(s, 201, reason: '$b');
  return b['token'] as String;
}

void main() async {
  final config = AppConfig.load();
  final testUrl = config.testDatabaseUrl;
  var available = testUrl != null;
  if (testUrl != null && testUrl == config.databaseUrl) {
    // Never wipe the real database by mistake.
    available = false;
    print('Skipping integration tests: TEST_DATABASE_URL must differ from DATABASE_URL.');
  }
  pool = openPoolFromUrl(
      available ? testUrl! : 'postgresql://none@127.0.0.1:1/none',
      maxConnections: 4);
  if (!available && testUrl == null) {
    print('Skipping integration tests: set TEST_DATABASE_URL in backend/.env '
        '(a separate database; it is wiped on every run).');
  } else if (available) {
    try {
      await pool.execute('SELECT 1');
    } catch (e) {
      available = false;
      print('Skipping integration tests: test database unavailable ($e)');
    }
  }

  late Directory uploads;
  late String admin, alice, bob;

  setUpAll(() async {
    if (!available) return;
    await pool.execute('DROP SCHEMA public CASCADE; CREATE SCHEMA public;',
        queryMode: QueryMode.simple);
    await runMigrations(pool);
    uploads = await Directory.systemTemp.createTemp('kb_uploads');
    handler = buildHandler(config, pool, uploads: uploads);
    await pool.execute(
        Sql.named('''INSERT INTO users(username, name_key, password_hash, role_code, full_name)
            VALUES ('kapitan', 'demo punong barangay', @p, 'punong_barangay', 'Demo Punong Barangay')'''),
        parameters: {'p': hashPassword('Kapitan2026x')});
    final (_, a) = await call('POST', '/api/auth/login',
        body: {'login': 'kapitan', 'password': 'Kapitan2026x', 'client': 'web'});
    admin = a['token'] as String;
    alice = await register('alice');
    bob = await register('bob');
  });

  tearDownAll(() async {
    if (available) await uploads.delete(recursive: true);
    await pool.close();
  });

  group('API', skip: available ? false : 'no test database', () {
    test('registration validation and duplicate mobile number', () async {
      final (s, b) = await call('POST', '/api/auth/register',
          body: {'password': 'short', 'purok': 'Purok 9'});
      expect(s, 422);
      expect((b['fields'] as Map).keys,
          containsAll(['password', 'fullName', 'purok', 'mobileNumber']));
      // Same number written differently is still the same number.
      final (s2, b2) = await call('POST', '/api/auth/register', body: {
        'password': 'Passw0rd123', 'fullName': 'Someone Else', 'purok': 'Purok 2',
        'mobileNumber': '+639170000001'
      });
      expect(s2, 422);
      expect(b2['fields']['mobileNumber'], contains('already registered'));
    });

    test('duplicate full name is refused, ignoring case, spaces and periods', () async {
      final (s, b) = await call('POST', '/api/auth/register', body: {
        'password': 'Passw0rd123', 'fullName': 'demo   resident ALICE.', 'purok': 'Purok 2',
        'mobileNumber': '09170009999'
      });
      expect(s, 422);
      expect(b['fields']['fullName'], contains('already registered'));
    });

    test('sign in with full name (any case/spacing) or mobile number', () async {
      for (final login in [
        'Demo Resident alice', 'demo resident ALICE', ' Demo  Resident. Alice ',
        '09170000001', '+639170000001'
      ]) {
        final (s, b) = await call('POST', '/api/auth/login',
            body: {'login': login, 'password': 'Passw0rd123', 'client': 'app'});
        expect(s, 200, reason: '$login: $b');
        expect(b['user']['fullName'], 'Demo Resident alice');
      }
    });

    test('auth guards', () async {
      expect((await call('GET', '/api/concerns')).$1, 401);
      expect((await call('GET', '/api/admin/stats', token: alice)).$1, 403);
      expect((await call('POST', '/api/concerns', token: admin, body: {})).$1, 403);
      // One sign-in for everyone, on web and app; role decides the screens,
      // and the server still blocks residents from every admin endpoint.
      final (s, w) = await call('POST', '/api/auth/login',
          body: {'login': 'Demo Resident alice', 'password': 'Passw0rd123', 'client': 'web'});
      expect(s, 200);
      expect(w['user']['role'], 'resident');
      expect((await call('GET', '/api/admin/concerns', token: w['token'] as String)).$1, 403);
      final (s2, a) = await call('POST', '/api/auth/login',
          body: {'login': 'KAPITAN', 'password': 'Kapitan2026x', 'client': 'app'});
      expect(s2, 200);
      expect(a['user']['role'], 'punong_barangay');
      final (me, b) = await call('GET', '/api/auth/me', token: alice);
      expect(me, 200);
      expect(b['user']['profile']['mobileNumber'], startsWith('+639'));
    });

    test('lockout after 5 failed logins', () async {
      await register('lockme');
      for (var i = 1; i <= 4; i++) {
        final (s, b) = await call('POST', '/api/auth/login',
            body: {'login': 'Demo Resident lockme', 'password': 'wrong', 'client': 'app'});
        expect(s, 401);
        expect(b['error'], contains('${5 - i} attempt(s) left'));
      }
      expect((await call('POST', '/api/auth/login',
              body: {'login': 'Demo Resident lockme', 'password': 'wrong', 'client': 'app'}))
          .$1, 423);
      expect((await call('POST', '/api/auth/login',
              body: {'login': 'Demo Resident lockme', 'password': 'Passw0rd123', 'client': 'app'}))
          .$1, 423, reason: 'still locked even with the right password');
    });

    test('concern lifecycle, privacy and history', () async {
      final (s, b) = await call('POST', '/api/concerns', token: alice, body: {
        'title': 'Clogged drainage near chapel',
        'category': 'water',
        'description': 'Sample concern for testing: drainage overflows when it rains.',
        'location': 'Purok 1, near the chapel',
      });
      expect(s, 201, reason: '$b');
      final ref = b['concern']['referenceNo'] as String;
      expect(ref, matches(RegExp(r'^CN-\d{4}-\d{6}$')));

      expect((await call('GET', '/api/concerns/$ref', token: bob)).$1, 404,
          reason: 'another resident cannot see it');
      expect(((await call('GET', '/api/concerns', token: bob)).$2['items'] as List), isEmpty);

      final (bad, _) = await call('PATCH', '/api/admin/concerns/$ref/status',
          token: admin, body: {'status': 'resolved'});
      expect(bad, 409, reason: 'submitted -> resolved skips review');
      final (rej, rb) = await call('PATCH', '/api/admin/concerns/$ref/status',
          token: admin, body: {'status': 'rejected'});
      expect(rej, 422, reason: 'rejection needs a reason: $rb');

      for (final st in ['under_review', 'in_progress', 'resolved']) {
        final (u, ub) = await call('PATCH', '/api/admin/concerns/$ref/status',
            token: admin, body: {'status': st, 'remarks': 'Demo update to $st'});
        expect(u, 200, reason: '$ub');
      }
      final (_, d) = await call('GET', '/api/concerns/$ref', token: alice);
      expect(d['concern']['status'], 'resolved');
      expect((d['concern']['history'] as List).map((h) => h['toStatus']),
          ['submitted', 'under_review', 'in_progress', 'resolved']);

      final (_, n) = await call('GET', '/api/notifications', token: alice);
      expect(n['unread'], greaterThanOrEqualTo(4));

      final (_, list) = await call('GET', '/api/admin/concerns?q=drainage', token: admin);
      expect(list['total'], 1);
      expect(list['items'][0]['resident']['fullName'], contains('alice'));
    });

    test('attachments: type sniffing, ownership', () async {
      final (_, b) = await call('POST', '/api/concerns', token: alice, body: {
        'title': 'Broken streetlight',
        'category': 'infrastructure',
        'description': 'Sample concern: streetlight has been off for a week.',
      });
      final ref = b['concern']['referenceNo'];
      final fakePng = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]);
      final (s, a) = await call('POST', '/api/concerns/$ref/attachments', token: alice, bytes: fakePng);
      expect(s, 201, reason: '$a');
      final (s2, _) = await call('POST', '/api/concerns/$ref/attachments',
          token: alice, bytes: Uint8List.fromList(utf8.encode('<script>alert(1)</script>')));
      expect(s2, 415);
      final url = a['attachment']['url'] as String;
      final ok = await handler(Request('GET', Uri.parse('http://localhost$url'),
          headers: {'authorization': 'Bearer $alice'}));
      expect(ok.statusCode, 200);
      expect(ok.headers['content-type'], 'image/png');
      expect((await call('GET', url, token: bob)).$1, 404);
      final asOfficial = await handler(Request('GET', Uri.parse('http://localhost$url'),
          headers: {'authorization': 'Bearer $admin'}));
      expect(asOfficial.statusCode, 200, reason: 'officials can open residents\' photos');
    });

    test('document request to claimed, with pickup instructions', () async {
      final (_, types) = await call('GET', '/api/document-types', token: alice);
      final typeId = (types['items'] as List).first['id'];
      final (s, b) = await call('POST', '/api/document-requests', token: alice,
          body: {'documentTypeId': typeId, 'purpose': 'Employment requirement (sample)'});
      expect(s, 201, reason: '$b');
      final ref = b['request']['referenceNo'] as String;
      expect(ref, startsWith('DR-'));
      expect((await call('GET', '/api/document-requests/$ref', token: bob)).$1, 404);

      for (final st in ['under_review', 'processing', 'printing', 'ready_for_pickup']) {
        expect((await call('PATCH', '/api/admin/document-requests/$ref/status',
                token: admin, body: {'status': st})).$1, 200);
      }
      final (_, d) = await call('GET', '/api/document-requests/$ref', token: alice);
      expect(d['request']['status'], 'ready_for_pickup');
      expect(d['request']['statusExplanation'],
          'Your requested document is ready for pickup. Please visit the Barangay Office to claim your document.');
      expect(d['request']['pickup']['message'], contains('ready for pickup'));
      expect(d['request'].containsKey('html'), isFalse);
      final (_, notes) = await call('GET', '/api/notifications', token: alice);
      expect(jsonEncode(notes), contains('Please visit the Barangay Office to claim your document.'));
      // Residents cannot open the prepared document.
      expect((await call('GET', '/api/admin/document-requests/$ref/document', token: alice)).$1, 403);
      // Residents can only follow their request; they cannot change its status.
      expect((await call('POST', '/api/document-requests/$ref/cancel', token: alice)).$1, 404);
      expect((await call('PATCH', '/api/admin/document-requests/$ref/status',
              token: admin, body: {'status': 'claimed'})).$1, 200);

      final (_, b2) = await call('POST', '/api/document-requests', token: bob,
          body: {'documentTypeId': typeId, 'purpose': 'Scholarship (sample)'});
      final ref2 = b2['request']['referenceNo'];
      expect((await call('POST', '/api/document-requests/$ref2/cancel', token: bob)).$1, 404);
      // Printing sits between Processing and Ready for Pickup.
      expect((await call('PATCH', '/api/admin/document-requests/$ref2/status',
              token: admin, body: {'status': 'printing'})).$1, 409);
    });

    test('announcements: drafts hidden until published', () async {
      final (s, b) = await call('POST', '/api/admin/announcements', token: admin, body: {
        'title': 'Purok meeting (demo)',
        'body': 'Demonstration announcement: purok meeting on Saturday at 3 PM.',
        'category': 'meeting',
        'sendSms': true,
        'smsText': 'KaBarangay: Purok meeting Sat 3PM at the covered court.',
      });
      expect(s, 201, reason: '$b');
      final id = b['announcement']['id'];
      expect((await call('GET', '/api/announcements/$id', token: alice)).$1, 404);
      expect((await call('POST', '/api/admin/announcements/$id/publish', token: admin)).$1, 200);
      expect((await call('POST', '/api/admin/announcements/$id/publish', token: admin)).$1, 409);
      expect((await call('GET', '/api/announcements/$id', token: alice)).$1, 200);
      expect((await call('POST', '/api/admin/announcements', token: alice, body: {})).$1, 403);
      await call('POST', '/api/admin/announcements/$id/archive', token: admin);
      expect((await call('GET', '/api/announcements/$id', token: alice)).$1, 404);
    });

    test('officials see who read an announcement and who has not', () async {
      final (_, b) = await call('POST', '/api/admin/announcements', token: admin, body: {
        'title': 'Blood donation drive (demo)',
        'body': 'Demonstration announcement: blood donation drive at the health center.',
        'category': 'health',
      });
      final id = b['announcement']['id'];
      await call('POST', '/api/admin/announcements/$id/publish', token: admin);

      // Alice has not opened it yet.
      final (_, list) = await call('GET', '/api/announcements', token: alice);
      final item = (list['items'] as List).firstWhere((a) => a['id'] == id);
      expect(item['read'], isFalse);
      expect(list['unread'], greaterThanOrEqualTo(1));

      // Opening it marks it read; opening again keeps the first time.
      final (_, d1) = await call('GET', '/api/announcements/$id', token: alice);
      final (_, d2) = await call('GET', '/api/announcements/$id', token: alice);
      expect(d1['announcement']['read'], isTrue);
      expect(d2['announcement']['readAt'], d1['announcement']['readAt']);
      // An official opening it is not counted as a resident read.
      await call('GET', '/api/announcements/$id', token: admin);

      final (s, r) = await call('GET', '/api/admin/announcements/$id/readers', token: admin);
      expect(s, 200);
      expect(r['readCount'], 1);
      expect(r['unreadCount'], greaterThanOrEqualTo(1));
      final (_, readOnly) = await call(
          'GET', '/api/admin/announcements/$id/readers?status=read', token: admin);
      expect((readOnly['items'] as List).map((x) => x['fullName']), ['Demo Resident alice']);
      final (_, notRead) = await call(
          'GET', '/api/admin/announcements/$id/readers?status=unread', token: admin);
      expect((notRead['items'] as List).every((x) => x['read'] == false), isTrue);
      expect((notRead['items'] as List).first['purok'], isNotNull);

      final (_, a) = await call('GET', '/api/admin/announcements/$id', token: admin);
      expect(a['announcement']['readCount'], 1);
      expect((await call('GET', '/api/admin/announcements/$id/readers', token: alice)).$1, 403);
    });

    test('dashboard stats come from the database', () async {
      final (s, b) = await call('GET', '/api/admin/stats', token: admin);
      expect(s, 200);
      final t = b['totals'];
      final real = await pool.execute("SELECT count(*) FROM users WHERE role_code = 'resident'");
      expect(t['residents'], real.first[0]);
      expect(t['concerns'], 2);
      expect(b['concernsByStatus']['resolved'], 1);
      final (_, logs) = await call('GET', '/api/admin/activity-logs', token: admin);
      expect((logs['items'] as List).map((l) => l['action']),
          containsAll(['concern_status_changed', 'login_success', 'announcement_published']));
    });

    test('templates: upload, edit, fill, per-request edits, delete', () async {
      final (_, types) = await call('GET', '/api/admin/document-types', token: admin);
      final byName = {for (final t in types['items'] as List) t['name']: t};
      expect(byName['Barangay Clearance']['requiresPayment'], isTrue);
      expect(byName['Certificate of Indigency']['requiresPayment'], isFalse);
      final clearance = byName['Barangay Clearance']['id'];
      final indigency = byName['Certificate of Indigency']['id'];

      // Every type starts with its built-in format.
      final (_, list) = await call('GET', '/api/admin/document-templates', token: admin);
      expect((list['items'] as List).every((t) => t['source'] == 'builtin'), isTrue);
      final (_, t1) = await call('GET', '/api/admin/document-templates/$clearance', token: admin);
      expect(t1['html'], contains('data-kb-field="residentNameUpper"'));
      expect((t1['fields'] as List).map((f) => f['key']), contains('purpose'));

      Future<String> request(String token, int typeId, String purpose) async {
        final (s, b) = await call('POST', '/api/document-requests', token: token,
            body: {'documentTypeId': typeId, 'purpose': purpose});
        expect(s, 201, reason: '$b');
        return b['request']['referenceNo'] as String;
      }

      final r1 = await request(alice, clearance, 'Employment (sample)');
      final r2 = await request(bob, clearance, 'Bank account (sample)');
      final r3 = await request(alice, indigency, 'Medical assistance (sample)');

      // Generated from the built-in template with the real data.
      final (s1, d1) = await call('GET', '/api/admin/document-requests/$r1/document', token: admin);
      expect(s1, 200, reason: '$d1');
      expect(d1['templateSource'], 'builtin');
      expect(d1['customized'], isFalse);
      expect(d1['html'], allOf(contains('DEMO RESIDENT ALICE'), contains('Employment (sample)'),
          contains('DEMO PUNONG BARANGAY'), contains('BARANGAY CLEARANCE'), isNot(contains('kb-field'))));
      final (_, d3) = await call('GET', '/api/admin/document-requests/$r3/document', token: admin);
      expect(d3['html'], contains('CERTIFICATE OF INDIGENCY'));

      // Upload a Word template (with the HTML the editor made from it).
      final fakeDocx = [0x50, 0x4B, 3, 4, ...List.filled(40, 0), ...utf8.encode('word/document.xml')];
      final uploaded = '<style>.x{color:red}</style><section><h1>CLEARANCE FROM WORD</h1>'
          '<p>Name: <span class="kb-field" data-kb-field="residentName" contenteditable="false">Resident Name</span>'
          ' Purpose: {{ Purpose }}</p><script>alert(1)</script><img src="x" onerror="alert(2)"></section>';
      var (s2, b2) = await call('PUT', '/api/admin/document-templates/$clearance', token: admin, body: {
        'html': uploaded,
        'file': {'name': 'clearance.docx', 'data': base64Encode(fakeDocx)},
      });
      expect(s2, 200, reason: '$b2');
      final (_, t2) = await call('GET', '/api/admin/document-templates/$clearance', token: admin);
      expect(t2['source'], 'upload');
      expect(t2['fileName'], 'clearance.docx');
      expect(t2['html'], allOf(contains('CLEARANCE FROM WORD'), isNot(contains('<script')),
          isNot(contains('onerror'))));
      final file = await handler(Request('GET',
          Uri.parse('http://localhost/api/admin/document-templates/$clearance/file'),
          headers: {'authorization': 'Bearer $admin'}));
      expect(file.statusCode, 200);
      expect((await file.read().expand((b) => b).toList()).length, fakeDocx.length);

      // Not a Word file: refused.
      (s2, b2) = await call('PUT', '/api/admin/document-templates/$indigency', token: admin, body: {
        'html': '<p>x</p>',
        'file': {'name': 'virus.docx', 'data': base64Encode(utf8.encode('MZ not a zip'))},
      });
      expect(s2, 422);
      expect(jsonEncode(b2), contains('not a valid Word'));

      // New documents use the uploaded template, filled in.
      final (_, d2) = await call('GET', '/api/admin/document-requests/$r2/document', token: admin);
      expect(d2['templateSource'], 'upload');
      expect(d2['html'], allOf(contains('Name: Demo Resident bob'), contains('Purpose: Bank account (sample)')));

      // Edit and save one request's document; others and the template are untouched.
      final (s4, b4) = await call('PUT', '/api/admin/document-requests/$r2/document',
          token: admin, body: {'html': '${d2['html']}<p>EDITED FOR BOB</p>'});
      expect(s4, 200, reason: '$b4');
      expect(b4['customized'], isTrue);
      final (_, again) = await call('GET', '/api/admin/document-requests/$r2/document', token: admin);
      expect(again['html'], contains('EDITED FOR BOB'));
      expect(again['generatedHtml'], isNot(contains('EDITED FOR BOB')));
      final (_, other) = await call('GET', '/api/admin/document-requests/$r1/document', token: admin);
      expect(other['html'], isNot(contains('EDITED FOR BOB')));
      final (_, t3) = await call('GET', '/api/admin/document-templates/$clearance', token: admin);
      expect(t3['html'], isNot(contains('EDITED FOR BOB')));

      // Printing is logged.
      expect((await call('POST', '/api/admin/document-requests/$r2/document/printed', token: admin)).$1, 200);
      final (_, logs) = await call('GET', '/api/admin/activity-logs', token: admin);
      expect(jsonEncode(logs), allOf(contains('document_printed'), contains('document_template_uploaded')));

      // Residents have no access to templates or prepared documents.
      for (final (m, path) in [
        ('GET', '/api/admin/document-templates'),
        ('GET', '/api/admin/document-templates/$clearance'),
        ('PUT', '/api/admin/document-templates/$clearance'),
        ('DELETE', '/api/admin/document-templates/$clearance'),
        ('GET', '/api/admin/document-templates/$clearance/file'),
        ('GET', '/api/admin/document-requests/$r1/document'),
        ('PUT', '/api/admin/document-requests/$r1/document'),
      ]) {
        expect((await call(m, path, token: alice, body: {})).$1, 403, reason: '$m $path');
      }

      // Rejected requests are locked.
      await call('PATCH', '/api/admin/document-requests/$r3/status',
          token: admin, body: {'status': 'rejected', 'remarks': 'Sample rejection'});
      expect((await call('PUT', '/api/admin/document-requests/$r3/document',
          token: admin, body: {'html': '<p>x</p>'})).$1, 409);

      // Delete the template: back to the built-in format.
      expect((await call('DELETE', '/api/admin/document-templates/$clearance', token: admin)).$1, 200);
      final (_, t4) = await call('GET', '/api/admin/document-templates/$clearance', token: admin);
      expect(t4['source'], 'builtin');
      expect((await call('DELETE', '/api/admin/document-templates/$clearance', token: admin)).$1, 404);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('document fees: set by officials, shown to residents as a note', () async {
      // Invalid amounts are refused with a field message.
      final (bad, badBody) = await call('POST', '/api/admin/document-types', token: admin,
          body: {'name': 'Business Clearance', 'requiresPayment': true, 'feeAmount': 'abc'});
      expect(bad, 422);
      expect(badBody['fields']['feeAmount'], isNotNull);
      expect((await call('POST', '/api/admin/document-types', token: admin,
              body: {'name': 'Business Clearance', 'requiresPayment': true, 'feeAmount': 0})).$1, 422);

      final (s, b) = await call('POST', '/api/admin/document-types', token: admin, body: {
        'name': 'Business Clearance',
        'description': 'For a small business permit (sample).',
        'requiresPayment': true,
        'feeAmount': '75.50',
      });
      expect(s, 201, reason: '$b');
      final id = b['item']['id'];
      expect(b['item']['feeAmount'], 75.5);

      // A free document has no fee, even if one is sent.
      final (_, free) = await call('POST', '/api/admin/document-types', token: admin,
          body: {'name': 'Certificate of Good Moral', 'requiresPayment': false, 'feeAmount': 30});
      expect(free['item']['feeAmount'], isNull);

      // Editing without a fee keeps it; the admin list shows the template in use.
      final (_, e) = await call('PATCH', '/api/admin/document-types/$id', token: admin,
          body: {'name': 'Business Clearance', 'description': 'Edited (sample)'});
      expect(e['item']['feeAmount'], 75.5);
      expect(e['item']['requiresPayment'], isTrue);
      final (_, list) = await call('GET', '/api/admin/document-types', token: admin);
      final row = (list['items'] as List).firstWhere((t) => t['id'] == id);
      expect(row['templateSource'], 'builtin');

      // Residents see the amount, on the document list and on their request.
      final (_, types) = await call('GET', '/api/document-types', token: alice);
      final t = (types['items'] as List).firstWhere((t) => t['id'] == id);
      expect(t['feeAmount'], 75.5);
      expect(t.containsKey('templateSource'), isFalse);
      final (_, r) = await call('POST', '/api/document-requests', token: alice,
          body: {'documentTypeId': id, 'purpose': 'Store permit (sample)'});
      final ref = r['request']['referenceNo'];
      expect(r['request']['documentType']['feeAmount'], 75.5);

      // The fee can be put in the template, and is in the pickup notice.
      expect((await call('PUT', '/api/admin/document-templates/$id', token: admin, body: {
        'html': '<p>Fee: <span class="kb-field" data-kb-field="feeAmount" contenteditable="false">Fee Amount</span></p>',
      })).$1, 200);
      final (_, doc) = await call('GET', '/api/admin/document-requests/$ref/document', token: admin);
      expect(doc['html'], contains('Fee: ₱75.50'));
      for (final st in ['processing', 'ready_for_pickup']) {
        await call('PATCH', '/api/admin/document-requests/$ref/status', token: admin, body: {'status': st});
      }
      final (_, d) = await call('GET', '/api/document-requests/$ref', token: alice);
      expect(d['request']['pickup']['instructions'], contains('Fee: ₱75.50, paid at the Barangay Office'));

      // Turning payment off clears the fee.
      final (_, off) = await call('PATCH', '/api/admin/document-types/$id', token: admin,
          body: {'name': 'Business Clearance', 'requiresPayment': false, 'isActive': false});
      expect(off['item']['feeAmount'], isNull);
      // Residents cannot set fees.
      expect((await call('PATCH', '/api/admin/document-types/$id', token: alice,
              body: {'name': 'Business Clearance', 'feeAmount': 1})).$1, 403);
    });

    test('forgot password: emailed link, once, expires, never says if the email exists', () async {
      final normal = handler;
      final mails = CapturingEmailSender();
      handler = buildHandler(config, pool, uploads: uploads, email: mails);
      try {
        const path = '/api/auth/password-reset';
        const email = 'resetme@example.com';
        // Email is optional at registration, validated, and unique (any letter case).
        final (bad, badBody) = await call('POST', '/api/auth/register', body: {
          'password': 'Passw0rd123', 'fullName': 'Demo Resident bademail', 'purok': 'Purok 1',
          'mobileNumber': '0917 555 0006', 'email': 'not-an-email'});
        expect(bad, 422);
        expect(badBody['fields']['email'], isNotNull);
        final (rs, rb) = await call('POST', '/api/auth/register', body: {
          'password': 'Passw0rd123', 'fullName': 'Demo Resident resetme', 'purok': 'Purok 1',
          'mobileNumber': mobiles['resetme'], 'email': ' ResetMe@Example.com '});
        expect(rs, 201, reason: '$rb');
        expect(rb['user']['email'], email);
        final resident = rb['token'] as String;
        final (dup, dupBody) = await call('POST', '/api/auth/register', body: {
          'password': 'Passw0rd123', 'fullName': 'Demo Resident dupemail', 'purok': 'Purok 1',
          'mobileNumber': '0917 555 0007', 'email': 'RESETME@example.com'});
        expect(dup, 422);
        expect(dupBody['fields']['email'], contains('already used'));
        expect((await call('PATCH', '/api/auth/me/email', token: bob, body: {'email': email})).$1, 422);

        // The same answer for registered and unknown addresses; the link is only in the email.
        final (s1, known) = await call('POST', '$path/request', body: {'email': 'RESETME@example.com'});
        final (s2, unknown) = await call('POST', '$path/request', body: {'email': 'nobody@example.com'});
        expect(s1, 200);
        expect(s2, 200);
        expect(unknown, known);
        expect(mails.sent.length, 1);
        expect(mails.sent.single.to, email);
        final token = mails.lastToken();
        expect(jsonEncode(known), isNot(contains(token)));
        expect(mails.sent.single.text, isNot(contains('Passw0rd123')));
        expect((await call('POST', '$path/request', body: {'email': 'nope'})).$1, 422);

        // A second request within a minute sends nothing but answers the same.
        expect((await call('POST', '$path/request', body: {'email': email})).$2, known);
        expect(mails.sent.length, 1);

        // Link check; weak or bad input is refused.
        expect((await call('POST', '$path/check', body: {'token': token})).$2['valid'], true);
        expect((await call('POST', '$path/check', body: {'token': 'x' * 43})).$2['valid'], false);
        final (weak, weakBody) = await call('POST', '$path/confirm', body: {'token': token, 'newPassword': 'short'});
        expect(weak, 422);
        expect(weakBody['fields']['newPassword'], isNotNull);
        expect((await call('POST', '$path/confirm', body: {'token': 'x' * 43, 'newPassword': 'Reset2026pass'})).$1, 410);

        // The link changes the password and signs out every device.
        final (ok, okBody) = await call('POST', '$path/confirm', body: {'token': token, 'newPassword': 'Reset2026pass'});
        expect(ok, 200, reason: '$okBody');
        expect(jsonEncode(okBody), isNot(contains('Reset2026pass')));
        expect((await call('GET', '/api/auth/me', token: resident)).$1, 401);
        expect((await call('POST', '/api/auth/login',
                body: {'login': 'Demo Resident resetme', 'password': 'Passw0rd123', 'client': 'app'})).$1, 401);
        final (li, lb) = await call('POST', '/api/auth/login',
            body: {'login': 'Demo Resident resetme', 'password': 'Reset2026pass', 'client': 'app'});
        expect(li, 200, reason: '$lb');
        final signedIn = lb['token'] as String;
        final row = await pool.execute(Sql.named("SELECT password_hash FROM users WHERE email = '$email'"));
        expect(row.single[0], isNot(contains('Reset2026pass')), reason: 'stored hashed');

        // The link works only once.
        expect((await call('POST', '$path/check', body: {'token': token})).$2['valid'], false);
        expect((await call('POST', '$path/confirm', body: {'token': token, 'newPassword': 'Another2026x'})).$1, 410);

        // An expired link is refused.
        Future<String> freshLink() async {
          await pool.execute(Sql.named("UPDATE password_resets SET created_at = created_at - interval '2 minutes'"));
          await call('POST', '$path/request', body: {'email': email});
          return mails.lastToken();
        }
        final t2 = await freshLink();
        expect(mails.sent.length, 2);
        await pool.execute(Sql.named("UPDATE password_resets SET expires_at = now() - interval '1 second'"));
        expect((await call('POST', '$path/confirm', body: {'token': t2, 'newPassword': 'Another2026x'})).$1, 410);

        // A newer link replaces the older one.
        final t3 = await freshLink();
        final t4 = await freshLink();
        expect((await call('POST', '$path/check', body: {'token': t3})).$2['valid'], false);
        expect((await call('POST', '$path/check', body: {'token': t4})).$2['valid'], true);

        // Changing the account's email cancels links sent to the old one.
        final (ch, chBody) = await call('PATCH', '/api/auth/me/email', token: signedIn, body: {'email': 'new@example.com'});
        expect(ch, 200, reason: '$chBody');
        expect(chBody['user']['email'], 'new@example.com');
        expect((await call('POST', '$path/confirm', body: {'token': t4, 'newPassword': 'Another2026x'})).$1, 410);
        // Removing it is allowed; then nothing is sent.
        expect((await call('PATCH', '/api/auth/me/email', token: signedIn, body: {'email': ''})).$2['user']['email'],
            isNull);
        final before = mails.sent.length;
        await pool.execute(Sql.named("UPDATE password_resets SET created_at = created_at - interval '2 minutes'"));
        await call('POST', '$path/request', body: {'email': 'new@example.com'});
        expect(mails.sent.length, before);

        // Officials can add an email and use the same flow.
        final (oe, oeBody) = await call('PATCH', '/api/auth/me/email', token: admin, body: {'email': 'captain@example.com'});
        expect(oe, 200, reason: '$oeBody');
        await call('POST', '$path/request', body: {'email': 'captain@example.com'});
        expect(mails.sent.last.to, 'captain@example.com');
        await call('PATCH', '/api/auth/me/email', token: admin, body: {'email': ''});
      } finally {
        handler = normal;
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('password reset by official, then forced change', () async {
      final (_, list) = await call('GET', '/api/admin/residents?q=bob', token: admin);
      final id = list['items'][0]['id'];
      final (_, r) = await call('POST', '/api/admin/residents/$id/reset-password', token: admin);
      final temp = r['temporaryPassword'] as String;
      expect((await call('GET', '/api/concerns', token: bob)).$1, 401,
          reason: 'old sessions revoked');
      final (_, l) = await call('POST', '/api/auth/login',
          body: {'login': 'Demo Resident bob', 'password': temp, 'client': 'app'});
      final t = l['token'] as String;
      expect(l['user']['mustChangePassword'], isTrue);
      expect((await call('GET', '/api/concerns', token: t)).$1, 403);
      expect((await call('POST', '/api/auth/change-password', token: t,
              body: {'currentPassword': temp, 'newPassword': 'NewPassw0rd9'})).$1, 200);
      expect((await call('GET', '/api/concerns', token: t)).$1, 200);
    });

    test('Punong Barangay adds a secretary with username and password', () async {
      final (s, b) = await call('POST', '/api/admin/officials', token: admin, body: {
        'fullName': 'Demo Secretary', 'username': 'secretary',
        'password': 'Secret2026x', 'role': 'secretary'
      });
      expect(s, 201, reason: '$b');
      final (s2, l) = await call('POST', '/api/auth/login',
          body: {'login': 'secretary', 'password': 'Secret2026x', 'client': 'web'});
      expect(s2, 200);
      expect(l['user']['role'], 'secretary');
      expect(l['user']['mustChangePassword'], isFalse);
      // Duplicate username, and residents cannot add officials.
      final (s3, b3) = await call('POST', '/api/admin/officials', token: admin, body: {
        'fullName': 'Another Person', 'username': 'Secretary',
        'password': 'Secret2026x', 'role': 'secretary'
      });
      expect(s3, 422);
      expect(b3['fields']['username'], contains('taken'));
      expect((await call('POST', '/api/admin/officials', token: alice, body: {})).$1, 403);
    });

    test('logout revokes the token', () async {
      final t = await register('carol');
      expect((await call('POST', '/api/auth/logout', token: t)).$1, 200);
      expect((await call('GET', '/api/auth/me', token: t)).$1, 401);
    });

    test('unknown routes return JSON 404', () async {
      final (s, b) = await call('GET', '/api/nope');
      expect(s, 404);
      expect(b['error'], isNotNull);
    });
  });

  // Phase 6: one resident on the Android app and the officials on the website
  // work on the same records; each side sees the other's changes on its next
  // request, with reference numbers, history and notifications in step.
  group('End-to-end journey', skip: available ? false : 'no test database', () {
    test('resident (app) and officials (web) stay in sync', () async {
      Future<String> login(String id, String pw, String client) async {
        final (s, b) = await call('POST', '/api/auth/login',
            body: {'login': id, 'password': pw, 'client': client});
        expect(s, 200, reason: '$id: $b');
        return b['token'] as String;
      }

      // The resident registers once and signs in on both the app and the web.
      final (rs, rb) = await call('POST', '/api/auth/register', body: {
        'password': 'Passw0rd123', 'fullName': 'Demo Resident Dina',
        'purok': 'Purok 3', 'mobileNumber': '0917 000 0005', 'client': 'app',
      });
      expect(rs, 201, reason: '$rb');
      final phone = rb['token'] as String;
      final browser = await login('Demo Resident Dina', 'Passw0rd123', 'web');
      final kap = await login('kapitan', 'Kapitan2026x', 'web');
      final sec = await login('secretary', 'Secret2026x', 'app');
      final (_, before) = await call('GET', '/api/admin/stats', token: kap);

      // 1. Concern from the app: reference numbers keep counting up.
      Future<String> report(String title) async {
        final (s, b) = await call('POST', '/api/concerns', token: phone, body: {
          'title': title, 'category': 'sanitation',
          'description': 'Sample end-to-end concern: $title, Purok 3.',
        });
        expect(s, 201, reason: '$b');
        return b['concern']['referenceNo'] as String;
      }
      final c1 = await report('Uncollected garbage');
      final c2 = await report('Stray dogs at night');
      int seq(String ref) => int.parse(ref.split('-').last);
      expect(seq(c2), seq(c1) + 1);
      expect(c1.split('-')[1], '${DateTime.now().year}');

      // Officials see it at once, on the list, by reference, and in the stats.
      final (_, list) = await call('GET', '/api/admin/concerns?q=$c1', token: sec);
      expect(list['items'][0]['referenceNo'], c1);
      final (_, after) = await call('GET', '/api/admin/stats', token: kap);
      expect(after['totals']['concerns'], before['totals']['concerns'] + 2);
      expect(after['totals']['pendingConcerns'], before['totals']['pendingConcerns'] + 2);
      expect((after['recentConcerns'] as List).first['referenceNo'], c2);

      // 2. The secretary and the kapitan update it from different devices;
      // the resident sees each step, who acted, and the remarks.
      await call('PATCH', '/api/admin/concerns/$c1/status',
          token: sec, body: {'status': 'under_review', 'remarks': 'Checked by the secretary.'});
      await call('PATCH', '/api/admin/concerns/$c1/status',
          token: kap, body: {'status': 'in_progress', 'remarks': 'Garbage truck scheduled Monday.'});
      for (final t in [phone, browser]) {
        final (_, d) = await call('GET', '/api/concerns/$c1', token: t);
        expect(d['concern']['status'], 'in_progress');
        final h = d['concern']['history'] as List;
        expect(h.map((x) => x['toStatus']), ['submitted', 'under_review', 'in_progress']);
        expect(h.last['remarks'], 'Garbage truck scheduled Monday.');
      }
      final (_, adminView) = await call('GET', '/api/admin/concerns/$c1', token: sec);
      expect((adminView['concern']['history'] as List).length, 3);

      // 3. Document request from the web, pickup readiness seen on the app.
      final (_, types) = await call('GET', '/api/document-types', token: browser);
      final (ds, db) = await call('POST', '/api/document-requests', token: browser, body: {
        'documentTypeId': (types['items'] as List).first['id'],
        'purpose': 'Sample end-to-end request',
      });
      expect(ds, 201, reason: '$db');
      final dr = db['request']['referenceNo'] as String;
      expect(dr, matches(RegExp(r'^DR-\d{4}-\d{6}$')));
      for (final st in ['under_review', 'processing', 'ready_for_pickup']) {
        final (s, b) = await call('PATCH', '/api/admin/document-requests/$dr/status',
            token: sec, body: {'status': st});
        expect(s, 200, reason: '$st: $b');
      }
      final (_, mine) = await call('GET', '/api/document-requests', token: phone);
      expect((mine['items'] as List).firstWhere((x) => x['referenceNo'] == dr)['status'],
          'ready_for_pickup');

      // 4. Announcement published on the web reaches the resident's app.
      final (_, an) = await call('POST', '/api/admin/announcements', token: kap, body: {
        'title': 'Clean-up drive (demo)',
        'body': 'Demonstration: barangay clean-up drive on Saturday, 6 AM.',
        'category': 'activity',
      });
      final aid = an['announcement']['id'];
      await call('POST', '/api/admin/announcements/$aid/publish', token: kap);
      final (_, feed) = await call('GET', '/api/announcements', token: phone);
      expect((feed['items'] as List).any((x) => x['id'] == aid), isTrue);
      await call('GET', '/api/announcements/$aid', token: phone);
      final (_, readers) =
          await call('GET', '/api/admin/announcements/$aid/readers?status=read', token: sec);
      expect((readers['items'] as List).map((x) => x['fullName']), contains('Demo Resident Dina'));

      // 5. Notifications point at the right record, shared by app and web.
      final (_, n) = await call('GET', '/api/notifications', token: phone);
      final refs = (n['items'] as List).map((x) => x['targetRef']).toSet();
      expect(refs, containsAll([c1, dr]));
      expect(n['unread'], greaterThanOrEqualTo(5));
      expect((await call('POST', '/api/notifications/read-all', token: browser)).$1, 200);
      expect((await call('GET', '/api/notifications', token: phone)).$2['unread'], 0);

      // 6. Officials reset each other's forgotten passwords, never their own.
      final (_, officials) = await call('GET', '/api/admin/officials', token: kap);
      final secId = (officials['items'] as List).firstWhere((o) => o['username'] == 'secretary')['id'];
      final kapId = (officials['items'] as List).firstWhere((o) => o['username'] == 'kapitan')['id'];
      expect((await call('POST', '/api/admin/officials/$kapId/reset-password', token: kap)).$1, 409);
      expect((await call('POST', '/api/admin/officials/$secId/reset-password', token: phone)).$1, 403);
      final (rs2, r2) = await call('POST', '/api/admin/officials/$secId/reset-password', token: kap);
      expect(rs2, 200, reason: '$r2');
      expect((await call('GET', '/api/admin/stats', token: sec)).$1, 401, reason: 'signed out');
      final sec2 = await login('secretary', r2['temporaryPassword'] as String, 'web');
      expect((await call('GET', '/api/admin/stats', token: sec2)).$1, 403,
          reason: 'must change the temporary password first');
      expect((await call('POST', '/api/auth/change-password', token: sec2, body: {
        'currentPassword': r2['temporaryPassword'], 'newPassword': 'Secret2027x'})).$1, 200);
      expect((await call('POST', '/api/admin/officials/$kapId/reset-password', token: sec2)).$1, 200,
          reason: 'the secretary can reset the kapitan');

      // Every step above is in the activity log.
      final (_, logs) = await call('GET', '/api/admin/activity-logs', token: sec2);
      expect((logs['items'] as List).map((l) => l['action']),
          containsAll(['official_password_reset', 'concern_status_changed']));
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  // Phase 7: every SMS keyword gets the right reply (simulated gateway).
  group('SMS Mode', skip: available ? false : 'no test database', () {
    test('sample text for each keyword gets the correct reply', () async {
      // The end-to-end test reset the Kapitan's password, so act as the Secretary.
      final (_, sl) = await call('POST', '/api/auth/login',
          body: {'login': 'secretary', 'password': 'Secret2027x', 'client': 'web'});
      final admin = sl['token'] as String;
      Future<String> text(String phone, String msg) async {
        final (s, b) = await call('POST', '/api/admin/sms/simulate',
            token: admin, body: {'phoneNumber': phone, 'message': msg});
        expect(s, 200, reason: '$msg: $b');
        return b['reply'] as String;
      }

      const erinPhone = '0917 000 0006';
      final (rs, rb) = await call('POST', '/api/auth/register', body: {
        'password': 'Passw0rd123', 'fullName': 'Demo Resident Erin',
        'purok': 'Purok 4', 'mobileNumber': erinPhone,
      });
      expect(rs, 201, reason: '$rb');
      final erin = rb['token'] as String;

      // Anyone may ask for HELP; unknown numbers learn how to register.
      expect(await text('09179999999', 'help'), contains('REPORT'));
      expect(await text('09179999999', 'REPORT Baha sa Purok 3, barado ang kanal'),
          contains('not registered'));
      // Registered but not yet verified.
      expect(await text(erinPhone, 'REPORT Baha sa Purok 4, barado ang kanal'),
          contains('verify this number'));

      // Verify the number with the 6-digit code.
      final (cs, cb) = await call('POST', '/api/auth/me/phone/send-code', token: erin);
      expect(cs, 200, reason: '$cb');
      final code = cb['simulatedCode'] as String;
      expect(code, matches(RegExp(r'^\d{6}$')));
      expect((await call('POST', '/api/auth/me/phone/send-code', token: erin)).$1, 429,
          reason: 'one code per minute');
      final (ws, wb) = await call('POST', '/api/auth/me/phone/verify',
          token: erin, body: {'code': code == '123456' ? '654321' : '123456'});
      expect(ws, 422);
      expect(wb['fields']['code'], contains('Wrong code'));
      expect((await call('POST', '/api/auth/me/phone/verify', token: erin, body: {'code': code})).$1, 200);
      expect((await call('GET', '/api/auth/me', token: erin)).$2['user']['profile']['mobileVerified'], isTrue);

      // REPORT creates a concern the resident sees in the app.
      final reply = await text('+639170000006', 'report   Sirang poste ng ilaw sa Purok 4 kanto');
      final ref = RegExp(r'CN-\d{4}-\d{6}').firstMatch(reply)!.group(0)!;
      expect(reply, 'KaBarangay: Concern received. Ref $ref. Text STATUS $ref to check.');
      expect(reply.length, lessThanOrEqualTo(160));
      final (_, c) = await call('GET', '/api/concerns/$ref', token: erin);
      expect(c['concern']['channel'], 'sms');
      expect(await text(erinPhone, 'REPORT short'), contains('describe the problem'));

      // STATUS / DOCSTATUS: own records only, nothing leaks about others'.
      expect(await text(erinPhone, 'STATUS $ref'), startsWith('KaBarangay: $ref is Submitted'));
      await call('PATCH', '/api/admin/concerns/$ref/status',
          token: admin, body: {'status': 'under_review'});
      expect(await text(erinPhone, 'status $ref'), contains('Under Review'));
      final (_, aliceList) = await call('GET', '/api/concerns', token: alice);
      final alicesRef = (aliceList['items'] as List).first['referenceNo'];
      expect(await text(erinPhone, 'STATUS $alicesRef'), contains('not found'));
      expect(await text(erinPhone, 'STATUS 123'), contains('Example: STATUS'));
      expect(await text(erinPhone, 'DOCSTATUS $ref'), contains('Example: DOCSTATUS'));

      final (_, types) = await call('GET', '/api/document-types', token: erin);
      final (_, d) = await call('POST', '/api/document-requests', token: erin, body: {
        'documentTypeId': (types['items'] as List).first['id'], 'purpose': 'Sample SMS test',
      });
      final dr = d['request']['referenceNo'] as String;
      expect(await text(erinPhone, 'DOCSTATUS $dr'), contains('Pending'));
      for (final st in ['under_review', 'processing', 'ready_for_pickup']) {
        await call('PATCH', '/api/admin/document-requests/$dr/status', token: admin, body: {'status': st});
      }
      expect(await text(erinPhone, 'DOCSTATUS $dr'), contains('Ready for Pickup'));

      // STOP / START control SMS announcements.
      Future<int> announce(String title) async {
        final (cs2, a) = await call('POST', '/api/admin/announcements', token: admin, body: {
          'title': title, 'body': 'Demonstration announcement for the SMS test.',
          'category': 'general', 'sendSms': true, 'smsText': 'KaBarangay: $title',
        });
        expect(cs2, 201, reason: '$a');
        final (_, p) = await call('POST', '/api/admin/announcements/${a['announcement']['id']}/publish', token: admin);
        return p['smsQueued'] as int;
      }
      expect(await announce('SMS test one (demo)'), 1, reason: 'only verified numbers get texts');
      expect(await text(erinPhone, 'STOP'), contains('no longer'));
      expect(await announce('SMS test two (demo)'), 0);
      expect(await text(erinPhone, 'start'), contains('are on'));
      expect(await text(erinPhone, 'HELLO'), contains('REPORT'), reason: 'unknown word -> HELP');

      // Officials see every text in the log; residents cannot.
      final (ls, log) = await call('GET', '/api/admin/sms?direction=outbound&q=0006', token: admin);
      expect(ls, 200);
      expect(log['simulated'], isTrue);
      expect((log['items'] as List).map((m) => m['command']), contains('verify_code'));
      expect((await call('GET', '/api/admin/sms', token: erin)).$1, 403);

      // The gateway webhook is closed until SMS_WEBHOOK_TOKEN is set.
      expect((await call('POST', '/api/sms/webhook?token=x', body: {'from': erinPhone, 'message': 'HELP'})).$1, 404);
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  // Phase 8: every endpoint checked for who may call it.
  group('Access control sweep', skip: available ? false : 'no test database', () {
    test('signed-out, resident and secretary get only what they may', () async {
      final (_, sl) = await call('POST', '/api/auth/login',
          body: {'login': 'secretary', 'password': 'Secret2027x', 'client': 'web'});
      final sec = sl['token'] as String;
      final (_, rl) = await call('POST', '/api/auth/register', body: {
        'password': 'Passw0rd123', 'fullName': 'Demo Resident Fe',
        'purok': 'Purok 5', 'mobileNumber': '0917 000 0007',
      });
      final res = rl['token'] as String;

      const residentOnly = [
        ('GET', '/api/concerns'), ('POST', '/api/concerns'),
        ('GET', '/api/concerns/CN-2026-000001'),
        ('GET', '/api/document-requests'), ('POST', '/api/document-requests'),
        ('PATCH', '/api/auth/me/profile'),
        ('POST', '/api/auth/me/phone/send-code'), ('POST', '/api/auth/me/phone/verify'),
      ];
      const anySignedIn = [
        ('GET', '/api/auth/me'), ('POST', '/api/auth/change-password'),
        ('GET', '/api/announcements'), ('GET', '/api/notifications'),
        ('POST', '/api/notifications/read-all'), ('GET', '/api/document-types'),
        ('POST', '/api/auth/me/devices'),
      ];
      const officialsOnly = [
        ('GET', '/api/admin/stats'), ('GET', '/api/admin/activity-logs'),
        ('GET', '/api/admin/residents'), ('GET', '/api/admin/residents/1'),
        ('PATCH', '/api/admin/residents/1/active'),
        ('POST', '/api/admin/residents/1/reset-password'),
        ('GET', '/api/admin/officials'), ('POST', '/api/admin/officials/1/reset-password'),
        ('GET', '/api/admin/concerns'), ('GET', '/api/admin/concerns/CN-2026-000001'),
        ('PATCH', '/api/admin/concerns/CN-2026-000001/status'),
        ('PATCH', '/api/admin/concerns/CN-2026-000001/priority'),
        ('GET', '/api/admin/document-requests'),
        ('PATCH', '/api/admin/document-requests/DR-2026-000001/status'),
        ('GET', '/api/admin/document-requests/DR-2026-000001/document'),
        ('PUT', '/api/admin/document-requests/DR-2026-000001/document'),
        ('POST', '/api/admin/document-requests/DR-2026-000001/document/printed'),
        ('GET', '/api/admin/document-templates'), ('GET', '/api/admin/document-templates/1'),
        ('PUT', '/api/admin/document-templates/1'), ('DELETE', '/api/admin/document-templates/1'),
        ('GET', '/api/admin/document-templates/1/file'),
        ('GET', '/api/admin/document-types'), ('POST', '/api/admin/document-types'),
        ('GET', '/api/admin/announcements'), ('POST', '/api/admin/announcements'),
        ('POST', '/api/admin/announcements/1/publish'),
        ('GET', '/api/admin/announcements/1/readers'),
        ('GET', '/api/admin/sms'), ('POST', '/api/admin/sms/simulate'),
      ];
      const punongBarangayOnly = [
        ('POST', '/api/admin/officials'), ('PATCH', '/api/admin/officials/1/active'),
      ];

      final all = [...residentOnly, ...anySignedIn, ...officialsOnly, ...punongBarangayOnly];
      for (final (m, path) in all) {
        expect((await call(m, path, body: {})).$1, 401, reason: 'signed out: $m $path');
        expect((await call(m, path, body: {}, token: 'not-a-real-token')).$1, 401,
            reason: 'fake token: $m $path');
      }
      for (final (m, path) in [...officialsOnly, ...punongBarangayOnly]) {
        expect((await call(m, path, body: {}, token: res)).$1, 403, reason: 'resident: $m $path');
      }
      for (final (m, path) in residentOnly) {
        expect((await call(m, path, body: {}, token: sec)).$1, 403, reason: 'secretary: $m $path');
      }
      for (final (m, path) in punongBarangayOnly) {
        expect((await call(m, path, body: {}, token: sec)).$1, 403, reason: 'secretary: $m $path');
      }
      for (final (m, path) in anySignedIn.where((e) => e.$1 == 'GET')) {
        expect((await call(m, path, token: res)).$1, 200, reason: 'resident: $m $path');
        expect((await call(m, path, token: sec)).$1, 200, reason: 'secretary: $m $path');
      }

      // Search boxes treat input as text, never as SQL.
      for (final q in ["' OR 1=1 --", '%', "x'; DROP TABLE users; --"]) {
        final enc = Uri.encodeQueryComponent(q);
        for (final path in ['/api/admin/residents?q=$enc', '/api/admin/concerns?q=$enc', '/api/admin/sms?q=$enc']) {
          final (s, b) = await call('GET', path, token: sec);
          expect(s, 200, reason: path);
          if (q != '%') expect(b['items'], isEmpty, reason: path);
        }
      }
      expect((await call('GET', '/api/auth/me', token: sec)).$1, 200, reason: 'users table intact');

      // Bad JSON and wrong types give a clear 400/422, never a 500.
      final bad = await handler(Request('POST', Uri.parse('http://localhost/api/auth/login'),
          body: '{not json', headers: {'content-type': 'application/json'}));
      expect(bad.statusCode, 400);
      final (ws, _) = await call('POST', '/api/auth/login', body: {'login': 5, 'password': [], 'client': 'web'});
      expect(ws, anyOf(400, 401, 422));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
