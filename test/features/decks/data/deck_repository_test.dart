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

  Future<Deck> rawDeck(String id) =>
      (db.select(db.decks)..where((d) => d.id.equals(id))).getSingle();

  Future<Flashcard> rawCard(String id) =>
      (db.select(db.cards)..where((c) => c.id.equals(id))).getSingle();

  // Sets every timestamp to 1 and clears dirty flags, so a later write is
  // detectable without waiting for the clock to advance.
  Future<void> freeze() async {
    await db
        .update(db.decks)
        .write(const DecksCompanion(updatedAt: Value(1), dirty: Value(false)));
    await db
        .update(db.cards)
        .write(const CardsCompanion(updatedAt: Value(1), dirty: Value(false)));
    await (db.update(db.decks)..where((d) => d.deletedAt.isNotNull())).write(
      const DecksCompanion(deletedAt: Value(1)),
    );
    await (db.update(db.cards)..where((c) => c.deletedAt.isNotNull())).write(
      const CardsCompanion(deletedAt: Value(1)),
    );
  }

  Future<void> stamp(String id, int at) => (db.update(
    db.decks,
  )..where((d) => d.id.equals(id))).write(DecksCompanion(updatedAt: Value(at)));

  Future<String> seedCard(String deckId, {int position = 0}) =>
      cardRepo.createCard(
        deckId,
        position: position,
        termText: 't$position',
        definitionText: 'd$position',
      );

  group('createDeck', () {
    test('stores a live, dirty deck with a current timestamp', () async {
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

    // Two devices can each create "Spanish" while offline.
    test('allows two decks with the same name', () async {
      final a = await repo.createDeck('Spanish', null);
      final b = await repo.createDeck('Spanish', null);

      expect(a, isNot(b));
      expect(await db.select(db.decks).get(), hasLength(2));
    });
  });

  group('readDeck', () {
    test('returns a live deck, and null for unknown or deleted ones', () async {
      final id = await repo.createDeck('A', null);

      expect((await repo.readDeck(id))?.name, 'A');
      expect(await repo.readDeck('no-such-deck'), isNull);

      await repo.deleteDeck(id);

      expect(await repo.readDeck(id), isNull);
    });
  });

  group('updateDeck', () {
    test(
      'changes name and description, bumps updatedAt and marks dirty',
      () async {
        final id = await repo.createDeck('Old', 'old description');
        await freeze();

        await repo.updateDeck(id, 'New', 'new description');

        final deck = await rawDeck(id);
        expect(deck.name, 'New');
        expect(deck.description, 'new description');
        expect(deck.updatedAt, greaterThan(1));
        expect(deck.dirty, isTrue);
      },
    );

    test('a null description clears the stored one', () async {
      final id = await repo.createDeck('A', 'something');

      await repo.updateDeck(id, 'A', null);

      expect((await rawDeck(id)).description, isNull);
    });

    test('only touches the target deck', () async {
      final a = await repo.createDeck('A', null);
      final b = await repo.createDeck('B', 'b description');
      await freeze();

      await repo.updateDeck(a, 'A2', null);

      final deck = await rawDeck(b);
      expect(deck.name, 'B');
      expect(deck.description, 'b description');
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
    });

    // A sync pulled the deletion while an edit was open. The tombstone must
    // stay as pulled, not be revived or marked dirty again.
    test('does not modify or resurrect a deleted deck', () async {
      final id = await repo.createDeck('A', null);
      await repo.deleteDeck(id);
      await freeze();

      await repo.updateDeck(id, 'renamed', 'x');

      final deck = await rawDeck(id);
      expect(deck.name, 'A');
      expect(deck.description, isNull);
      expect(deck.deletedAt, 1);
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
    });
  });

  group('deleteDeck', () {
    test('soft-deletes the deck and marks it dirty', () async {
      final id = await repo.createDeck('A', null);
      await freeze();

      await repo.deleteDeck(id);

      final deck = await rawDeck(id);
      expect(deck.deletedAt, greaterThan(1));
      expect(deck.updatedAt, deck.deletedAt);
      expect(deck.dirty, isTrue);
    });

    test('soft-deletes live cards with the same timestamp', () async {
      final id = await repo.createDeck('A', null);
      final cardIds = [
        await seedCard(id, position: 0),
        await seedCard(id, position: 1),
      ];
      await freeze();

      await repo.deleteDeck(id);

      final deck = await rawDeck(id);
      for (final cardId in cardIds) {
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
      await freeze();

      await repo.deleteDeck(a);

      final deck = await rawDeck(b);
      final card = await rawCard(bCard);
      expect(deck.deletedAt, isNull);
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
      expect(card.deletedAt, isNull);
      expect(card.updatedAt, 1);
      expect(card.dirty, isFalse);
    });

    // A moved timestamp would push the tombstone again and overwrite the
    // server's copy of when the card was deleted.
    test('keeps the tombstones of cards removed earlier', () async {
      final id = await repo.createDeck('A', null);
      final removed = await seedCard(id, position: 0);
      final kept = await seedCard(id, position: 1);
      await cardRepo.deleteCard(removed);
      await freeze();

      await repo.deleteDeck(id);

      final removedCard = await rawCard(removed);
      expect(removedCard.deletedAt, 1);
      expect(removedCard.updatedAt, 1);
      expect(removedCard.dirty, isFalse);
      expect((await rawCard(kept)).deletedAt, greaterThan(1));
    });

    // The tile's action sheet can stay open after a sync pulls the deletion.
    test('deleting an already deleted deck changes nothing', () async {
      final id = await repo.createDeck('A', null);
      final cardId = await seedCard(id);
      await repo.deleteDeck(id);
      await freeze();

      await repo.deleteDeck(id);

      final deck = await rawDeck(id);
      final card = await rawCard(cardId);
      expect(deck.deletedAt, 1);
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
      expect(card.deletedAt, 1);
      expect(card.updatedAt, 1);
      expect(card.dirty, isFalse);
    });

    test('rolls back the deck tombstone if the card update fails', () async {
      final id = await repo.createDeck('A', null);
      await seedCard(id);
      await freeze();
      await db.customStatement(
        "CREATE TRIGGER fail_card_update BEFORE UPDATE ON cards "
        "BEGIN SELECT RAISE(ABORT, 'injected failure'); END",
      );

      await expectLater(repo.deleteDeck(id), throwsA(anything));

      final deck = await rawDeck(id);
      expect(deck.deletedAt, isNull);
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
    });
  });

  group('watchDecks', () {
    test('excludes deleted decks and lists the latest update first', () async {
      final a = await repo.createDeck('A', null);
      final b = await repo.createDeck('B', null);
      final c = await repo.createDeck('C', null);
      await stamp(a, 10);
      await stamp(b, 20);
      await stamp(c, 30);
      await repo.deleteDeck(b);

      expect((await repo.watchDecks().first).map((d) => d.name), ['C', 'A']);

      await repo.updateDeck(a, 'A', 'touched');

      expect((await repo.watchDecks().first).map((d) => d.name), ['A', 'C']);
    });

    // Pulled rows reach the screen only through this stream.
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

      final b = await repo.createDeck('B', null);
      await pumpEventQueue();
      expect(emissions.last, unorderedEquals(['A', 'B']));

      await repo.updateDeck(a, 'A2', null);
      await pumpEventQueue();
      expect(emissions.last, unorderedEquals(['A2', 'B']));

      await repo.deleteDeck(b);
      await pumpEventQueue();
      expect(emissions.last, ['A2']);

      await sub.cancel();
    });
  });
}
