import 'dart:io';

import 'package:kabarangay_backend/kabarangay_backend.dart';
import 'package:postgres/postgres.dart';

/// One-time local setup. Prompts for the PostgreSQL superuser ("postgres")
/// password, then creates the app role from backend/.env and two databases:
/// `kabarangay` (development) and `kabarangay_test` (wiped by tests).
Future<void> main() async {
  final c = AppConfig.load();
  stdout.write('PostgreSQL "postgres" superuser password: ');
  stdin.echoMode = false;
  final superPw = stdin.readLineSync() ?? '';
  stdin.echoMode = true;
  stdout.writeln();

  final conn = await Connection.open(
    Endpoint(host: c.dbHost, port: c.dbPort, database: 'postgres', username: 'postgres', password: superPw),
    settings: const ConnectionSettings(sslMode: SslMode.disable),
  );
  try {
    final role = c.dbUser;
    if (!RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(role)) {
      throw StateError('DB_USER must be a simple lowercase name.');
    }
    final exists = await conn.execute(
        Sql.named('SELECT 1 FROM pg_roles WHERE rolname = @r'), parameters: {'r': role});
    // CREATE/ALTER ROLE cannot take bind parameters; quote the literal safely.
    final pw = "'${c.dbPassword.replaceAll("'", "''")}'";
    await conn.execute(exists.isEmpty
        ? 'CREATE ROLE $role LOGIN PASSWORD $pw'
        : 'ALTER ROLE $role LOGIN PASSWORD $pw');
    print(exists.isEmpty ? 'Created role $role.' : 'Updated password of role $role.');

    for (final db in [c.dbName, 'kabarangay_test']) {
      final has = await conn.execute(
          Sql.named('SELECT 1 FROM pg_database WHERE datname = @d'), parameters: {'d': db});
      if (has.isEmpty) {
        await conn.execute('CREATE DATABASE "$db" OWNER $role');
        print('Created database $db.');
      } else {
        print('Database $db already exists.');
      }
    }
  } finally {
    await conn.close();
  }
  print('Done. Next: dart run bin/migrate.dart');
}
