import 'package:flas_/features/sync/domain/pull_cursor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pull_cursor', () {
    test('encode then decode returns the same positions', () {
      final positions = {
        'decks': (syncedAt: 't1', id: 'a'),
        'cards': (syncedAt: 't2', id: 'b'),
      };

      expect(decodeCursor(encodeCursor(positions)), positions);
    });

    test('empty positions encode to null', () {
      expect(encodeCursor({}), isNull);
    });

    test('null and garbage decode to empty', () {
      expect(decodeCursor(null), isEmpty);
      expect(decodeCursor('2026-01-01T00:00:00Z'), isEmpty);
    });
  });
}
