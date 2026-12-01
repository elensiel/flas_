import 'package:drift/drift.dart';
import 'package:flas_/core/database/database.dart';
import 'package:uuid/uuid.dart';

class CardRepository {
  const CardRepository({required this.db});

  final AppDatabase db;

  static const _uuid = Uuid();
  int get _now => DateTime.now().millisecondsSinceEpoch;

  Stream<List<Flashcard>> watchCards(String deckId) =>
      (db.select(db.cards)
            ..where((c) => c.deckId.equals(deckId) & c.deletedAt.isNull())
            ..orderBy([(c) => .asc(c.position)]))
          .watch();

  Stream<int> watchCardCount(String deckId) {
    final count = db.cards.id.count();
    final query = db.selectOnly(db.cards)
      ..addColumns([count])
      ..where(db.cards.deckId.equals(deckId) & db.cards.deletedAt.isNull());
    return query.map((result) => result.read(count)!).watchSingle();
  }

  Future<String> createCard(
    String deckId, {
    required int position,
    String? termText,
    String? termImage,
    String? definitionText,
    String? definitionImage,
  }) async {
    final id = _uuid.v4();
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            id: id,
            deckId: deckId,
            position: position,
            termText: Value.absentIfNull(termText),
            termImage: Value.absentIfNull(termImage),
            definitionText: Value.absentIfNull(definitionText),
            definitionImage: Value.absentIfNull(definitionImage),
            updatedAt: _now,
          ),
        );
    return id;
  }

  Future<List<Flashcard>> readCards(String deckId) =>
      (db.select(db.cards)
            ..where((c) => c.deckId.equals(deckId) & c.deletedAt.isNull())
            ..orderBy([(c) => .asc(c.position)]))
          .get();

  Future<void> updateCard(
    String id, {
    required int position,
    String? termText,
    String? termImage,
    String? definitionText,
    String? definitionImage,
  }) =>
      (db.update(
        db.cards,
      )..where((c) => c.id.equals(id) & c.deletedAt.isNull())).write(
        CardsCompanion(
          position: Value(position),
          termText: Value(termText),
          termImage: Value(termImage),
          definitionText: Value(definitionText),
          definitionImage: Value(definitionImage),
          updatedAt: Value(_now),
          dirty: const Value(true),
        ),
      );

  Future<void> deleteCard(String id) async {
    final now = _now;
    await (db.update(
      db.cards,
    )..where((c) => c.id.equals(id) & c.deletedAt.isNull())).write(
      CardsCompanion(
        updatedAt: Value(now),
        deletedAt: Value(now),
        dirty: const Value(true),
      ),
    );
  }

  Future<void> reorderCards(List<Flashcard> ordered) => db.batch((b) {
    final now = _now;
    for (int i = 0; i < ordered.length; i++) {
      if (ordered[i].position == i) continue;
      b.update(
        db.cards,
        CardsCompanion(
          position: Value(i),
          updatedAt: Value(now),
          dirty: const Value(true),
        ),
        where: (c) => c.id.equals(ordered[i].id),
      );
    }
  });
}
