import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  test('ReferenceNumber formats and parses', () {
    final r = ReferenceNumber.create(ReferenceKind.concern, 2026, 123);
    expect(r.toString(), 'CN-2026-000123');
    expect(ReferenceNumber.tryParse(' cn-2026-000123 '), r);
    expect(ReferenceNumber.tryParse('CN-26-1'), isNull);
  });

  test('normalizes PH mobile numbers', () {
    expect(Validators.normalizePhMobile('0917 123 4567'), '+639171234567');
    expect(Validators.normalizePhMobile('+639171234567'), '+639171234567');
    expect(Validators.normalizePhMobile('12345'), isNull);
  });

  test('password rules', () {
    expect(Validators.password('short1'), isNotNull);
    expect(Validators.password('longenough'), isNotNull);
    expect(Validators.password('longenough1'), isNull);
  });

  group('SmsCommand.parse', () {
    test('REPORT', () {
      final c = SmsCommand.parse('report  Baha sa Purok 3, barado ang kanal');
      expect((c as ReportSmsCommand).details, startsWith('Baha'));
      expect(SmsCommand.parse('REPORT hi'), isA<InvalidSmsCommand>());
    });
    test('STATUS and DOCSTATUS check the reference kind', () {
      expect(SmsCommand.parse('STATUS CN-2026-000001'), isA<StatusSmsCommand>());
      expect(SmsCommand.parse('STATUS DR-2026-000001'), isA<InvalidSmsCommand>());
      final d = SmsCommand.parse('docstatus dr-2026-000031') as StatusSmsCommand;
      expect(d.keyword, SmsKeyword.docStatus);
    });
    test('unknown, empty and help', () {
      expect(SmsCommand.parse(''), isA<InvalidSmsCommand>());
      expect(SmsCommand.parse('HELLO'), isA<InvalidSmsCommand>());
      expect((SmsCommand.parse('help') as SimpleSmsCommand).keyword,
          SmsKeyword.help);
    });
  });

  test('status workflows', () {
    expect(DocumentRequestStatus.readyForPickup.next,
        [DocumentRequestStatus.claimed]);
    expect(ConcernStatus.resolved.isFinal, isTrue);
    expect(ConcernStatus.fromCode('in_progress'), ConcernStatus.inProgress);
  });
}
