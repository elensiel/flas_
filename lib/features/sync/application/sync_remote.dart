import 'dart:convert';
import 'dart:io';

import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/sync/application/sync_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

typedef PullPosition = ({String syncedAt, String id});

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
  final start = _decodeCursor(cursor);
  final decks = await _drain(fetch, 'decks', start['decks'], pageSize);
  final cards = await _drain(fetch, 'cards', start['cards'], pageSize);

  return PullBatch(
    decks: decks.rows.map(SyncMapper.deckFromJson).toList(),
    cards: cards.rows.map(SyncMapper.cardFromJson).toList(),
    cursor: _encodeCursor({'decks': ?decks.last, 'cards': ?cards.last}),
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

Map<String, PullPosition> _decodeCursor(String? cursor) {
  if (cursor == null) return {};
  try {
    final json = jsonDecode(cursor) as Map<String, dynamic>;
    return {
      for (final e in json.entries)
        e.key: (syncedAt: e.value['at'] as String, id: e.value['id'] as String),
    };
  } catch (_) {
    return {};
  }
}

String? _encodeCursor(Map<String, PullPosition> positions) => positions.isEmpty
    ? null
    : jsonEncode({
        for (final e in positions.entries)
          e.key: {'at': e.value.syncedAt, 'id': e.value.id},
      });

class SyncRemote {
  const SyncRemote(this._client);

  final SupabaseClient _client;

  bool get isSignedIn => _client.auth.currentUser != null;
  String get userId => _client.auth.currentUser!.id;

  Future<void> pushDecks(List<Deck> decks) async {
    await _client.from('decks').upsert([
      for (final d in decks) SyncMapper.deckToJson(d, userId),
    ], onConflict: 'user_id,id');
  }

  Future<void> pushCards(List<Flashcard> cards) async {
    await _client.from('cards').upsert([
      for (final c in cards) SyncMapper.cardToJson(c, userId),
    ], onConflict: 'user_id,id');
  }

  Future<PullBatch> pull(String? cursor) => pullAll(_fetchPage, cursor);

  Future<List<Map<String, dynamic>>> _fetchPage(
    String table,
    PullPosition? after,
    int limit,
  ) async {
    final query = _client.from(table).select();
    final filtered = after == null
        ? query
        : query.or(
            'synced_at.gt.${after.syncedAt},'
            'and(synced_at.eq.${after.syncedAt},id.gt.${after.id})',
          );
    return await filtered.order('synced_at').order('id').limit(limit);
  }

  Future<void> uploadImage(String hash, File file) async => await _client
      .storage
      .from('media')
      .upload(
        '$userId/$hash',
        file,
        fileOptions: const FileOptions(upsert: true),
      );

  Future<List<int>> downloadImage(String hash) =>
      _client.storage.from('media').download('$userId/$hash');
}
