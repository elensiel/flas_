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

  Future<String> seedDeck([String name = 'Deck']) =>
      deckRepo.createDeck(name, null);

  Future<String> seedCard(String deckId, {int position = 0, String? term}) =>
      repo.createCard(
        deckId,
        position: position,
        termText: term ?? 't$position',
        definitionText: 'd$position',
      );

  group('createCard', () {
    test('stores a live, dirty card with every field', () async {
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
    });
  });

  group('readCards', () {
    test('orders by position regardless of insert order', () async {
      final deckId = await seedDeck();
      await seedCard(deckId, position: 2, term: 'c');
      await seedCard(deckId, position: 0, term: 'a');
      await seedCard(deckId, position: 1, term: 'b');

      final cards = await repo.readCards(deckId);

      expect(cards.map((c) => c.termText), ['a', 'b', 'c']);
    });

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
  });

  group('updateCard', () {
    test(
      'overwrites content and position, bumps updatedAt and marks dirty',
      () async {
        final deckId = await seedDeck();
        final id = await seedCard(deckId, position: 0);
        await freeze();

        await repo.updateCard(
          id,
          position: 4,
          termText: 'new term',
          termImage: 'new-term-hash',
          definitionText: 'new definition',
          definitionImage: 'new-definition-hash',
        );

        final card = await rawCard(id);
        expect(card.position, 4);
        expect(card.termText, 'new term');
        expect(card.termImage, 'new-term-hash');
        expect(card.definitionText, 'new definition');
        expect(card.definitionImage, 'new-definition-hash');
        expect(card.updatedAt, greaterThan(1));
        expect(card.dirty, isTrue);
      },
    );

    test('fields passed as null are cleared', () async {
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
      await freeze();

      await repo.updateCard(a, position: 0, termText: 'a2');

      final card = await rawCard(b);
      expect(card.termText, 'b');
      expect(card.updatedAt, 1);
      expect(card.dirty, isFalse);
    });

    // A sync pulled the deletion while an edit was open. The tombstone must
    // stay as pulled, not be revived or marked dirty again.
    test('does not modify or resurrect a deleted card', () async {
      final deckId = await seedDeck();
      final id = await seedCard(deckId, position: 0, term: 'original');
      await repo.deleteCard(id);
      await freeze();

      await repo.updateCard(id, position: 9, termText: 'zombie');

      final card = await rawCard(id);
      expect(card.termText, 'original');
      expect(card.position, 0);
      expect(card.deletedAt, 1);
      expect(card.updatedAt, 1);
      expect(card.dirty, isFalse);
      expect(await repo.readCards(deckId), isEmpty);
    });
  });

  group('deleteCard', () {
    test('soft-deletes the card and marks it dirty', () async {
      final deckId = await seedDeck();
      final id = await seedCard(deckId);
      await freeze();

      await repo.deleteCard(id);

      final card = await rawCard(id);
      expect(card.deletedAt, greaterThan(1));
      expect(card.updatedAt, card.deletedAt);
      expect(card.dirty, isTrue);
    });

    test('only touches the target card', () async {
      final deckId = await seedDeck();
      final a = await seedCard(deckId, position: 0);
      final b = await seedCard(deckId, position: 1);
      await freeze();

      await repo.deleteCard(a);

      final card = await rawCard(b);
      expect(card.deletedAt, isNull);
      expect(card.updatedAt, 1);
      expect(card.dirty, isFalse);
    });

    // A moved timestamp would push the tombstone again and overwrite the
    // server's copy of when the card was deleted.
    test('deleting an already deleted card keeps its tombstone', () async {
      final deckId = await seedDeck();
      final id = await seedCard(deckId);
      await repo.deleteCard(id);
      await freeze();

      await repo.deleteCard(id);

      final card = await rawCard(id);
      expect(card.deletedAt, 1);
      expect(card.updatedAt, 1);
      expect(card.dirty, isFalse);
    });
  });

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

    // Pulled rows reach the study screen only through this stream.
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

    test('emits again after create, delete and deck deletion', () async {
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

      await deckRepo.deleteDeck(deckId);
      await pumpEventQueue();
      expect(emissions.last, 0);

      await sub.cancel();
    });
  });

  // Two devices adding a card to the same deck offline give both cards the
  // same position. Fixed ids make the expected order known.
  group('cards sharing a position', () {
    Future<String> seedTiedCards() async {
      final deckId = await seedDeck();
      for (final (id, position) in [('c', 1), ('z', 0), ('b', 1), ('a', 1)]) {
        await db
            .into(db.cards)
            .insert(
              CardsCompanion.insert(
                id: id,
                deckId: deckId,
                position: position,
                updatedAt: 1,
              ),
            );
      }
      return deckId;
    }

    test('readCards orders by position, then id', () async {
      final deckId = await seedTiedCards();

      final cards = await repo.readCards(deckId);

      expect(cards.map((c) => c.id), ['z', 'a', 'b', 'c']);
    });

    test('watchCards orders by position, then id', () async {
      final deckId = await seedTiedCards();

      final cards = await repo.watchCards(deckId).first;

      expect(cards.map((c) => c.id), ['z', 'a', 'b', 'c']);
    });
  });
}
