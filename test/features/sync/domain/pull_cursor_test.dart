import 'package:flas_/features/sync/domain/pull_cursor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pull_cursor', () {
    test('keeps server timestamps and ids exactly', () {
      final positions = {
        'decks': (syncedAt: '2026-01-01T00:00:00.123456+00:00', id: 'a'),
        'cards': (syncedAt: '2026-01-02T00:00:00.000001+00:00', id: 'b'),
      };

      expect(decodeCursor(encodeCursor(positions)), positions);
    });

    // applyPull leaves the stored cursor alone when this is null.
    test('empty positions encode to null', () {
      expect(encodeCursor({}), isNull);
    });

    // Earlier builds stored a plain timestamp, which must lead to a full pull.
    test('a missing or old-format cursor decodes to empty', () {
      expect(decodeCursor(null), isEmpty);
      expect(decodeCursor('2026-01-01T00:00:00Z'), isEmpty);
    });
  });
}
