import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/sync/application/sync_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const userId = 'user-1';

  // Every field has a distinct value, so a swapped pair of fields fails.
  Deck deck({
    String? description = 'Basics',
    int updatedAt = 1700000000123,
    int? deletedAt,
    bool dirty = true,
  }) => Deck(
    id: 'd1',
    name: 'Spanish',
    description: description,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    dirty: dirty,
  );

  Flashcard card({
    String? termText = 'hola',
    String? termImage = 'term-hash',
    String? definitionText = 'hello',
    String? definitionImage = 'definition-hash',
    int updatedAt = 1700000000456,
    int? deletedAt,
    bool dirty = true,
  }) => Flashcard(
    id: 'c1',
    deckId: 'd1',
    position: 4,
    termText: termText,
    termImage: termImage,
    definitionText: definitionText,
    definitionImage: definitionImage,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    dirty: dirty,
  );

  // A row shaped like the server returns it: it also carries user_id and
  // synced_at, which the app does not store.
  Map<String, dynamic> deckRow({
    String? description = 'Basics',
    int updatedAt = 1700000000123,
    int? deletedAt,
  }) => {
    'user_id': userId,
    'id': 'd1',
    'name': 'Spanish',
    'description': description,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'synced_at': '2026-01-01T00:00:00+00:00',
  };

  Map<String, dynamic> cardRow({
    String? termText = 'hola',
    String? termImage = 'term-hash',
    String? definitionText = 'hello',
    String? definitionImage = 'definition-hash',
    int updatedAt = 1700000000456,
    int? deletedAt,
  }) => {
    'user_id': userId,
    'id': 'c1',
    'deck_id': 'd1',
    'position': 4,
    'term_text': termText,
    'term_image': termImage,
    'definition_text': definitionText,
    'definition_image': definitionImage,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'synced_at': '2026-01-01T00:00:00+00:00',
  };

  group('deckToJson', () {
    // The whole map is compared, so dirty and synced_at must stay out of it.
    // synced_at is set by the server and sending one would override it.
    test('sends exactly the stored columns plus the user id', () {
      expect(SyncMapper.deckToJson(deck(), userId), {
        'user_id': userId,
        'id': 'd1',
        'name': 'Spanish',
        'description': 'Basics',
        'updated_at': 1700000000123,
        'deleted_at': null,
      });
    });

    // A cleared description must overwrite the server value, so the key has
    // to be present with null instead of left out.
    test('a cleared description is sent as null', () {
      final json = SyncMapper.deckToJson(deck(description: null), userId);

      expect(json.containsKey('description'), isTrue);
      expect(json['description'], isNull);
    });

    test('a deleted deck carries its tombstone', () {
      final json = SyncMapper.deckToJson(
        deck(deletedAt: 1700000009999, updatedAt: 1700000009999),
        userId,
      );

      expect(json['deleted_at'], 1700000009999);
      expect(json['updated_at'], 1700000009999);
    });
  });

  group('cardToJson', () {
    test('sends exactly the stored columns plus the user id', () {
      expect(SyncMapper.cardToJson(card(), userId), {
        'user_id': userId,
        'id': 'c1',
        'deck_id': 'd1',
        'position': 4,
        'term_text': 'hola',
        'term_image': 'term-hash',
        'definition_text': 'hello',
        'definition_image': 'definition-hash',
        'updated_at': 1700000000456,
        'deleted_at': null,
      });
    });

    // Removing an image or clearing a side must reach the server.
    test('cleared text and images are sent as null', () {
      final json = SyncMapper.cardToJson(
        card(
          termText: null,
          termImage: null,
          definitionText: 'hello',
          definitionImage: null,
        ),
        userId,
      );

      for (final key in ['term_text', 'term_image', 'definition_image']) {
        expect(json.containsKey(key), isTrue, reason: key);
        expect(json[key], isNull, reason: key);
      }
      expect(json['definition_text'], 'hello');
    });

    test('a deleted card carries its tombstone', () {
      final json = SyncMapper.cardToJson(
        card(deletedAt: 1700000009999, updatedAt: 1700000009999),
        userId,
      );

      expect(json['deleted_at'], 1700000009999);
      expect(json['updated_at'], 1700000009999);
    });
  });

  group('deckFromJson', () {
    test('reads every column and ignores the server-only ones', () {
      expect(SyncMapper.deckFromJson(deckRow()), deck(dirty: false));
    });

    test('a pulled deck is never dirty', () {
      expect(SyncMapper.deckFromJson(deckRow()).dirty, isFalse);
    });

    test('a null description stays null', () {
      expect(
        SyncMapper.deckFromJson(deckRow(description: null)).description,
        isNull,
      );
    });

    test('a tombstone keeps its deletion time', () {
      final pulled = SyncMapper.deckFromJson(
        deckRow(deletedAt: 1700000009999, updatedAt: 1700000009999),
      );

      expect(pulled.deletedAt, 1700000009999);
      expect(pulled.updatedAt, 1700000009999);
    });
  });

  group('cardFromJson', () {
    test('reads every column and ignores the server-only ones', () {
      expect(SyncMapper.cardFromJson(cardRow()), card(dirty: false));
    });

    test('a pulled card is never dirty', () {
      expect(SyncMapper.cardFromJson(cardRow()).dirty, isFalse);
    });

    test('a card with an image on one side and text on the other', () {
      final pulled = SyncMapper.cardFromJson(
        cardRow(
          termText: null,
          termImage: 'term-hash',
          definitionText: 'a cat',
          definitionImage: null,
        ),
      );

      expect(pulled.termText, isNull);
      expect(pulled.termImage, 'term-hash');
      expect(pulled.definitionText, 'a cat');
      expect(pulled.definitionImage, isNull);
    });

    test('a tombstone keeps its deletion time', () {
      final pulled = SyncMapper.cardFromJson(
        cardRow(deletedAt: 1700000009999, updatedAt: 1700000009999),
      );

      expect(pulled.deletedAt, 1700000009999);
      expect(pulled.updatedAt, 1700000009999);
    });
  });
}
