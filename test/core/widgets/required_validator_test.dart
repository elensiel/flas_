import 'package:flas_/core/widgets/clearable_text_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('requiredValidator', () {
    test('rejects empty and whitespace-only input', () {
      for (final blank in ['', ' ', '   ', '\n', '\t', ' \n\t ', '\u00A0']) {
        expect(
          requiredValidator(blank),
          'Required',
          reason: 'code units: ${blank.codeUnits}',
        );
      }
    });

    test('accepts text with a visible character', () {
      for (final ok in ['a', '0', '.', 'Spanish basics', '\u{1F600}']) {
        expect(requiredValidator(ok), isNull, reason: ok);
      }
    });

    // The validator only checks, it does not trim. The deck builder trims
    // when it collects the form.
    test('accepts padded text', () {
      expect(requiredValidator('  padded  '), isNull);
      expect(requiredValidator('\nline\n'), isNull);
    });
  });
}
