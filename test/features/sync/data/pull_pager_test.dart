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

Json cardRow(String id, int second, {String deckId = 'd1'}) => {
  'id': id,
  'deck_id': deckId,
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
  void Function()? onFetch;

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
    onFetch?.call();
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

  List<String> cids(int count) => [for (var i = 0; i < count; i++) cid(i)];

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

    test('a table with nothing new keeps its position', () async {
      server.put('decks', deckRow('d1', 1));
      server.put('cards', cardRow('c1', 1));
      final first = await pull(null);

      server.put('cards', cardRow('c2', 2));
      final second = await pull(first.cursor);
      final third = await pull(second.cursor);

      expect(third.decks, isEmpty);
      expect(third.cards, isEmpty);
    });
  });

  group('paging', () {
    test('a table larger than a page arrives in full and in order', () async {
      for (var i = 0; i < 25; i++) {
        server.put('cards', cardRow(cid(i), i + 1));
      }

      final batch = await pull(null);

      expect(batch.cards.map((c) => c.id), cids(25));
    });

    test('a trailing empty page does not lose the position', () async {
      for (var i = 0; i < 20; i++) {
        server.put('cards', cardRow(cid(i), i + 1));
      }

      final first = await pull(null);
      final second = await pull(first.cursor);

      expect(first.cards, hasLength(20));
      expect(second.cards, isEmpty);
    });

    // One bulk push, such as a deck built offline, gets one timestamp for
    // every row in it.
    test('rows sharing a timestamp across pages all arrive', () async {
      for (var i = 0; i < 25; i++) {
        server.put('cards', cardRow(cid(i), 1));
      }

      final first = await pull(null);
      server.put('cards', cardRow('c100', 2));
      final second = await pull(first.cursor);

      expect(first.cards.map((c) => c.id), cids(25));
      expect(second.cards.map((c) => c.id), ['c100']);
    });

    test('a connection lost between pages fails the whole pull', () async {
      for (var i = 0; i < 25; i++) {
        server.put('cards', cardRow(cid(i), i + 1));
      }
      var calls = 0;
      server.onFetch = () {
        if (++calls == 3) throw StateError('offline');
      };

      await expectLater(pull(null), throwsA(isA<StateError>()));
    });
  });

  group('another device writing during a pull', () {
    test("a row older than the other table's newest is not skipped", () async {
      server.put('cards', cardRow('c1', 1));
      server.put('decks', deckRow('d1', 30));
      final first = await pull(null);

      server.put('cards', cardRow('c2', 10));
      final second = await pull(first.cursor);

      expect(second.cards.map((c) => c.id), ['c2']);
    });

    test('a deck renamed between the two queries is not lost', () async {
      server.put('decks', deckRow('d1', 1, name: 'old'));
      server.put('cards', cardRow('c1', 1));
      var calls = 0;
      server.onFetch = () {
        if (++calls != 2) return;
        server.put('decks', deckRow('d1', 5, name: 'renamed'));
        server.put('cards', cardRow('c2', 6));
      };

      final first = await pull(null);
      final second = await pull(first.cursor);

      expect(
        [...first.decks, ...second.decks].map((d) => d.name),
        contains('renamed'),
      );
    });

    // A card without its deck makes applyPull fail and roll back.
    test('a card never arrives ahead of its new deck', () async {
      server.put('decks', deckRow('d1', 1));
      server.put('cards', cardRow('c1', 1));
      var calls = 0;
      server.onFetch = () {
        if (++calls != 2) return;
        server.put('decks', deckRow('d2', 5));
        server.put('cards', cardRow('c2', 6, deckId: 'd2'));
      };

      final batch = await pull(null);

      final deckIds = batch.decks.map((d) => d.id).toSet();
      expect(batch.cards.map((c) => c.deckId), everyElement(isIn(deckIds)));
    });
  });
}
