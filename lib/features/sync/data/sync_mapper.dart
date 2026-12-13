import 'package:flas_/core/database/database.dart';

class SyncMapper {
  const SyncMapper._();

  static Map<String, Object?> deckToJson(Deck d, String userId) => {
    'user_id': userId,
    'id': d.id,
    'name': d.name,
    'description': d.description,
    'updated_at': d.updatedAt,
    'deleted_at': d.deletedAt,
  };

  static Map<String, Object?> cardToJson(Flashcard c, String userId) => {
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
  };

  static Deck deckFromJson(Map<String, dynamic> r) => Deck(
    id: r['id'] as String,
    name: r['name'] as String,
    description: r['description'] as String?,
    updatedAt: r['updated_at'] as int,
    deletedAt: r['deleted_at'] as int?,
    dirty: false,
  );

  static Flashcard cardFromJson(Map<String, dynamic> r) => Flashcard(
    id: r['id'] as String,
    deckId: r['deck_id'] as String,
    position: r['position'] as int,
    termText: r['term_text'] as String?,
    termImage: r['term_image'] as String?,
    definitionText: r['definition_text'] as String?,
    definitionImage: r['definition_image'] as String?,
    updatedAt: r['updated_at'] as int,
    deletedAt: r['deleted_at'] as int?,
    dirty: false,
  );
}
