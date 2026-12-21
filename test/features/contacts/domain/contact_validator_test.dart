import 'package:contacts_manager/features/contacts/domain/contact_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('email', () {
    test('accepts valid addresses', () {
      for (final e in ['a@b.co', 'first.last+tag@sub.example.org', 'emily.johnson@x.dummyjson.com']) {
        expect(ContactValidator.email(e), isNull, reason: e);
      }
    });

    test('rejects invalid addresses', () {
      for (final e in ['', 'plain', 'a@b', 'a@@b.com', 'a b@c.com', '@b.com', 'a@b.c']) {
        expect(ContactValidator.email(e), isNotNull, reason: e);
      }
    });
  });

  group('phone', () {
    test('accepts common formats', () {
      for (final p in ['+81 965-431-3024', '(555) 123-4567', '5551234567', '+44 20 7946 0958']) {
        expect(ContactValidator.phone(p), isNull, reason: p);
      }
    });

    test('rejects obviously invalid input', () {
      for (final p in ['', 'abc', '12345', '555-CALL-NOW', '1+2345678', '1234567890123456']) {
        expect(ContactValidator.phone(p), isNotNull, reason: p);
      }
    });
  });

  test('first name is required and length-limited; unicode is fine', () {
    expect(ContactValidator.firstName('  '), isNotNull);
    expect(ContactValidator.firstName('x' * 81), isNotNull);
    expect(ContactValidator.firstName('Zoë 李'), isNull);
  });
}
