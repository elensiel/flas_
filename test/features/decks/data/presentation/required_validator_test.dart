import 'package:flas_/features/decks/presentation/clearable_text_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('requiredValidator', () {
    test('rejects an empty string', () {
      expect(requiredValidator(''), 'Required');
    });

    test('rejects whitespace-only input', () {
      for (final blank in [
        ' ',
        '   ',
        '\n',
        '\t',
        ' \n\t ',
        '\u00A0',
        '\u3000',
      ]) {
        expect(
          requiredValidator(blank),
          'Required',
          reason: 'input code units: ${blank.codeUnits}',
        );
      }
    });

    test('accepts any text with a visible character', () {
      for (final ok in [
        'a',
        'Spanish basics',
        '0',
        '.',
        '\u{1F600}',
        '\u202Eright-to-left override',
        "Robert'); DROP TABLE decks;--",
      ]) {
        expect(requiredValidator(ok), isNull, reason: 'input: $ok');
      }
    });

    test('accepts text with surrounding whitespace without trimming it', () {
      expect(requiredValidator('  padded  '), isNull);
      expect(requiredValidator('\nline\n'), isNull);
    });

    test('accepts a very long string', () {
      expect(requiredValidator('x' * 1000000), isNull);
    });
  });
}
