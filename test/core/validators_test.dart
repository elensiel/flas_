import 'package:flas_/core/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('validateEmail', () {
    test('requires a value', () {
      for (final blank in ['', '   ', '\t']) {
        expect(validateEmail(blank), 'Required', reason: '"$blank"');
      }
    });

    // Keyboard autofill can add spaces, and the value is trimmed on submit.
    test('accepts ordinary and padded addresses', () {
      for (final email in [
        'a@b.co',
        'name+tag@mail.example.com',
        '  a@b.co \n',
      ]) {
        expect(validateEmail(email), isNull, reason: email);
      }
    });

    test('rejects malformed addresses', () {
      for (final email in [
        'plain',
        'a@b',
        'a@',
        '@b.co',
        'a@@b.co',
        'a b@c.co',
      ]) {
        expect(validateEmail(email), 'Invalid email', reason: email);
      }
    });
  });
}
