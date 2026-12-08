import 'dart:io';

import 'package:kabarangay_backend/kabarangay_backend.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main() async {
  final config = AppConfig.load();
  Pool<void>? pool;
  try {
    pool = openPool(config);
  } on StateError catch (e) {
    print('Database not configured (${e.message}); /health will report it.');
  }
  SmsService? sms;
  if (pool != null && config.runMigrationsOnStart) {
    final applied = await runMigrations(pool);
    print(applied.isEmpty ? 'Database is up to date.' : 'Applied migrations: ${applied.join(', ')}');
  }
  if (pool != null) {
    final db = Db(pool);
    sms = SmsService(db, gatewayFor(config))..startRetryLoop();
    await PushSender.start(db, config.firebaseServiceAccount);
  }
  final server =
      await io.serve(buildHandler(config, pool, sms: sms), '0.0.0.0', config.port);
  if (Directory(config.webDir).existsSync()) print('Serving the website from ${config.webDir}');
  print('KaBarangay API on http://localhost:${server.port}'
      '${config.isSmsSimulated ? '  [SMS: SIMULATED]' : '  [SMS: ${config.smsMode}]'}'
      '${config.isEmailSimulated ? '  [EMAIL: SIMULATED]' : '  [EMAIL: brevo]'}'
      '${config.firebaseServiceAccount == null ? '  [push: off]' : ''}');
}
