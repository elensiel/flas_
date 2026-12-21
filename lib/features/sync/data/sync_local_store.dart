import 'package:drift/drift.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/sync/data/sync_state_store.dart';

class SyncLocalStore {
  SyncLocalStore(this.db) : _state = SyncStateStore(db);

  final AppDatabase db;
  final SyncStateStore _state;

  // Returns the paths of image files that belonged to the previous owner, so
  // the caller can delete them after the rows are gone.
  Future<List<String>> adoptOwner(String userId) => db.transaction(() async {
    final owner = await _state.owner();
    if (owner == userId) return const [];

    final stalePaths = <String>[];
    if (owner != null) {
      final media = await db.select(db.mediaFiles).get();
      stalePaths.addAll(media.map((m) => m.path));
      await db.delete(db.cards).go();
      await db.delete(db.decks).go();
      await db.delete(db.mediaFiles).go();
      await _state.clearCursor();
    }
    await _state.setOwner(userId);
    return stalePaths;
  });

  Future<List<Deck>> dirtyDecks() =>
      (db.select(db.decks)..where((d) => d.dirty.equals(true))).get();

  Future<List<Flashcard>> dirtyCards() =>
      (db.select(db.cards)..where((c) => c.dirty.equals(true))).get();

  // A row is only marked clean if its updatedAt still matches what was
  // pushed, so an edit made during the push stays dirty.
  Future<void> markClean({
    required List<Deck> decks,
    required List<Flashcard> cards,
  }) => db.transaction(() async {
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
  });

  // Rows and cursor are written together, so a failure leaves the cursor
  // where it was and the same rows are fetched again next time.
  Future<void> applyPull({
    required List<Deck> decks,
    required List<Flashcard> cards,
    required String? cursor,
  }) => db.transaction(() async {
    for (final d in decks) {
      await _applyDeck(d);
    }
    for (final c in cards) {
      await _applyCard(c);
    }
    if (cursor != null) await _writeCursor(cursor);
  });

  Future<String?> readCursor() async => _state.cursor();

  Future<Set<String>> liveImageHashes() async {
    final cards = await (db.select(
      db.cards,
    )..where((c) => c.deletedAt.isNull())).get();
    return {
      for (final c in cards) ...[?c.termImage, ?c.definitionImage],
    };
  }

  Future<void> _applyDeck(Deck remote) async {
    final local = await (db.select(
      db.decks,
    )..where((d) => d.id.equals(remote.id))).getSingleOrNull();
    if (local != null && local.dirty) return;

    await db.into(db.decks).insertOnConflictUpdate(remote.toCompanion(false));
  }

  Future<void> _applyCard(Flashcard remote) async {
    final local = await (db.select(
      db.cards,
    )..where((c) => c.id.equals(remote.id))).getSingleOrNull();
    if (local != null && local.dirty) return;

    await db.into(db.cards).insertOnConflictUpdate(remote.toCompanion(false));
  }

  Future<void> _writeCursor(String value) => _state.setCursor(value);
}
