// Place at: test/features/decks/data/card_repository_adversarial_test.dart
//
// Assumes deleteCard only tombstones cards that are not already deleted:
//   db.update(db.cards)..where((c) => c.id.equals(id) & c.deletedAt.isNull())
//
// reorderCards is not covered because nothing calls it today.

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late CardRepository repo;
  late DeckRepository deckRepo;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = CardRepository(db: db);
    deckRepo = DeckRepository(db: db);
  });

  tearDown(() => db.close());

  // ---------------------------------------------------------------- helpers

  // Timestamps are milliseconds, so wait a little to get distinct values.
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  Future<Flashcard> rawCard(String id) =>
      (db.select(db.cards)..where((c) => c.id.equals(id))).getSingle();

  Future<void> markAllClean() async {
    await db.update(db.decks).write(const DecksCompanion(dirty: Value(false)));
    await db.update(db.cards).write(const CardsCompanion(dirty: Value(false)));
  }

  Future<String> seedDeck([String name = 'Deck']) =>
      deckRepo.createDeck(name, null);

  Future<String> seedCard(
    String deckId, {
    int position = 0,
    String? term,
    String? definition,
  }) => repo.createCard(
    deckId,
    position: position,
    termText: term ?? 't$position',
    definitionText: definition ?? 'd$position',
  );

  // -------------------------------------------------------------- createCard

  group('createCard', () {
    test(
      'stores a live, dirty card with all fields and a fresh timestamp',
      () async {
        final deckId = await seedDeck();

        final before = DateTime.now().millisecondsSinceEpoch;
        final id = await repo.createCard(
          deckId,
          position: 3,
          termText: 'term',
          termImage: 'term-hash',
          definitionText: 'definition',
          definitionImage: 'definition-hash',
        );
        final after = DateTime.now().millisecondsSinceEpoch;

        final card = await rawCard(id);
        expect(card.deckId, deckId);
        expect(card.position, 3);
        expect(card.termText, 'term');
        expect(card.termImage, 'term-hash');
        expect(card.definitionText, 'definition');
        expect(card.definitionImage, 'definition-hash');
        expect(card.deletedAt, isNull);
        expect(card.dirty, isTrue);
        expect(card.updatedAt, inInclusiveRange(before, after));
      },
    );

    test('stores omitted fields as null', () async {
      final deckId = await seedDeck();
      final id = await repo.createCard(deckId, position: 0);

      final card = await rawCard(id);
      expect(card.termText, isNull);
      expect(card.termImage, isNull);
      expect(card.definitionText, isNull);
      expect(card.definitionImage, isNull);
    });

    test('generates unique ids', () async {
      final deckId = await seedDeck();
      final ids = <String>{};
      for (var i = 0; i < 50; i++) {
        ids.add(await seedCard(deckId, position: i));
      }
      expect(ids, hasLength(50));
    });

    test('round-trips hostile strings in term and definition', () async {
      final deckId = await seedDeck();
      final strings = [
        "Robert'); DROP TABLE cards;--",
        '" OR 1=1 --',
        '%_\\',
        '\u202Eright-to-left override',
        '\u{1F600}\u{1F468}\u200D\u{1F469}\u200D\u{1F467}',
        'line1\nline2\r\n\ttabbed',
      ];

      for (var i = 0; i < strings.length; i++) {
        final id = await repo.createCard(
          deckId,
          position: i,
          termText: strings[i],
          definitionText: strings[i],
        );
        final card = await rawCard(id);
        expect(card.termText, strings[i]);
        expect(card.definitionText, strings[i]);
      }
    });
  });

  // --------------------------------------------------------------- readCards

  group('readCards', () {
    test(
      'returns cards ordered by position regardless of insert order',
      () async {
        final deckId = await seedDeck();
        await seedCard(deckId, position: 2, term: 'c');
        await seedCard(deckId, position: 0, term: 'a');
        await seedCard(deckId, position: 1, term: 'b');

        final cards = await repo.readCards(deckId);
        expect(cards.map((c) => c.termText), ['a', 'b', 'c']);
      },
    );

    test('only returns cards of the requested deck', () async {
      final a = await seedDeck('A');
      final b = await seedDeck('B');
      await seedCard(a, term: 'in A');
      await seedCard(b, term: 'in B');

      expect((await repo.readCards(a)).map((c) => c.termText), ['in A']);
      expect((await repo.readCards(b)).map((c) => c.termText), ['in B']);
    });

    test('excludes soft-deleted cards', () async {
      final deckId = await seedDeck();
      final gone = await seedCard(deckId, position: 0, term: 'gone');
      await seedCard(deckId, position: 1, term: 'kept');

      await repo.deleteCard(gone);

      expect((await repo.readCards(deckId)).map((c) => c.termText), ['kept']);
    });

    test('returns an empty list for a deck with no cards', () async {
      final deckId = await seedDeck();
      expect(await repo.readCards(deckId), isEmpty);
    });
  });

  // -------------------------------------------------------------- updateCard

  group('updateCard', () {
    test('changes content and position, bumps updatedAt, sets dirty', () async {
      final deckId = await seedDeck();
      final id = await seedCard(deckId, position: 0);
      await markAllClean();
      final before = await rawCard(id);

      await tick();
      await repo.updateCard(
        id,
        position: 4,
        termText: 'new term',
        termImage: 'new-term-hash',
        definitionText: 'new definition',
        definitionImage: 'new-definition-hash',
      );

      final after = await rawCard(id);
      expect(after.position, 4);
      expect(after.termText, 'new term');
      expect(after.termImage, 'new-term-hash');
      expect(after.definitionText, 'new definition');
      expect(after.definitionImage, 'new-definition-hash');
      expect(after.updatedAt, greaterThan(before.updatedAt));
      expect(after.dirty, isTrue);
      expect(after.deckId, deckId);
    });

    test('omitted fields are cleared to null, not left unchanged', () async {
      final deckId = await seedDeck();
      final id = await repo.createCard(
        deckId,
        position: 0,
        termText: 'term',
        termImage: 'term-hash',
        definitionText: 'definition',
        definitionImage: 'definition-hash',
      );

      await repo.updateCard(id, position: 0, termText: 'only term');

      final card = await rawCard(id);
      expect(card.termText, 'only term');
      expect(card.termImage, isNull);
      expect(card.definitionText, isNull);
      expect(card.definitionImage, isNull);
    });

    test('only touches the target card', () async {
      final deckId = await seedDeck();
      final a = await seedCard(deckId, position: 0, term: 'a');
      final b = await seedCard(deckId, position: 1, term: 'b');
      await markAllClean();
      final bBefore = await rawCard(b);

      await tick();
      await repo.updateCard(a, position: 0, termText: 'a2');

      final bAfter = await rawCard(b);
      expect(bAfter.termText, 'b');
      expect(bAfter.updatedAt, bBefore.updatedAt);
      expect(bAfter.dirty, isFalse);
    });

    // Sync scenario: the card was deleted elsewhere while an edit was open.
    test('does not modify or resurrect a soft-deleted card', () async {
      final deckId = await seedDeck();
      final id = await seedCard(deckId, term: 'original');
      await repo.deleteCard(id);
      final before = await rawCard(id);

      await tick();
      await repo.updateCard(id, position: 9, termText: 'zombie');

      final after = await rawCard(id);
      expect(after.termText, 'original');
      expect(after.position, before.position);
      expect(after.deletedAt, before.deletedAt);
      expect(after.updatedAt, before.updatedAt);
      expect(await repo.readCards(deckId), isEmpty);
    });
  });

  // -------------------------------------------------------------- deleteCard

  group('deleteCard', () {
    test('soft-deletes the card and keeps the row', () async {
      final deckId = await seedDeck();
      final id = await seedCard(deckId);
      await markAllClean();

      await repo.deleteCard(id);

      final card = await rawCard(id);
      expect(card.deletedAt, isNotNull);
      expect(card.updatedAt, card.deletedAt);
      expect(card.dirty, isTrue);
    });

    test('only touches the target card', () async {
      final deckId = await seedDeck();
      final a = await seedCard(deckId, position: 0);
      final b = await seedCard(deckId, position: 1);
      await markAllClean();
      final bBefore = await rawCard(b);

      await tick();
      await repo.deleteCard(a);

      final bAfter = await rawCard(b);
      expect(bAfter.deletedAt, isNull);
      expect(bAfter.updatedAt, bBefore.updatedAt);
      expect(bAfter.dirty, isFalse);
    });

    test(
      'deleting twice keeps the original tombstone and stays clean',
      () async {
        final deckId = await seedDeck();
        final id = await seedCard(deckId);

        await repo.deleteCard(id);
        final first = await rawCard(id);
        await markAllClean(); // a sync pushed the tombstone

        await tick();
        await repo.deleteCard(id);

        final second = await rawCard(id);
        expect(second.deletedAt, first.deletedAt);
        expect(second.updatedAt, first.updatedAt);
        expect(second.dirty, isFalse);
      },
    );
  });

  // -------------------------------------------------------------- watchCards

  group('watchCards', () {
    test('excludes soft-deleted cards and orders by position', () async {
      final deckId = await seedDeck();
      await seedCard(deckId, position: 2, term: 'c');
      final gone = await seedCard(deckId, position: 1, term: 'gone');
      await seedCard(deckId, position: 0, term: 'a');
      await repo.deleteCard(gone);

      final cards = await repo.watchCards(deckId).first;
      expect(cards.map((c) => c.termText), ['a', 'c']);
    });

    test('emits again after create, move, edit and delete', () async {
      final deckId = await seedDeck();
      final emissions = <List<String?>>[];
      final sub = repo
          .watchCards(deckId)
          .map((cards) => cards.map((c) => c.termText).toList())
          .listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, isEmpty);

      final a = await seedCard(deckId, position: 0, term: 'a');
      await pumpEventQueue();
      expect(emissions.last, ['a']);

      final b = await seedCard(deckId, position: 1, term: 'b');
      await pumpEventQueue();
      expect(emissions.last, ['a', 'b']);

      await repo.updateCard(a, position: 2, termText: 'a');
      await pumpEventQueue();
      expect(emissions.last, ['b', 'a']);

      await repo.updateCard(b, position: 1, termText: 'b2');
      await pumpEventQueue();
      expect(emissions.last, ['b2', 'a']);

      await repo.deleteCard(b);
      await pumpEventQueue();
      expect(emissions.last, ['a']);

      await sub.cancel();
    });

    test('goes empty when the whole deck is deleted', () async {
      final deckId = await seedDeck();
      await seedCard(deckId, position: 0);
      await seedCard(deckId, position: 1);

      final emissions = <int>[];
      final sub = repo
          .watchCards(deckId)
          .map((cards) => cards.length)
          .listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, 2);

      await deckRepo.deleteDeck(deckId);
      await pumpEventQueue();
      expect(emissions.last, 0);

      await sub.cancel();
    });
  });

  // ----------------------------------------------------------- watchCardCount

  group('watchCardCount', () {
    test('is zero for a deck with no cards', () async {
      final deckId = await seedDeck();
      expect(await repo.watchCardCount(deckId).first, 0);
    });

    test('counts only live cards of the requested deck', () async {
      final a = await seedDeck('A');
      final b = await seedDeck('B');
      await seedCard(a, position: 0);
      await seedCard(a, position: 1);
      final gone = await seedCard(a, position: 2);
      await seedCard(b, position: 0);
      await repo.deleteCard(gone);

      expect(await repo.watchCardCount(a).first, 2);
      expect(await repo.watchCardCount(b).first, 1);
    });

    test('emits again after create and delete', () async {
      final deckId = await seedDeck();
      final emissions = <int>[];
      final sub = repo.watchCardCount(deckId).listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, 0);

      final a = await seedCard(deckId, position: 0);
      await pumpEventQueue();
      expect(emissions.last, 1);

      await seedCard(deckId, position: 1);
      await pumpEventQueue();
      expect(emissions.last, 2);

      await repo.deleteCard(a);
      await pumpEventQueue();
      expect(emissions.last, 1);

      await sub.cancel();
    });

    test('drops to zero when the deck is deleted', () async {
      final deckId = await seedDeck();
      await seedCard(deckId, position: 0);
      await seedCard(deckId, position: 1);

      final emissions = <int>[];
      final sub = repo.watchCardCount(deckId).listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, 2);

      await deckRepo.deleteDeck(deckId);
      await pumpEventQueue();
      expect(emissions.last, 0);

      await sub.cancel();
    });
  });
}
