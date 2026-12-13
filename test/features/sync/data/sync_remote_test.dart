import 'package:flas_/features/sync/data/pull_pager.dart';
import 'package:flas_/features/sync/domain/pull_cursor.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Json = Map<String, dynamic>;

String at(int second) =>
    DateTime.utc(2026, 1, 1, 0, 0, second).toIso8601String();

String cid(int i) => 'c${i.toString().padLeft(3, '0')}';

Json deckRow(String id, int second, {String name = 'Deck'}) => {
  'id': id,
  'name': name,
  'description': null,
  'updated_at': 1,
  'deleted_at': null,
  'synced_at': at(second),
};

Json cardRow(String id, int second) => {
  'id': id,
  'deck_id': 'd1',
  'position': 0,
  'term_text': 't',
  'term_image': null,
  'definition_text': 'd',
  'definition_image': null,
  'updated_at': 1,
  'deleted_at': null,
  'synced_at': at(second),
};

// Orders by (synced_at, id), filters strictly after the position and honors
// the limit, like the real query.
class FakeServer {
  final tables = <String, List<Json>>{'decks': [], 'cards': []};
  void Function(String table)? onFetch;

  void put(String table, Json row) {
    tables[table]!
      ..removeWhere((r) => r['id'] == row['id'])
      ..add(row);
  }

  int _compare(Json row, PullPosition position) {
    final byTime = DateTime.parse(row['synced_at'] as String)
        .compareTo(DateTime.parse(position.syncedAt));
    return byTime != 0 ? byTime : (row['id'] as String).compareTo(position.id);
  }

  Future<List<Json>> fetch(String table, PullPosition? after, int limit) async {
    onFetch?.call(table);
    final rows =
        [
          for (final r in tables[table]!)
            if (after == null || _compare(r, after) > 0) r,
        ]..sort(
          (a, b) => _compare(a, (
            syncedAt: b['synced_at'] as String,
            id: b['id'] as String,
          )),
        );
    return rows.take(limit).toList();
  }
}

void main() {
  late FakeServer server;

  setUp(() => server = FakeServer());

  Future<PullBatch> pull(String? cursor) =>
      pullAll(server.fetch, cursor, pageSize: 10);

  group('first pull', () {
    test('returns every row of both tables and a cursor', () async {
      server.put('decks', deckRow('d1', 1));
      server.put('decks', deckRow('d2', 2));
      server.put('cards', cardRow('c1', 3));

      final batch = await pull(null);

      expect(batch.decks.map((d) => d.id), ['d1', 'd2']);
      expect(batch.cards.map((c) => c.id), ['c1']);
      expect(batch.cursor, isNotNull);
    });

    test('returns no cursor when the server is empty', () async {
      final batch = await pull(null);

      expect(batch.decks, isEmpty);
      expect(batch.cards, isEmpty);
      expect(batch.cursor, isNull);
    });

    // Installs that stored the old plain-timestamp cursor must not get stuck.
    test('an unreadable cursor falls back to a full pull', () async {
      server.put('decks', deckRow('d1', 1));
      server.put('cards', cardRow('c1', 2));

      final batch = await pull(at(5));

      expect(batch.decks, hasLength(1));
      expect(batch.cards, hasLength(1));
    });
  });

  group('later pulls', () {
    test('return only rows changed since the cursor', () async {
      server.put('decks', deckRow('d1', 1, name: 'old'));
      server.put('decks', deckRow('d2', 1));
      server.put('cards', cardRow('c1', 1));
      final first = await pull(null);

      server.put('decks', deckRow('d1', 2, name: 'new'));
      server.put('cards', cardRow('c2', 2));
      final second = await pull(first.cursor);

      expect(second.decks.map((d) => d.name), ['new']);
      expect(second.cards.map((c) => c.id), ['c2']);
    });

    test('an empty pull hands back the cursor it was given', () async {
      server.put('decks', deckRow('d1', 1));
      server.put('cards', cardRow('c1', 2));
      final first = await pull(null);

      final second = await pull(first.cursor);

      expect(second.decks, isEmpty);
      expect(second.cards, isEmpty);
      expect(second.cursor, first.cursor);
    });
  });

  group('paging', () {
    test(
      'a table larger than a page comes back in full and in order',
      () async {
        for (var i = 0; i < 25; i++) {
          server.put('cards', cardRow(cid(i), i + 1));
        }

        final batch = await pull(null);

        expect(batch.cards.map((c) => c.id), [
          for (var i = 0; i < 25; i++) cid(i),
        ]);
      },
    );

    test('a table that exactly fills its last page still finishes', () async {
      for (var i = 0; i < 20; i++) {
        server.put('cards', cardRow(cid(i), i + 1));
      }

      final batch = await pull(null);

      expect(batch.cards, hasLength(20));
    });

    // One bulk push gets one timestamp for every row in it.
    test(
      'rows sharing one timestamp across a page boundary all come back',
      () async {
        for (var i = 0; i < 25; i++) {
          server.put('cards', cardRow(cid(i), 1));
        }

        final first = await pull(null);
        expect(first.cards.map((c) => c.id), [
          for (var i = 0; i < 25; i++) cid(i),
        ]);

        server.put('cards', cardRow('c100', 2));
        final second = await pull(first.cursor);

        expect(second.cards.map((c) => c.id), ['c100']);
      },
    );

    test('a failed page throws and leaves nothing behind', () async {
      for (var i = 0; i < 25; i++) {
        server.put('cards', cardRow(cid(i), i + 1));
      }
      var calls = 0;
      server.onFetch = (_) {
        if (++calls == 3) throw StateError('network');
      };

      await expectLater(pull(null), throwsA(isA<StateError>()));

      server.onFetch = null;
      final retry = await pull(null);
      expect(retry.cards, hasLength(25));
    });
  });

  group('one cursor per table', () {
    test("a row older than the other table's newest is not skipped", () async {
      server.put('cards', cardRow('c1', 1));
      server.put('decks', deckRow('d1', 30));
      final first = await pull(null);

      server.put('cards', cardRow('c2', 10));
      final second = await pull(first.cursor);

      expect(second.cards.map((c) => c.id), ['c2']);
    });

    // Another device renames a deck, then pushes a card, while this device is
    // between its deck query and its card query.
    test(
      'a deck renamed after the deck query is picked up by the next pull',
      () async {
        server.put('decks', deckRow('d1', 1, name: 'old'));
        server.put('cards', cardRow('c1', 1));
        var injected = false;
        server.onFetch = (table) {
          if (table != 'cards' || injected) return;
          injected = true;
          server.put('decks', deckRow('d1', 5, name: 'renamed'));
          server.put('cards', cardRow('c2', 6));
        };

        final first = await pull(null);
        expect(first.cards.map((c) => c.id), ['c1', 'c2']);
        expect(first.decks.single.name, 'old');

        final second = await pull(first.cursor);

        expect(second.decks.map((d) => d.name), ['renamed']);
      },
    );
  });
}
