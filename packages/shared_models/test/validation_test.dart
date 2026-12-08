// Phase 8: input validation and SMS parsing, boundary by boundary.
// The same rules run in the app (instant feedback) and on the server.
import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  group('Mobile numbers', () {
    for (final ok in [
      '09171234567', '9171234567', '+639171234567', '639171234567',
      '0917 123 4567', '0917-123-4567', '(0917) 123 4567',
    ]) {
      test('accepts "$ok"', () {
        expect(Validators.normalizePhMobile(ok), '+639171234567');
        expect(Validators.phMobile(ok), isNull);
      });
    }
    for (final bad in [
      '', '0917123456', '091712345678', '08171234567', '+649171234567',
      'abcdefghijk', '0917 123 456a', null,
    ]) {
      test('rejects "$bad"', () {
        expect(Validators.normalizePhMobile(bad), isNull);
        expect(Validators.phMobile(bad), isNotNull);
      });
    }
  });

  group('Passwords', () {
    test('length limits 8..72', () {
      expect(Validators.password('abc1234'), contains('at least 8'));
      expect(Validators.password('abcd1234'), isNull);
      expect(Validators.password('a1' * 36), isNull);
      expect(Validators.password('${'a1' * 36}x'), contains('at most 72'));
    });
    test('needs letters and numbers', () {
      expect(Validators.password('12345678'), contains('letters and numbers'));
      expect(Validators.password('abcdefgh'), contains('letters and numbers'));
      expect(Validators.password(''), 'Password is required.');
      expect(Validators.password(null), 'Password is required.');
    });
  });

  group('Names, usernames, puroks', () {
    test('full name 3..100 characters, spaces trimmed', () {
      expect(Validators.fullName('  Al  '), isNotNull);
      expect(Validators.fullName('Ana'), isNull);
      expect(Validators.fullName('x' * 100), isNull);
      expect(Validators.fullName('x' * 101), isNotNull);
    });
    test('sign-in name key ignores case, spaces, periods, commas', () {
      expect(Validators.nameKey(' Stephanie  E. Marapao '), 'stephanie e marapao');
      expect(Validators.nameKey('MARAPAO, STEPHANIE E.'), 'marapao stephanie e');
    });
    test('official usernames', () {
      expect(Validators.username('kapitan'), isNull);
      expect(Validators.username('Sec.2026'), isNull, reason: 'case-insensitive');
      expect(Validators.username('abc'), isNotNull);
      expect(Validators.username('has space'), isNotNull);
      expect(Validators.username('a' * 31), isNotNull);
      expect(Validators.username(''), isNotNull);
    });
    test('purok must be from the list', () {
      expect(Validators.purok('Purok 1'), isNull);
      expect(Validators.purok('Purok 5'), isNull);
      expect(Validators.purok('Purok 6'), isNotNull);
      expect(Validators.purok('purok 1'), isNotNull);
      expect(Validators.purok(null), isNotNull);
    });
  });

  group('Concerns', () {
    test('title 5..120, description 10..2000', () {
      expect(Validators.concernTitle('Leak'), isNotNull);
      expect(Validators.concernTitle('Leaks'), isNull);
      expect(Validators.concernTitle('x' * 121), isNotNull);
      expect(Validators.concernDescription('too short'), isNotNull);
      expect(Validators.concernDescription('ten chars!'), isNull);
      expect(Validators.concernDescription('x' * 2001), isNotNull);
    });
  });

  group('Reference numbers', () {
    test('only CN-/DR- with 4-digit year and 6-digit number', () {
      expect(ReferenceNumber.tryParse('DR-2026-000031')?.kind, ReferenceKind.documentRequest);
      for (final bad in ['CN-2026-12345', 'XX-2026-000001', 'CN2026000001', 'CN-2026-0000011', '']) {
        expect(ReferenceNumber.tryParse(bad), isNull, reason: bad);
      }
    });
  });

  group('SMS keywords', () {
    test('case and extra spaces do not matter', () {
      for (final t in ['help', 'HELP', '  Help  ', 'hElP']) {
        expect((SmsCommand.parse(t) as SimpleSmsCommand).keyword, SmsKeyword.help);
      }
      expect((SmsCommand.parse('stop') as SimpleSmsCommand).keyword, SmsKeyword.stop);
      expect((SmsCommand.parse('Start') as SimpleSmsCommand).keyword, SmsKeyword.start);
    });
    test('REPORT needs at least 10 characters and is cut at 600', () {
      expect(SmsCommand.parse('REPORT 123456789'), isA<InvalidSmsCommand>());
      expect(SmsCommand.parse('REPORT 1234567890'), isA<ReportSmsCommand>());
      final long = SmsCommand.parse('REPORT ${'a' * 700}') as ReportSmsCommand;
      expect(long.details.length, 600);
      expect((SmsCommand.parse('REPORT\nBaha\tsa  Purok 3 kanal') as ReportSmsCommand).details,
          'Baha sa Purok 3 kanal');
    });
    test('STATUS without or with a wrong reference explains why', () {
      expect((SmsCommand.parse('STATUS') as InvalidSmsCommand).reason, 'bad_concern_ref');
      expect((SmsCommand.parse('DOCSTATUS CN-2026-000001') as InvalidSmsCommand).reason, 'bad_doc_ref');
      final s = SmsCommand.parse('status  cn-2026-000124') as StatusSmsCommand;
      expect(s.reference.toString(), 'CN-2026-000124');
    });
    test('never throws on odd input', () {
      for (final t in ['', ' ', '???', '📱 REPORT', 'REPORTBaha', 'STATUS CN-2026-000001 extra']) {
        expect(() => SmsCommand.parse(t), returnsNormally, reason: t);
      }
    });
  });

  group('Status workflows', () {
    test('final statuses allow no further change', () {
      for (final s in ConcernStatus.values.where((s) => s.isFinal)) {
        expect(s.next, isEmpty, reason: s.code);
      }
      for (final s in DocumentRequestStatus.values.where((s) => s.isFinal)) {
        expect(s.next, isEmpty, reason: s.code);
      }
    });
    test('no status can jump straight from submitted to resolved or claimed', () {
      expect(ConcernStatus.submitted.next, isNot(contains(ConcernStatus.resolved)));
      expect(DocumentRequestStatus.submitted.next, isNot(contains(DocumentRequestStatus.claimed)));
    });
  });

  test('email addresses', () {
    expect(Validators.optionalEmail(''), isNull);
    expect(Validators.optionalEmail(' Juan@Gmail.com '), isNull);
    expect(Validators.normalizeEmail(' Juan@Gmail.com '), 'juan@gmail.com');
    for (final bad in ['juan', 'juan@', '@gmail.com', 'juan@gmail', 'ju an@gmail.com']) {
      expect(Validators.optionalEmail(bad), isNotNull, reason: bad);
    }
    expect(Validators.email(''), isNotNull);
    expect(Validators.email('juan@gmail.com'), isNull);
  });
}
