import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DeckRepository repo;
  late CardRepository cardRepo;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = DeckRepository(db: db);
    cardRepo = CardRepository(db: db);
  });

  tearDown(() => db.close());

  // ---------------------------------------------------------------- helpers

  // Timestamps are milliseconds, so wait a little to get distinct values.
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  Future<Deck> rawDeck(String id) =>
      (db.select(db.decks)..where((d) => d.id.equals(id))).getSingle();

  Future<Flashcard> rawCard(String id) =>
      (db.select(db.cards)..where((c) => c.id.equals(id))).getSingle();

  Future<void> markAllClean() async {
    await db.update(db.decks).write(const DecksCompanion(dirty: Value(false)));
    await db.update(db.cards).write(const CardsCompanion(dirty: Value(false)));
  }

  Future<String> seedCard(String deckId, {int position = 0}) =>
      cardRepo.createCard(
        deckId,
        position: position,
        termText: 't$position',
        definitionText: 'd$position',
      );

  // ------------------------------------------------------------- createDeck

  group('createDeck', () {
    test('stores a live, dirty deck with a fresh timestamp', () async {
      final before = DateTime.now().millisecondsSinceEpoch;
      final id = await repo.createDeck('Spanish', 'Basics');
      final after = DateTime.now().millisecondsSinceEpoch;

      final deck = await rawDeck(id);
      expect(deck.name, 'Spanish');
      expect(deck.description, 'Basics');
      expect(deck.deletedAt, isNull);
      expect(deck.dirty, isTrue);
      expect(deck.updatedAt, inInclusiveRange(before, after));
    });

    test('stores a null description as null', () async {
      final id = await repo.createDeck('No description', null);
      expect((await rawDeck(id)).description, isNull);
    });

    test('generates unique ids', () async {
      final ids = <String>{};
      for (var i = 0; i < 50; i++) {
        ids.add(await repo.createDeck('deck $i', null));
      }
      expect(ids, hasLength(50));
      expect(await db.select(db.decks).get(), hasLength(50));
    });

    test('round-trips hostile strings in name and description', () async {
      final strings = [
        "Robert'); DROP TABLE decks;--",
        '" OR 1=1 --',
        '%_\\',
        '\u202Eright-to-left override',
        '\u{1F600}\u{1F468}\u200D\u{1F469}\u200D\u{1F467}',
        'line1\nline2\r\n\ttabbed',
      ];

      for (final s in strings) {
        final id = await repo.createDeck(s, s);
        final deck = await rawDeck(id);
        expect(deck.name, s);
        expect(deck.description, s);
      }
      expect(await db.select(db.decks).get(), hasLength(strings.length));
    });
  });

  // --------------------------------------------------------------- readDeck

  group('readDeck', () {
    test('returns a live deck', () async {
      final id = await repo.createDeck('A', null);
      expect((await repo.readDeck(id))?.name, 'A');
    });

    test('returns null for an unknown id', () async {
      expect(await repo.readDeck('no-such-deck'), isNull);
    });

    test('returns null for a soft-deleted deck', () async {
      final id = await repo.createDeck('A', null);
      await repo.deleteDeck(id);
      expect(await repo.readDeck(id), isNull);
    });
  });

  // ------------------------------------------------------------- updateDeck

  group('updateDeck', () {
    test('changes name and description and bumps updatedAt', () async {
      final id = await repo.createDeck('Old', 'old description');
      final before = await rawDeck(id);

      await tick();
      await repo.updateDeck(id, 'New', 'new description');

      final after = await rawDeck(id);
      expect(after.name, 'New');
      expect(after.description, 'new description');
      expect(after.updatedAt, greaterThan(before.updatedAt));
    });

    test('marks a clean deck dirty again', () async {
      final id = await repo.createDeck('A', null);
      await markAllClean();
      expect((await rawDeck(id)).dirty, isFalse);

      await repo.updateDeck(id, 'B', null);

      expect((await rawDeck(id)).dirty, isTrue);
    });

    test('a null description clears the stored one', () async {
      final id = await repo.createDeck('A', 'something');
      await repo.updateDeck(id, 'A', null);
      expect((await rawDeck(id)).description, isNull);
    });

    test('only touches the target deck', () async {
      final a = await repo.createDeck('A', null);
      final b = await repo.createDeck('B', 'b description');
      final bBefore = await rawDeck(b);

      await tick();
      await repo.updateDeck(a, 'A2', null);

      final bAfter = await rawDeck(b);
      expect(bAfter.name, 'B');
      expect(bAfter.description, 'b description');
      expect(bAfter.updatedAt, bBefore.updatedAt);
    });

    // Sync scenario: the deck was deleted elsewhere while an edit was open.
    test('does not modify or resurrect a soft-deleted deck', () async {
      final id = await repo.createDeck('A', null);
      await repo.deleteDeck(id);
      final before = await rawDeck(id);

      await tick();
      await repo.updateDeck(id, 'renamed', 'x');

      final after = await rawDeck(id);
      expect(after.name, 'A');
      expect(after.description, isNull);
      expect(after.deletedAt, before.deletedAt);
      expect(after.updatedAt, before.updatedAt);
      expect(await repo.readDeck(id), isNull);
    });
  });

  // ------------------------------------------------------------- deleteDeck

  group('deleteDeck', () {
    test('soft-deletes the deck and keeps the row', () async {
      final id = await repo.createDeck('A', null);
      await markAllClean();

      await repo.deleteDeck(id);

      final deck = await rawDeck(id);
      expect(deck.deletedAt, isNotNull);
      expect(deck.updatedAt, deck.deletedAt);
      expect(deck.dirty, isTrue);
    });

    test('soft-deletes live cards with the same timestamp', () async {
      final id = await repo.createDeck('A', null);
      final c0 = await seedCard(id, position: 0);
      final c1 = await seedCard(id, position: 1);
      await markAllClean();

      await repo.deleteDeck(id);

      final deck = await rawDeck(id);
      for (final cardId in [c0, c1]) {
        final card = await rawCard(cardId);
        expect(card.deletedAt, deck.deletedAt);
        expect(card.updatedAt, deck.deletedAt);
        expect(card.dirty, isTrue);
      }
      expect(await cardRepo.readCards(id), isEmpty);
    });

    test('leaves other decks and their cards untouched', () async {
      final a = await repo.createDeck('A', null);
      final b = await repo.createDeck('B', null);
      await seedCard(a);
      final bCard = await seedCard(b);
      await markAllClean();
      final bDeckBefore = await rawDeck(b);
      final bCardBefore = await rawCard(bCard);

      await tick();
      await repo.deleteDeck(a);

      final bDeckAfter = await rawDeck(b);
      final bCardAfter = await rawCard(bCard);
      expect(bDeckAfter.deletedAt, isNull);
      expect(bDeckAfter.updatedAt, bDeckBefore.updatedAt);
      expect(bDeckAfter.dirty, isFalse);
      expect(bCardAfter.deletedAt, isNull);
      expect(bCardAfter.updatedAt, bCardBefore.updatedAt);
      expect(bCardAfter.dirty, isFalse);
    });

    test('keeps tombstones of cards deleted earlier', () async {
      final id = await repo.createDeck('A', null);
      final removed = await seedCard(id, position: 0);
      final kept = await seedCard(id, position: 1);

      await cardRepo.deleteCard(removed);
      final removedBefore = await rawCard(removed);

      await tick();
      await repo.deleteDeck(id);

      final removedAfter = await rawCard(removed);
      expect(removedAfter.deletedAt, removedBefore.deletedAt);
      expect(removedAfter.updatedAt, removedBefore.updatedAt);
      expect((await rawCard(kept)).deletedAt, isNotNull);
    });

    test(
      'deleting twice keeps the original tombstone and stays clean',
      () async {
        final id = await repo.createDeck('A', null);
        final cardId = await seedCard(id);

        await repo.deleteDeck(id);
        final deckFirst = await rawDeck(id);
        final cardFirst = await rawCard(cardId);
        await markAllClean(); // a sync pushed the tombstones

        await tick();
        await repo.deleteDeck(id);

        final deckSecond = await rawDeck(id);
        final cardSecond = await rawCard(cardId);
        expect(deckSecond.deletedAt, deckFirst.deletedAt);
        expect(deckSecond.updatedAt, deckFirst.updatedAt);
        expect(deckSecond.dirty, isFalse);
        expect(cardSecond.deletedAt, cardFirst.deletedAt);
        expect(cardSecond.updatedAt, cardFirst.updatedAt);
        expect(cardSecond.dirty, isFalse);
      },
    );

    test('rolls back the deck tombstone if the card update fails', () async {
      final id = await repo.createDeck('A', null);
      await seedCard(id);
      await markAllClean();
      final before = await rawDeck(id);

      await db.customStatement(
        "CREATE TRIGGER fail_card_update BEFORE UPDATE ON cards "
        "BEGIN SELECT RAISE(ABORT, 'injected failure'); END",
      );

      await expectLater(repo.deleteDeck(id), throwsA(anything));

      final after = await rawDeck(id);
      expect(after.deletedAt, isNull);
      expect(after.updatedAt, before.updatedAt);
      expect(after.dirty, isFalse);
    });
  });

  // -------------------------------------------------------------- watchDecks

  group('watchDecks', () {
    test(
      'excludes soft-deleted decks and orders by updatedAt descending',
      () async {
        final a = await repo.createDeck('A', null);
        await tick();
        final b = await repo.createDeck('B', null);
        await tick();
        await repo.createDeck('C', null);
        await tick();
        await repo.deleteDeck(b);
        await tick();
        await repo.updateDeck(a, 'A', 'touched'); // A becomes the newest

        final decks = await repo.watchDecks().first;
        expect(decks.map((d) => d.name), ['A', 'C']);
      },
    );

    test('emits again after create, update and delete', () async {
      final emissions = <List<String>>[];
      final sub = repo
          .watchDecks()
          .map((decks) => decks.map((d) => d.name).toList())
          .listen(emissions.add);

      await pumpEventQueue();
      expect(emissions.last, isEmpty);

      final a = await repo.createDeck('A', null);
      await pumpEventQueue();
      expect(emissions.last, ['A']);

      await tick();
      final b = await repo.createDeck('B', null);
      await pumpEventQueue();
      expect(emissions.last, ['B', 'A']);

      await tick();
      await repo.updateDeck(a, 'A2', null);
      await pumpEventQueue();
      expect(emissions.last, ['A2', 'B']);

      await repo.deleteDeck(b);
      await pumpEventQueue();
      expect(emissions.last, ['A2']);

      await sub.cancel();
    });
  });
}
