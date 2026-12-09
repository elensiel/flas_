import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/media/data/media_store.dart';
import 'package:logging/logging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _logger = Logger('SyncService');

class SyncService {
  SyncService({required this.db, required this.client, required this.media});

  final AppDatabase db;
  final SupabaseClient client;
  final MediaStore media;

  Future<void>? _current;
  bool _queued = false;

  Future<void> sync() async {
    if (client.auth.currentUser == null) return Future.value();

    final running = _current;
    if (running != null) {
      _queued = true;
      return running;
    }

    final run = _drain().whenComplete(() => _current = null);
    _current = run;
    return run;
  }

  Future<void> trigger() async {
    try {
      await sync();
    } catch (e, st) {
      _logger.warning('Background sync failed.', e, st);
    }
  }

  Future<void> _drain() async {
    do {
      _queued = false;
      await _uploadMedia();
      await _push();
      await _pull();
      await _downloadMedia();
    } while (_queued);
  }

  Future<void> _push() async {
    final userId = client.auth.currentUser!.id;

    final decks = await (db.select(
      db.decks,
    )..where((d) => d.dirty.equals(true))).get();
    final cards = await (db.select(
      db.cards,
    )..where((c) => c.dirty.equals(true))).get();

    if (decks.isNotEmpty) {
      await client.from('decks').upsert([
        for (final d in decks)
          {
            'user_id': userId,
            'id': d.id,
            'name': d.name,
            'description': d.description,
            'updated_at': d.updatedAt,
            'deleted_at': d.deletedAt,
          },
      ], onConflict: 'user_id,id');
    }
    if (cards.isNotEmpty) {
      await client.from('cards').upsert([
        for (final c in cards)
          {
            'user_id': userId,
            'id': c.id,
            'deck_id': c.deckId,
            'position': c.position,
            'term_text': c.termText,
            'term_image': c.termImage,
            'definition_text': c.definitionText,
            'definition_image': c.definitionImage,
            'updated_at': c.updatedAt,
            'deleted_at': c.deletedAt,
          },
      ], onConflict: 'user_id,id');
    }

    for (final d in decks) {
      await (db.update(db.decks)
            ..where((r) => r.id.equals(d.id) & r.updatedAt.equals(d.updatedAt)))
          .write(const DecksCompanion(dirty: Value(false)));
    }
    for (final c in cards) {
      await (db.update(db.cards)
            ..where((r) => r.id.equals(c.id) & r.updatedAt.equals(c.updatedAt)))
          .write(const CardsCompanion(dirty: Value(false)));
    }
  }

  Future<void> _pull() async {
    final cursor = await _readCursor();
    final decks = await _fetch('decks', cursor);
    final cards = await _fetch('cards', cursor);

    String? latest = cursor;
    for (final row in [...decks, ...cards]) {
      final at = row['synced_at'] as String;
      if (latest == null || DateTime.parse(at).isAfter(.parse(latest))) {
        latest = at;
      }
    }

    await db.transaction(() async {
      for (final d in decks) {
        await _applyDeck(d);
      }
      for (final c in cards) {
        await _applyCard(c);
      }
      if (latest != null) await _writeCursor(latest);
    });
  }

  Future<List<Map<String, dynamic>>> _fetch(String table, String? cursor) {
    final query = client.from(table).select();
    return (cursor == null ? query : query.gt('synced_at', cursor)).order(
      'synced_at',
    );
  }

  Future<void> _applyDeck(Map<String, dynamic> r) async {
    final id = r['id'] as String;
    final local = await (db.select(
      db.decks,
    )..where((d) => d.id.equals(id))).getSingleOrNull();
    if (local != null && local.dirty) return;

    await db
        .into(db.decks)
        .insertOnConflictUpdate(
          DecksCompanion.insert(
            id: id,
            name: r['name'] as String,
            description: Value(r['description'] as String?),
            updatedAt: r['updated_at'] as int,
            deletedAt: Value(r['deleted_at'] as int?),
            dirty: const Value(false),
          ),
        );
  }

  Future<void> _applyCard(Map<String, dynamic> r) async {
    final id = r['id'] as String;
    final local = await (db.select(
      db.cards,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (local != null && local.dirty) return;

    await db
        .into(db.cards)
        .insertOnConflictUpdate(
          CardsCompanion.insert(
            id: id,
            deckId: r['deck_id'] as String,
            position: r['position'] as int,
            termText: Value(r['term_text'] as String?),
            termImage: Value(r['term_image'] as String?),
            definitionText: Value(r['definition_text'] as String?),
            definitionImage: Value(r['definition_image'] as String?),
            updatedAt: r['updated_at'] as int,
            deletedAt: Value(r['deleted_at'] as int?),
            dirty: const Value(false),
          ),
        );
  }

  Future<String?> _readCursor() async {
    final row = await (db.select(
      db.syncState,
    )..where((s) => s.key.equals('cursor'))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _writeCursor(String value) => db
      .into(db.syncState)
      .insertOnConflictUpdate(
        SyncStateCompanion.insert(key: 'cursor', value: value),
      );

  Future<void> _uploadMedia() async {
    final userId = client.auth.currentUser!.id;

    for (final m in await media.pendingUploads()) {
      final file = File(m.path);
      if (!await file.exists()) continue;

      await client.storage
          .from('media')
          .upload(
            '$userId/${m.hash}',
            file,
            fileOptions: const FileOptions(upsert: true),
          );
      await media.markUploaded(m.hash);
    }
  }

  Future<void> _downloadMedia() async {
    final userId = client.auth.currentUser!.id;

    final cards = await (db.select(
      db.cards,
    )..where((c) => c.deletedAt.isNull())).get();

    final hashes = {
      for (final c in cards) ...[c.termImage, c.definitionImage],
    }..remove(null);

    for (final hash in hashes) {
      if (await media.file(hash!) != null) return;

      final bytes = await client.storage
          .from('media')
          .download('$userId/$hash');
      await media.saveBytes(hash, bytes);
    }
  }
}
