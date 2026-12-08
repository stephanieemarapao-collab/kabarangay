import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';

/// One email. [html] and [text] carry the same message.
class Email {
  const Email({required this.to, required this.subject, required this.text, required this.html});
  final String to;
  final String subject;
  final String text;
  final String html;
}

/// Sends email. Throws when the message could not be handed over.
abstract class EmailSender {
  bool get simulated;
  Future<void> send(Email email);
}

/// Development, or no email service set up: nothing is sent; the message is
/// printed in the server log, which only the operator can see.
class SimulatedEmailSender implements EmailSender {
  @override
  bool get simulated => true;

  @override
  Future<void> send(Email email) async {
    stdout.writeln('[EMAIL SIMULATION] To: ${email.to}\nSubject: ${email.subject}\n${email.text}\n');
  }
}

/// Brevo (brevo.com) transactional email over HTTPS. Free plan: 300 emails a
/// day; the sender address must be verified in Brevo.
class BrevoEmailSender implements EmailSender {
  BrevoEmailSender(this.apiKey, this.fromEmail, this.fromName, {http.Client? client})
      : _client = client ?? http.Client();
  final String apiKey;
  final String fromEmail;
  final String fromName;
  final http.Client _client;

  @override
  bool get simulated => false;

  @override
  Future<void> send(Email email) async {
    final res = await _client
        .post(Uri.parse('https://api.brevo.com/v3/smtp/email'),
            headers: {'api-key': apiKey, 'content-type': 'application/json', 'accept': 'application/json'},
            body: jsonEncode({
              'sender': {'name': fromName, 'email': fromEmail},
              'to': [
                {'email': email.to}
              ],
              'subject': email.subject,
              'textContent': email.text,
              'htmlContent': email.html,
            }))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode >= 300) {
      throw StateError('Brevo answered ${res.statusCode}');
    }
  }
}

EmailSender emailSenderFor(AppConfig c) => c.isEmailSimulated
    ? SimulatedEmailSender()
    : BrevoEmailSender(c.brevoApiKey!, c.emailFrom!, c.emailFromName);
