import 'dart:io';

import 'package:kabarangay_backend/kabarangay_backend.dart';
import 'package:shared_models/shared_models.dart';

/// Creates the Punong Barangay or Barangay Secretary account. Officials do
/// not register: you assign their username and password here, and they sign
/// in with them on the website or app.
///
/// Run from the backend folder and answer the questions:
/// `dart run bin/create_official.dart`
Future<void> main() async {
  print('Create a barangay official account\n');

  String ask(String label, String? Function(String) check, {bool hidden = false}) {
    while (true) {
      stdout.write(label);
      if (hidden) stdin.echoMode = false;
      final v = (stdin.readLineSync() ?? '').trim();
      if (hidden) {
        stdin.echoMode = true;
        stdout.writeln();
      }
      final err = check(v);
      if (err == null) return v;
      print('  $err');
    }
  }

  final roleChoice = ask('Role: 1 = Punong Barangay (Kapitan), 2 = Barangay Secretary: ',
      (v) => v == '1' || v == '2' ? null : 'Type 1 or 2.');
  final role = roleChoice == '1' ? 'punong_barangay' : 'secretary';
  final fullName = ask('Full name: ', Validators.fullName);
  final username = ask('Username (e.g. kapitan, secretary): ', Validators.username).toLowerCase();
  late String password;
  while (true) {
    password = ask('Password (hidden): ', Validators.password, hidden: true);
    final again = ask('Repeat password: ', (_) => null, hidden: true);
    if (again == password) break;
    print('  Passwords do not match. Try again.');
  }

  final db = Db(openPool(AppConfig.load()));
  try {
    await runMigrations(db.pool);
    final String key;
    try {
      await ensureUsernameFree(db, null, username);
      key = await ensureNameFree(db, null, fullName);
    } on ApiError catch (e) {
      stderr.writeln('Not created: ${e.fields?.values.first ?? e.message}');
      exit(1);
    }
    final row = await db.one('''
      INSERT INTO users(username, name_key, password_hash, role_code, full_name)
      VALUES (@un, @k, @p, @r, @n) RETURNING id''',
        params: {'un': username, 'k': key, 'p': hashPassword(password), 'r': role, 'n': fullName});
    await audit(db,
        actorId: null,
        action: 'official_created',
        entityType: 'user',
        entityId: row!['id'] as int,
        details: {'fullName': fullName, 'username': username, 'role': role, 'via': 'cli'});
    print('\nCreated ${role == 'punong_barangay' ? 'Punong Barangay' : 'Barangay Secretary'} '
        'account for $fullName.');
    print('Sign in with username "$username" and the password you typed.');
  } finally {
    await db.pool.close();
  }
}
