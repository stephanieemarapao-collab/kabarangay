import 'reference_number.dart';

/// Provisional SMS keywords (the final list goes in the user guide).
enum SmsKeyword { report, status, docStatus, help, stop, start }

sealed class SmsCommand {
  const SmsCommand();

  /// Parses an inbound SMS body. Never throws.
  static SmsCommand parse(String body) {
    final text = body.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return const InvalidSmsCommand('empty');
    final space = text.indexOf(' ');
    final word = (space < 0 ? text : text.substring(0, space)).toUpperCase();
    final rest = space < 0 ? '' : text.substring(space + 1).trim();

    switch (word) {
      case 'HELP':
        return const SimpleSmsCommand(SmsKeyword.help);
      case 'STOP':
        return const SimpleSmsCommand(SmsKeyword.stop);
      case 'START':
        return const SimpleSmsCommand(SmsKeyword.start);
      case 'REPORT':
        if (rest.length < 10) return const InvalidSmsCommand('report_too_short');
        return ReportSmsCommand(rest.length > 600 ? rest.substring(0, 600) : rest);
      case 'STATUS':
      case 'DOCSTATUS':
        final isConcern = word == 'STATUS';
        final ref = ReferenceNumber.tryParse(rest);
        final expected =
            isConcern ? ReferenceKind.concern : ReferenceKind.documentRequest;
        if (ref == null || ref.kind != expected) {
          return InvalidSmsCommand(isConcern ? 'bad_concern_ref' : 'bad_doc_ref');
        }
        return StatusSmsCommand(
            isConcern ? SmsKeyword.status : SmsKeyword.docStatus, ref);
      default:
        return const InvalidSmsCommand('unknown_keyword');
    }
  }
}

class SimpleSmsCommand extends SmsCommand {
  const SimpleSmsCommand(this.keyword);
  final SmsKeyword keyword;
}

class ReportSmsCommand extends SmsCommand {
  const ReportSmsCommand(this.details);
  final String details;
}

class StatusSmsCommand extends SmsCommand {
  const StatusSmsCommand(this.keyword, this.reference);
  final SmsKeyword keyword;
  final ReferenceNumber reference;
}

class InvalidSmsCommand extends SmsCommand {
  const InvalidSmsCommand(this.reason);
  final String reason;
}
