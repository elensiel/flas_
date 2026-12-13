import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/sync/data/pull_pager.dart';
import 'package:flas_/features/sync/data/sync_mapper.dart';
import 'package:flas_/features/sync/domain/pull_cursor.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
}
