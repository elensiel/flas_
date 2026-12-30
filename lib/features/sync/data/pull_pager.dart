import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/sync/data/sync_mapper.dart';
import 'package:flas_/features/sync/domain/pull_cursor.dart';

class PullBatch {
  const PullBatch({
    required this.decks,
    required this.cards,
    required this.cursor,
  });

  final List<Deck> decks;
  final List<Flashcard> cards;
  final String? cursor;
}

typedef FetchPage = Future<List<Map<String, dynamic>>> Function(
  String table,
  PullPosition? after,
  int limit,
);

Future<PullBatch> pullAll(
  FetchPage fetch,
  String? cursor, {
  int pageSize = 1000,
}) async {
  final start = decodeCursor(cursor);
  // A deck is pushed before its cards, so querying decks last always includes
  // the deck of any fetched card.
  final cards = await _drain(fetch, 'cards', start['cards'], pageSize);
  final decks = await _drain(fetch, 'decks', start['decks'], pageSize);

  return PullBatch(
    decks: decks.rows.map(SyncMapper.deckFromJson).toList(),
    cards: cards.rows.map(SyncMapper.cardFromJson).toList(),
    cursor: encodeCursor({'decks': ?decks.last, 'cards': ?cards.last}),
  );
}

Future<({List<Map<String, dynamic>> rows, PullPosition? last})> _drain(
  FetchPage fetch,
  String table,
  PullPosition? after,
  int pageSize,
) async {
  final rows = <Map<String, dynamic>>[];
  PullPosition? last = after;
  while (true) {
    final page = await fetch(table, last, pageSize);
    rows.addAll(page);
    if (page.isNotEmpty) {
      last = (
        syncedAt: page.last['synced_at'] as String,
        id: page.last['id'] as String,
      );
    }
    if (page.length < pageSize) return (rows: rows, last: last);
  }
}
