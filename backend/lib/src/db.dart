import 'dart:io';

import 'package:postgres/postgres.dart';

import 'config.dart';

/// Opens the app database: DATABASE_URL if set (Render), else DB_* settings.
Pool<void> openPool(AppConfig c) {
  final url = c.databaseUrl;
  if (url != null) return openPoolFromUrl(url);
  return Pool.withEndpoints(
    [
      Endpoint(
        host: c.dbHost,
        port: c.dbPort,
        database: c.dbName,
        username: c.dbUser,
        password: c.dbPassword,
      )
    ],
    settings: PoolSettings(
      maxConnectionCount: 10,
      sslMode: c.dbSsl ? SslMode.require : SslMode.disable,
    ),
  );
}

/// Parses `postgres(ql)://user:password@host:port/db[?sslmode=...]`.
/// SSL is required for remote hosts (Render's External URL) and off for
/// localhost or Render's internal host names (no dot), unless `sslmode` says otherwise.
Pool<void> openPoolFromUrl(String url, {int maxConnections = 10}) {
  final u = Uri.parse(url);
  if (u.scheme != 'postgres' && u.scheme != 'postgresql') {
    throw StateError('DATABASE_URL must start with postgresql://');
  }
  final creds = u.userInfo.split(':');
  final host = u.host;
  final mode = u.queryParameters['sslmode'];
  final remote = host.contains('.') && host != '127.0.0.1';
  final ssl = mode == null ? remote : mode != 'disable';
  return Pool.withEndpoints(
    [
      Endpoint(
        host: host,
        port: u.hasPort ? u.port : 5432,
        database: u.pathSegments.isEmpty ? 'postgres' : u.pathSegments.first,
        username: Uri.decodeComponent(creds.first),
        password: creds.length > 1 ? Uri.decodeComponent(creds.sublist(1).join(':')) : null,
      )
    ],
    settings: PoolSettings(
      maxConnectionCount: maxConnections,
      sslMode: ssl ? SslMode.require : SslMode.disable,
    ),
  );
}

typedef Row = Map<String, dynamic>;

/// Thin helper over the pool: named parameters (`@name`) and rows as maps.
class Db {
  Db(this.pool);

  final Pool<void> pool;

  Future<List<Row>> query(String sql,
      {Map<String, Object?> params = const {}, Session? session}) async {
    final r = await (session ?? pool).execute(Sql.named(sql), parameters: params);
    return [for (final row in r) row.toColumnMap()];
  }

  Future<Row?> one(String sql,
      {Map<String, Object?> params = const {}, Session? session}) async {
    final rows = await query(sql, params: params, session: session);
    return rows.isEmpty ? null : rows.first;
  }

  Future<T> tx<T>(Future<T> Function(TxSession s) fn) => pool.runTx(fn);
}

/// Applies `migrations/*.sql` in filename order, once each, inside a transaction.
Future<List<String>> runMigrations(Pool<void> pool,
    {String dir = 'migrations'}) async {
  await pool.execute('''CREATE TABLE IF NOT EXISTS schema_migrations (
      name TEXT PRIMARY KEY, applied_at TIMESTAMPTZ NOT NULL DEFAULT now())''');
  final done = (await pool.execute('SELECT name FROM schema_migrations'))
      .map((r) => r[0] as String)
      .toSet();
  final files = Directory(dir)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final applied = <String>[];
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    if (done.contains(name)) continue;
    final sql = await f.readAsString();
    await pool.runTx((tx) async {
      // Simple-query protocol allows several statements in one call.
      await tx.execute(sql, queryMode: QueryMode.simple);
      await tx.execute(
          Sql.named('INSERT INTO schema_migrations(name) VALUES (@n)'),
          parameters: {'n': name});
    });
    applied.add(name);
  }
  return applied;
}
