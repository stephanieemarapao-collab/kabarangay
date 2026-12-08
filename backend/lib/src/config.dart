import 'dart:io';

import 'package:dotenv/dotenv.dart';

/// Server configuration read from environment variables or `backend/.env`.
/// Secrets are never hardcoded; see `.env.example`.
class AppConfig {
  AppConfig._(this._env);

  final DotEnv _env;

  factory AppConfig.load() {
    final env = DotEnv(includePlatformEnvironment: true, quiet: true);
    if (File('.env').existsSync()) env.load(['.env']);
    return AppConfig._(env);
  }

  String _get(String key, [String? fallback]) {
    final v = _env[key];
    if (v != null && v.isNotEmpty) return v;
    if (fallback != null) return fallback;
    throw StateError('Missing required environment variable $key');
  }

  int get port => int.parse(_get('PORT', '8080'));

  /// Like VaultWise on Render: one connection link, e.g.
  /// `postgresql://user:password@host:5432/dbname`. When set, it replaces the
  /// separate DB_* settings below.
  String? get databaseUrl {
    final v = _env['DATABASE_URL']?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  /// A separate, throw-away database for `dart test` (it is wiped each run).
  String? get testDatabaseUrl {
    final v = _env['TEST_DATABASE_URL']?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  String get dbHost => _get('DB_HOST', 'localhost');
  int get dbPort => int.parse(_get('DB_PORT', '5432'));
  String get dbName => _get('DB_NAME', 'kabarangay');
  String get dbUser => _get('DB_USER', 'kabarangay');
  String get dbPassword => _get('DB_PASSWORD');
  bool get dbSsl => _get('DB_SSL', 'false') == 'true';

  /// `simulated` in development. Real modes: android_gateway, gsm_modem, provider.
  String get smsMode => _get('SMS_MODE', 'simulated');
  /// Real texts only go out in android_gateway mode with a gateway URL set;
  /// every other setting falls back to the simulator.
  bool get isSmsSimulated => !(smsMode == 'android_gateway' && smsGatewayUrl != null);

  String? _opt(String key) {
    final v = _env[key]?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  /// android_gateway mode: the phone's local server, e.g. http://192.168.1.50:8080
  String? get smsGatewayUrl => _opt('SMS_GATEWAY_URL');
  String? get smsGatewayUser => _opt('SMS_GATEWAY_USER');
  String? get smsGatewayPassword => _opt('SMS_GATEWAY_PASSWORD');

  /// Secret in the webhook URL the gateway phone calls for incoming texts.
  String? get smsWebhookToken => _opt('SMS_WEBHOOK_TOKEN');

  /// Email for password reset links. `brevo` sends through Brevo's web API
  /// (Render's free plan blocks SMTP); anything else only prints the email
  /// in the server log (simulation).
  String get emailMode => _get('EMAIL_MODE', 'simulated');
  String? get brevoApiKey => _opt('BREVO_API_KEY');

  /// Sender address (verified in Brevo) and name.
  String? get emailFrom => _opt('EMAIL_FROM');
  String get emailFromName => _get('EMAIL_FROM_NAME', 'KaBarangay');
  bool get isEmailSimulated => !(emailMode == 'brevo' && brevoApiKey != null && emailFrom != null);

  /// The website's address, for links in emails. Render sets
  /// RENDER_EXTERNAL_URL itself; never taken from the request.
  String get appUrl =>
      (_opt('APP_URL') ?? _opt('RENDER_EXTERNAL_URL') ?? 'http://localhost:5000').replaceAll(RegExp(r'/+$'), '');

  /// Path to the Firebase service-account JSON; enables push notifications.
  String? get firebaseServiceAccount => _opt('FIREBASE_SERVICE_ACCOUNT');

  /// Folder with the built website (`flutter build web`). When it exists the
  /// API also serves the website, so one address works for both.
  String get webDir => _get('WEB_DIR', '../build/web-hosted');

  /// Apply database migrations when the server starts (hosting).
  bool get runMigrationsOnStart => _get('RUN_MIGRATIONS', 'false') == 'true';

  /// Where concern photos are stored (outside any public web folder).
  String get uploadsDir => _get('UPLOADS_DIR', 'uploads');

  /// Comma-separated origins allowed for the Flutter Web admin (CORS).
  List<String> get allowedOrigins =>
      _get('ALLOWED_ORIGINS', 'http://localhost:5000').split(',');
}
