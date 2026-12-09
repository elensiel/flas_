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

  Future<PullBatch> pull(String? cursor) async {
    final decks = await _fetch('decks', cursor);
    final cards = await _fetch('cards', cursor);

    String? latest = cursor;
    for (final row in [...decks, ...cards]) {
      final at = row['synced_at'] as String;
      if (latest == null || DateTime.parse(at).isAfter(.parse(latest))) {
        latest = at;
      }
    }

    return PullBatch(
      decks: decks.map(SyncMapper.deckFromJson).toList(),
      cards: cards.map(SyncMapper.cardFromJson).toList(),
      cursor: latest,
    );
  }

  Future<List<Map<String, dynamic>>> _fetch(
    String table,
    String? cursor,
  ) async {
    final query = _client.from(table).select();
    return await (cursor == null ? query : query.gt('synced_at', cursor)).order(
      'synced_at',
    );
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
