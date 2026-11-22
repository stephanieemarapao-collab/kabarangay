import 'package:kabarangay_backend/kabarangay_backend.dart';

Future<void> main() async {
  final pool = openPool(AppConfig.load());
  try {
    final applied = await runMigrations(pool);
    print(applied.isEmpty ? 'Database is up to date.' : 'Applied: ${applied.join(', ')}');
  } finally {
    await pool.close();
  }
}
