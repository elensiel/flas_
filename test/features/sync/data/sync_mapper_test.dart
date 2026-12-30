import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/sync/data/sync_mapper.dart';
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

  group('push', () {
    test('a deck sends its columns and the user id, not dirty', () {
      expect(SyncMapper.deckToJson(deck(), userId), {
        'user_id': userId,
        'id': 'd1',
        'name': 'Spanish',
        'description': 'Basics',
        'updated_at': 1700000000123,
        'deleted_at': null,
      });
    });

    test('a card sends its columns and the user id, not dirty', () {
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

    // A missing key would leave the old value on the server.
    test('a cleared description is sent as null', () {
      final json = SyncMapper.deckToJson(deck(description: null), userId);

      expect(json, containsPair('description', null));
    });

    test('cleared text and images are sent as null', () {
      final json = SyncMapper.cardToJson(
        card(termText: null, termImage: null, definitionImage: null),
        userId,
      );

      expect(json, containsPair('term_text', null));
      expect(json, containsPair('term_image', null));
      expect(json, containsPair('definition_image', null));
    });

    test('a deck deleted offline sends its tombstone', () {
      final json = SyncMapper.deckToJson(
        deck(deletedAt: 1700000009999),
        userId,
      );

      expect(json['deleted_at'], 1700000009999);
    });

    test('a card deleted offline sends its tombstone', () {
      final json = SyncMapper.cardToJson(
        card(deletedAt: 1700000009999),
        userId,
      );

      expect(json['deleted_at'], 1700000009999);
    });
  });

  group('pull', () {
    test('a deck row becomes a clean deck', () {
      expect(SyncMapper.deckFromJson(deckRow()), deck(dirty: false));
    });

    test('a card row becomes a clean card', () {
      expect(SyncMapper.cardFromJson(cardRow()), card(dirty: false));
    });

    test('a deck without a description is accepted', () {
      final pulled = SyncMapper.deckFromJson(deckRow(description: null));

      expect(pulled.description, isNull);
    });

    test('a card with null columns is accepted', () {
      final pulled = SyncMapper.cardFromJson(
        cardRow(termText: null, definitionImage: null),
      );

      expect(pulled.termText, isNull);
      expect(pulled.definitionImage, isNull);
    });

    test('a deck tombstone keeps its deletion time', () {
      final pulled = SyncMapper.deckFromJson(deckRow(deletedAt: 1700000009999));

      expect(pulled.deletedAt, 1700000009999);
    });

    test('a card tombstone keeps its deletion time', () {
      final pulled = SyncMapper.cardFromJson(cardRow(deletedAt: 1700000009999));

      expect(pulled.deletedAt, 1700000009999);
    });
  });
}
