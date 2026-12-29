import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/application/deck_save_service.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/domain/card_data.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';
import 'package:flutter_test/flutter_test.dart';

// Throws on the Nth createCard call to simulate a failure halfway through a save.
class _FailingCardRepository extends CardRepository {
  _FailingCardRepository({required super.db, required this.failOnCall});

  final int failOnCall;
  int _calls = 0;

  @override
  Future<String> createCard(
    String deckId, {
    required int position,
    String? termText,
    String? termImage,
    String? definitionText,
    String? definitionImage,
  }) async {
    if (++_calls == failOnCall) throw StateError('injected failure');
    return super.createCard(
      deckId,
      position: position,
      termText: termText,
      termImage: termImage,
      definitionText: definitionText,
      definitionImage: definitionImage,
    );
  }
}

void main() {
  late AppDatabase db;
  late DeckRepository deckRepo;
  late CardRepository cardRepo;
  late DeckSaveService service;
  late int changes;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  DeckSaveService serviceWith(CardRepository cards) => DeckSaveService(
    db: db,
    deckRepo: deckRepo,
    cardRepo: cards,
    onChanged: () => changes++,
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    deckRepo = DeckRepository(db: db);
    cardRepo = CardRepository(db: db);
    changes = 0;
    service = serviceWith(cardRepo);
  });

  tearDown(() => db.close());

  CardData card({
    String? id,
    String? term = 't',
    String? def = 'd',
    String? termImage,
    String? defImage,
  }) => CardData(
    id: id,
    termText: term,
    termImage: termImage,
    definitionText: def,
    definitionImage: defImage,
  );

  CardData fromRow(Flashcard c) => CardData(
    id: c.id,
    termText: c.termText,
    termImage: c.termImage,
    definitionText: c.definitionText,
    definitionImage: c.definitionImage,
  );

  DeckFormData form({
    String name = 'Deck',
    String? description,
    List<CardData> cards = const [],
    Set<String> removed = const {},
  }) => DeckFormData(
    name: name,
    description: description,
    cards: cards,
    removedCardIds: removed,
  );

  Future<({String deckId, List<String> cardIds})> seed({
    String? description,
    int cards = 2,
  }) async {
    final deckId = await deckRepo.createDeck('Deck', description);
    final ids = <String>[];
    for (var i = 0; i < cards; i++) {
      ids.add(
        await cardRepo.createCard(
          deckId,
          position: i,
          termText: 't$i',
          definitionText: 'd$i',
        ),
      );
    }
    return (deckId: deckId, cardIds: ids);
  }

  Future<Flashcard> rawCard(String id) =>
      (db.select(db.cards)..where((c) => c.id.equals(id))).getSingle();

  Future<Deck> rawDeck(String id) =>
      (db.select(db.decks)..where((d) => d.id.equals(id))).getSingle();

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

  group('create', () {
    test('stores the deck and its cards in order with every field', () async {
      await service.create(
        form(
          name: 'Spanish',
          description: 'Basics',
          cards: [
            card(term: 'a', def: 'one', termImage: 'a-hash'),
            card(term: null, def: 'two', defImage: 'b-hash'),
            card(term: 'c', def: null),
          ],
        ),
      );

      final deck = (await db.select(db.decks).get()).single;
      expect(deck.name, 'Spanish');
      expect(deck.description, 'Basics');
      expect(deck.dirty, isTrue);

      final cards = await cardRepo.readCards(deck.id);
      expect(cards.map((c) => c.termText), ['a', null, 'c']);
      expect(cards.map((c) => c.termImage), ['a-hash', null, null]);
      expect(cards.map((c) => c.definitionText), ['one', 'two', null]);
      expect(cards.map((c) => c.definitionImage), [null, 'b-hash', null]);
      expect(cards.map((c) => c.position), [0, 1, 2]);
      expect(cards.every((c) => c.dirty), isTrue);
    });

    test('saves a deck with no cards', () async {
      await service.create(form(cards: const []));

      expect(await db.select(db.decks).get(), hasLength(1));
      expect(await db.select(db.cards).get(), isEmpty);
    });

    test('notifies once after a successful save', () async {
      await service.create(form(cards: [card()]));

      expect(changes, 1);
    });

    test(
      'a failed card insert rolls back the deck and earlier cards',
      () async {
        final failing = serviceWith(
          _FailingCardRepository(db: db, failOnCall: 3),
        );

        await expectLater(
          failing.create(form(cards: [card(), card(), card()])),
          throwsA(isA<StateError>()),
        );

        expect(await db.select(db.decks).get(), isEmpty);
        expect(await db.select(db.cards).get(), isEmpty);
        expect(changes, 0);
      },
    );
  });

  group('update', () {
    test('an unchanged form leaves timestamps and dirty flags alone', () async {
      final s = await seed(description: 'About');
      await freeze();
      final cards = await cardRepo.readCards(s.deckId);

      await service.update(
        s.deckId,
        form(description: 'About', cards: cards.map(fromRow).toList()),
      );

      final deck = await rawDeck(s.deckId);
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
      for (final id in s.cardIds) {
        final c = await rawCard(id);
        expect(c.updatedAt, 1);
        expect(c.dirty, isFalse);
      }
    });

    test('renaming the deck does not touch its cards', () async {
      final s = await seed();
      await freeze();
      final cards = await cardRepo.readCards(s.deckId);

      await service.update(
        s.deckId,
        form(name: 'Renamed', cards: cards.map(fromRow).toList()),
      );

      final deck = await rawDeck(s.deckId);
      expect(deck.name, 'Renamed');
      expect(deck.updatedAt, greaterThan(1));
      expect(deck.dirty, isTrue);
      for (final id in s.cardIds) {
        final c = await rawCard(id);
        expect(c.updatedAt, 1);
        expect(c.dirty, isFalse);
      }
    });

    test('clearing the description saves null', () async {
      final s = await seed(description: 'About');

      await service.update(s.deckId, form(description: null));

      expect((await rawDeck(s.deckId)).description, isNull);
    });

    for (final field in [
      'termText',
      'termImage',
      'definitionText',
      'definitionImage',
    ]) {
      test('saves a change to only $field', () async {
        final deckId = await deckRepo.createDeck('Deck', null);
        final id = await cardRepo.createCard(
          deckId,
          position: 0,
          termText: 't',
          termImage: 'ti',
          definitionText: 'd',
          definitionImage: 'di',
        );
        await freeze();
        String value(String f, String original) => f == field ? 'x' : original;

        await service.update(
          deckId,
          form(
            cards: [
              CardData(
                id: id,
                termText: value('termText', 't'),
                termImage: value('termImage', 'ti'),
                definitionText: value('definitionText', 'd'),
                definitionImage: value('definitionImage', 'di'),
              ),
            ],
          ),
        );

        final c = await rawCard(id);
        expect(c.termText, value('termText', 't'));
        expect(c.termImage, value('termImage', 'ti'));
        expect(c.definitionText, value('definitionText', 'd'));
        expect(c.definitionImage, value('definitionImage', 'di'));
        expect(c.dirty, isTrue);
      });
    }

    test('clearing a side keeps the other side intact', () async {
      final deckId = await deckRepo.createDeck('Deck', null);
      final id = await cardRepo.createCard(
        deckId,
        position: 0,
        termText: 't',
        termImage: 'ti',
        definitionText: 'd',
        definitionImage: 'di',
      );

      await service.update(
        deckId,
        form(
          cards: [
            CardData(
              id: id,
              termText: null,
              termImage: 'ti',
              definitionText: 'd',
              definitionImage: null,
            ),
          ],
        ),
      );

      final c = await rawCard(id);
      expect(c.termText, isNull);
      expect(c.termImage, 'ti');
      expect(c.definitionText, 'd');
      expect(c.definitionImage, isNull);
    });

    test('reordering rewrites only the cards that moved', () async {
      final s = await seed(cards: 3);
      final cards = await cardRepo.readCards(s.deckId);
      await freeze();

      await service.update(
        s.deckId,
        form(cards: [cards[1], cards[0], cards[2]].map(fromRow).toList()),
      );

      final after = await cardRepo.readCards(s.deckId);
      expect(after.map((c) => c.id), [cards[1].id, cards[0].id, cards[2].id]);
      expect(after.map((c) => c.position), [0, 1, 2]);
      expect(after[0].dirty, isTrue);
      expect(after[1].dirty, isTrue);
      expect(after[2].dirty, isFalse);
      expect(after[2].updatedAt, 1);
    });

    // A new card dragged into the middle moves every card after it, and those
    // positions have to be marked dirty or the new order never syncs.
    test(
      'a new card inserted in the middle shifts the cards after it',
      () async {
        final s = await seed(cards: 3);
        final cards = await cardRepo.readCards(s.deckId);
        await freeze();

        await service.update(
          s.deckId,
          form(
            cards: [
              fromRow(cards[0]),
              card(term: 'new'),
              fromRow(cards[1]),
              fromRow(cards[2]),
            ],
          ),
        );

        final after = await cardRepo.readCards(s.deckId);
        expect(after.map((c) => c.termText), ['t0', 'new', 't1', 't2']);
        expect(after.map((c) => c.position), [0, 1, 2, 3]);
        expect(after[0].dirty, isFalse);
        expect(after[0].updatedAt, 1);
        expect(after[2].dirty, isTrue);
        expect(after[3].dirty, isTrue);
      },
    );

    test('removing a card tombstones it and closes the gap', () async {
      final s = await seed(cards: 3);
      final cards = await cardRepo.readCards(s.deckId);
      await freeze();

      await service.update(
        s.deckId,
        form(
          cards: [cards[1], cards[2]].map(fromRow).toList(),
          removed: {cards[0].id},
        ),
      );

      final live = await cardRepo.readCards(s.deckId);
      expect(live.map((c) => c.id), [cards[1].id, cards[2].id]);
      expect(live.map((c) => c.position), [0, 1]);

      final removed = await rawCard(cards[0].id);
      expect(removed.deletedAt, greaterThan(1));
      expect(removed.updatedAt, removed.deletedAt);
      expect(removed.dirty, isTrue);
    });

    test('removing every card leaves none live', () async {
      final s = await seed(cards: 3);

      await service.update(
        s.deckId,
        form(cards: const [], removed: s.cardIds.toSet()),
      );

      expect(await cardRepo.readCards(s.deckId), isEmpty);
    });

    test('combines an edit, a removal, a new card and a reorder', () async {
      final s = await seed(cards: 3);
      final [a, b, c] = await cardRepo.readCards(s.deckId);

      await service.update(
        s.deckId,
        form(
          cards: [
            fromRow(c),
            card(term: 'new'),
            card(id: a.id, term: 'a edited', def: a.definitionText),
          ],
          removed: {b.id},
        ),
      );

      final live = await cardRepo.readCards(s.deckId);
      expect(live.map((x) => x.termText), ['t2', 'new', 'a edited']);
      expect(live.map((x) => x.position), [0, 1, 2]);
      expect(live[0].id, c.id);
      expect(live[2].id, a.id);
      expect((await rawCard(b.id)).deletedAt, isNotNull);
    });

    test('notifies once after a successful save', () async {
      final s = await seed();

      await service.update(s.deckId, form(name: 'Renamed'));

      expect(changes, 1);
    });

    test('a failed save rolls back every change and does not notify', () async {
      final s = await seed();
      final failing = serviceWith(
        _FailingCardRepository(db: db, failOnCall: 2),
      );
      final existing = (await cardRepo.readCards(s.deckId)).map(fromRow);

      await expectLater(
        failing.update(
          s.deckId,
          form(
            name: 'Renamed',
            cards: [
              ...existing,
              card(term: 'new1'),
              card(term: 'new2'),
            ],
            removed: {s.cardIds.first},
          ),
        ),
        throwsA(isA<StateError>()),
      );

      expect((await rawDeck(s.deckId)).name, 'Deck');
      expect((await cardRepo.readCards(s.deckId)).map((c) => c.id), s.cardIds);
      expect(changes, 0);
    });

    // The cases below happen when a sync pulls a deletion while the builder is open.

    test('saving a deleted deck fails without creating cards', () async {
      final s = await seed(cards: 1);
      await deckRepo.deleteDeck(s.deckId);

      await expectLater(
        service.update(s.deckId, form(cards: [card(term: 'new')])),
        throwsA(isA<StateError>()),
      );

      expect(await cardRepo.readCards(s.deckId), isEmpty);
      expect(await db.select(db.cards).get(), hasLength(1));
      expect(changes, 0);
    });

    test(
      'saving a card that was deleted meanwhile fails and writes nothing',
      () async {
        final s = await seed();
        final cards = await cardRepo.readCards(s.deckId);
        await cardRepo.deleteCard(cards[0].id);
        await freeze();

        await expectLater(
          service.update(
            s.deckId,
            form(name: 'Renamed', cards: cards.map(fromRow).toList()),
          ),
          throwsA(isA<ArgumentError>()),
        );

        expect((await rawDeck(s.deckId)).name, 'Deck');
        final other = await rawCard(cards[1].id);
        expect(other.updatedAt, 1);
        expect(other.dirty, isFalse);
        expect(changes, 0);
      },
    );

    test(
      'removing a card that was deleted meanwhile still saves the rest',
      () async {
        final s = await seed();
        final cards = await cardRepo.readCards(s.deckId);
        await cardRepo.deleteCard(cards[0].id);
        await freeze();

        await service.update(
          s.deckId,
          form(
            name: 'Renamed',
            cards: [fromRow(cards[1])],
            removed: {cards[0].id},
          ),
        );

        expect((await rawDeck(s.deckId)).name, 'Renamed');
        final tombstone = await rawCard(cards[0].id);
        expect(tombstone.deletedAt, 1);
        expect(tombstone.updatedAt, 1);
        expect(tombstone.dirty, isFalse);
      },
    );
  });

  group('delete', () {
    test('soft-deletes the deck and notifies once', () async {
      final s = await seed();

      await service.delete(s.deckId);

      expect(await deckRepo.readDeck(s.deckId), isNull);
      expect(await cardRepo.readCards(s.deckId), isEmpty);
      expect(changes, 1);
    });
  });
}
