import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';

import 'auth/auth.dart';
import 'config.dart';
import 'db.dart';
import 'features/admin_routes.dart';
import 'features/announcements_routes.dart';
import 'features/auth_routes.dart';
import 'features/concerns_routes.dart';
import 'features/documents_routes.dart';
import 'features/templates_routes.dart';
import 'features/notifications_routes.dart';
import 'email/email.dart';
import 'features/password_reset_routes.dart';
import 'features/sms_routes.dart';
import 'sms/sms.dart';
import 'http/api.dart';

/// Builds the HTTP handler. With [pool] null only `/health` is served.
Handler buildHandler(AppConfig config, Pool<void>? pool,
    {Directory? uploads, SmsService? sms, EmailSender? email}) {
  final router = Router()
    ..get('/health', (Request _) async {
      var dbStatus = 'unavailable';
      if (pool != null) {
        try {
          await pool.execute('SELECT 1');
          dbStatus = 'ok';
        } catch (_) {
          dbStatus = 'error';
        }
      }
      return json({
        'service': 'kabarangay-api',
        'status': 'ok',
        'database': dbStatus,
        // Clients show a "SIMULATION" banner when this is true.
        'smsSimulated': config.isSmsSimulated,
        'emailSimulated': config.isEmailSimulated,
        'smsMode': config.isSmsSimulated ? 'simulated' : config.smsMode,
      });
    });

  if (pool != null) {
    final db = Db(pool);
    final dir = uploads ?? Directory(config.uploadsDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final texts = sms ?? SmsService(db, gatewayFor(config));
    router
      ..mount('/api/auth/me/phone', phoneVerificationRoutes(db, texts).call)
      ..mount('/api/auth/password-reset', passwordResetRoutes(db, email ?? emailSenderFor(config), config.appUrl).call)
      ..mount('/api/sms', smsWebhookRoutes(texts, config.smsWebhookToken).call)
      ..mount('/api/admin/sms', adminSmsRoutes(db, texts).call)
      ..mount('/api/auth', authRoutes(db).call)
      ..mount('/api/concerns', residentConcernRoutes(db, dir).call)
      ..mount('/api/attachments', attachmentRoutes(db, dir).call)
      ..mount('/api/document-types', documentTypeRoutes(db).call)
      ..mount('/api/document-requests', residentDocumentRoutes(db).call)
      ..mount('/api/announcements', residentAnnouncementRoutes(db).call)
      ..mount('/api/notifications', notificationRoutes(db).call)
      ..mount('/api/admin/concerns', adminConcernRoutes(db).call)
      ..mount('/api/admin/document-requests', adminDocumentRoutes(db).call)
      ..mount('/api/admin/document-types', adminDocumentTypeRoutes(db).call)
      ..mount('/api/admin/document-templates', adminDocumentTemplateRoutes(db).call)
      ..mount('/api/admin/announcements', adminAnnouncementRoutes(db, texts).call)
      ..mount('/api/admin', adminRoutes(db).call);
  }

  var pipeline = const Pipeline()
      .addMiddleware(_securityHeaders())
      .addMiddleware(_cors(config.allowedOrigins))
      .addMiddleware(_errors());
  if (pool != null) pipeline = pipeline.addMiddleware(authMiddleware(Db(pool)));
  final web = Directory(config.webDir);
  final site = web.existsSync() && File('${web.path}/index.html').existsSync()
      ? createStaticHandler(web.path, defaultDocument: 'index.html')
      : null;
  return pipeline.addHandler((r) async {
    final res = await router.call(r);
    // Anything that is not an API route is the website (Flutter uses # routes,
    // so only real files are requested).
    if (res.statusCode == 404 && site != null && r.method == 'GET' &&
        !r.url.path.startsWith('api/')) {
      final file = await site(r);
      if (file.statusCode != 404) {
        return file.change(headers: {
          // Flutter's files keep the same names in every build, so browsers
          // must check for a newer copy each time (an unchanged file is just
          // a quick "304 Not Modified"). Otherwise residents could see the old
          // version for hours after an update.
          'cache-control': 'no-cache',
        });
      }
    }
    // shelf_router's default 404 is plain text; keep every API reply JSON.
    if (res.statusCode == 404 && res.headers['content-type'] != 'application/json; charset=utf-8') {
      return json({'error': 'Not found.'}, status: 404);
    }
    return res;
  });
}

Middleware _securityHeaders() => (inner) => (req) async {
      final res = await inner(req);
      return res.change(headers: {
        'x-content-type-options': 'nosniff',
        // SAMEORIGIN: the site shows its own document editor in a frame;
        // other sites still cannot frame it.
        'x-frame-options': 'SAMEORIGIN',
        'strict-transport-security': 'max-age=31536000',
        'referrer-policy': 'no-referrer',
        'cache-control': res.headers['cache-control'] ?? 'no-store',
      });
    };

Middleware _cors(List<String> origins) => (inner) => (req) async {
      final origin = req.headers['origin'];
      final headers = <String, String>{
        if (origin != null && origins.contains(origin)) ...{
          'access-control-allow-origin': origin,
          'access-control-allow-headers': 'authorization, content-type',
          'access-control-allow-methods': 'GET, POST, PATCH, PUT, DELETE',
          'vary': 'origin',
        }
      };
      if (req.method == 'OPTIONS') return Response.ok(null, headers: headers);
      final res = await inner(req);
      return res.change(headers: headers);
    };

/// Turns [ApiError] into JSON; never leaks stack traces or SQL to clients.
Middleware _errors() => (inner) => (req) async {
      try {
        return await inner(req);
      } on ApiError catch (e) {
        return json({
          'error': e.message,
          if (e.fields != null) 'fields': e.fields,
        }, status: e.status);
      } catch (e, st) {
        stderr.writeln('Unhandled error on ${req.method} /${req.url}: $e\n$st');
        return json({'error': 'Something went wrong. Please try again.'},
            status: 500);
      }
    };
