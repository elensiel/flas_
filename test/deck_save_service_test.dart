import 'dart:math';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/application/deck_save_service.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/domain/card_data.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Throws on the Nth call to createCard to simulate a mid-save failure.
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

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    deckRepo = DeckRepository(db: db);
    cardRepo = CardRepository(db: db);
    service = DeckSaveService(db: db, deckRepo: deckRepo, cardRepo: cardRepo);
  });

  tearDown(() => db.close());

  // ---------------------------------------------------------------- helpers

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
    String name = 'Deck',
    int cards = 2,
  }) async {
    final deckId = await deckRepo.createDeck(name, null);
    final ids = <String>[];
    for (var i = 0; i < cards; i++) {
      ids.add(
        await cardRepo.createCard(
          deckId,
          position: i,
          termText: '$name t$i',
          definitionText: '$name d$i',
        ),
      );
    }
    return (deckId: deckId, cardIds: ids);
  }

  Future<String> seedMedia([String hash = 'hash-1']) async {
    await db
        .into(db.mediaFiles)
        .insert(MediaFilesCompanion.insert(hash: hash, path: '/tmp/$hash'));
    return hash;
  }

  Future<Object?> attempt(Future<void> Function() fn) async {
    try {
      await fn();
      return null;
    } catch (e) {
      return e;
    }
  }

  Future<Flashcard> rawCard(String id) =>
      (db.select(db.cards)..where((c) => c.id.equals(id))).getSingle();

  Future<Deck> rawDeck(String id) =>
      (db.select(db.decks)..where((d) => d.id.equals(id))).getSingle();

  // ------------------------------------------------------------------ create

  group('create', () {
    test('rolls back deck and cards when a card insert fails midway', () async {
      final failing = DeckSaveService(
        db: db,
        deckRepo: deckRepo,
        cardRepo: _FailingCardRepository(db: db, failOnCall: 3),
      );

      final err = await attempt(
        () => failing.create(
          form(
            cards: [
              card(term: 'a'),
              card(term: 'b'),
              card(term: 'c'),
            ],
          ),
        ),
      );

      expect(err, isA<StateError>());
      expect(await db.select(db.decks).get(), isEmpty);
      expect(await db.select(db.cards).get(), isEmpty);
    });

    test('assigns contiguous positions in form order', () async {
      await service.create(
        form(
          cards: [
            card(term: 'a'),
            card(term: 'b'),
            card(term: 'c'),
          ],
        ),
      );
      final deck = (await db.select(db.decks).get()).single;
      final cards = await cardRepo.readCards(deck.id);

      expect(cards.map((c) => c.termText), ['a', 'b', 'c']);
      expect(cards.map((c) => c.position), [0, 1, 2]);
    });

    test('creates a deck with zero cards', () async {
      await service.create(form(cards: const []));
      expect(await db.select(db.decks).get(), hasLength(1));
      expect(await db.select(db.cards).get(), isEmpty);
    });

    test(
      '25 concurrent creates all succeed without cross-contamination',
      () async {
        await Future.wait(
          List.generate(
            25,
            (i) => service.create(
              form(
                name: 'deck $i',
                cards: [
                  card(term: 'd$i-a'),
                  card(term: 'd$i-b'),
                  card(term: 'd$i-c'),
                ],
              ),
            ),
          ),
        );

        final decks = await db.select(db.decks).get();
        expect(decks, hasLength(25));
        for (final d in decks) {
          final cards = await cardRepo.readCards(d.id);
          final i = d.name.split(' ').last;
          expect(cards.map((c) => c.termText), ['d$i-a', 'd$i-b', 'd$i-c']);
          expect(cards.map((c) => c.position), [0, 1, 2]);
        }
      },
    );

    test('hostile and oversized strings round-trip unchanged', () async {
      final strings = [
        "Robert'); DROP TABLE cards;--",
        '" OR 1=1 --',
        '%_\\',
        '\u202Eright-to-left override',
        '\u{1F600}\u{1F468}\u200D\u{1F469}\u200D\u{1F467}',
        'line1\nline2\r\n\ttabbed',
        'x' * 1000000,
      ];

      for (final s in strings) {
        await service.create(
          form(
            name: s,
            cards: [card(term: s, def: s)],
          ),
        );
      }

      final decks = await db.select(db.decks).get();
      expect(decks.map((d) => d.name).toSet(), strings.toSet());
      expect(await db.select(db.cards).get(), hasLength(strings.length));
    });

    test(
      '3000 cards in one save finishes and stays ordered',
      timeout: const Timeout(Duration(seconds: 60)),
      () async {
        await service.create(
          form(cards: [for (var i = 0; i < 3000; i++) card(term: 'c$i')]),
        );
        final deck = (await db.select(db.decks).get()).single;
        final cards = await cardRepo.readCards(deck.id);

        expect(cards, hasLength(3000));
        expect(cards.first.termText, 'c0');
        expect(cards.last.termText, 'c2999');
      },
    );

    // ------------------------------------------------------------ validation

    test('rejects an empty deck name', () async {
      final err = await attempt(
        () => service.create(form(name: '', cards: [card()])),
      );
      expect(err, isA<ArgumentError>());
      expect(await db.select(db.decks).get(), isEmpty);
      expect(await db.select(db.cards).get(), isEmpty);
    });

    test('rejects a whitespace-only deck name', () async {
      final err = await attempt(
        () => service.create(form(name: '   \n ', cards: [card()])),
      );
      expect(err, isA<ArgumentError>());
      expect(await db.select(db.decks).get(), isEmpty);
    });

    test('rejects a card whose term has no text and no image', () async {
      final err = await attempt(
        () => service.create(form(cards: [card(term: null)])),
      );
      expect(err, isA<ArgumentError>());
      expect(await db.select(db.decks).get(), isEmpty);
    });

    test('rejects a card whose definition has no text and no image', () async {
      final err = await attempt(
        () => service.create(form(cards: [card(def: null)])),
      );
      expect(err, isA<ArgumentError>());
      expect(await db.select(db.decks).get(), isEmpty);
    });

    test('rejects whitespace-only card text', () async {
      final err = await attempt(
        () => service.create(form(cards: [card(term: '   ')])),
      );
      expect(err, isA<ArgumentError>());
    });

    test('treats an empty-string image hash as missing', () async {
      final err = await attempt(
        () => service.create(form(cards: [card(term: null, termImage: '')])),
      );
      expect(err, isA<ArgumentError>());
    });

    test('rejects an image hash with no MediaFiles row', () async {
      final err = await attempt(
        () => service.create(form(cards: [card(termImage: 'does-not-exist')])),
      );
      expect(err, isA<ArgumentError>());
      expect(await db.select(db.decks).get(), isEmpty);
      expect(await db.select(db.cards).get(), isEmpty);
    });

    test('accepts image-only sides when the media row exists', () async {
      final hash = await seedMedia();
      await service.create(
        form(
          cards: [card(term: null, termImage: hash, def: null, defImage: hash)],
        ),
      );
      final deck = (await db.select(db.decks).get()).single;
      expect(await cardRepo.readCards(deck.id), hasLength(1));
    });
  });

  // ------------------------------------------------------------------ update

  group('update', () {
    test('unchanged form does not touch updatedAt or dirty flags', () async {
      final s = await seed();
      await db
          .update(db.decks)
          .write(const DecksCompanion(dirty: Value(false)));
      await db
          .update(db.cards)
          .write(const CardsCompanion(dirty: Value(false)));

      final deckBefore = await rawDeck(s.deckId);
      final cardsBefore = await cardRepo.readCards(s.deckId);

      await service.update(
        s.deckId,
        form(
          name: deckBefore.name,
          description: deckBefore.description,
          cards: cardsBefore.map(fromRow).toList(),
        ),
      );

      final deckAfter = await rawDeck(s.deckId);
      final cardsAfter = await cardRepo.readCards(s.deckId);

      expect(deckAfter.dirty, isFalse);
      expect(deckAfter.updatedAt, deckBefore.updatedAt);
      expect(cardsAfter.every((c) => !c.dirty), isTrue);
      expect(
        cardsAfter.map((c) => c.updatedAt),
        cardsBefore.map((c) => c.updatedAt),
      );
    });

    test('clearing text on a side that has an image persists null', () async {
      final s = await seed(cards: 1);
      final hash = await seedMedia();

      await service.update(
        s.deckId,
        form(
          cards: [
            card(
              id: s.cardIds.first,
              term: null,
              termImage: hash,
              def: 'only def',
            ),
          ],
        ),
      );

      final c = await rawCard(s.cardIds.first);
      expect(c.termText, isNull);
      expect(c.termImage, hash);
      expect(c.definitionText, 'only def');
    });

    test('reorder updates positions and keeps ids', () async {
      final s = await seed(cards: 3);
      final cards = await cardRepo.readCards(s.deckId);

      await service.update(
        s.deckId,
        form(cards: [cards[2], cards[0], cards[1]].map(fromRow).toList()),
      );

      final after = await cardRepo.readCards(s.deckId);
      expect(after.map((c) => c.id), [cards[2].id, cards[0].id, cards[1].id]);
      expect(after.map((c) => c.position), [0, 1, 2]);
    });

    test('removing every card leaves zero live cards', () async {
      final s = await seed(cards: 4);
      await service.update(
        s.deckId,
        form(cards: const [], removed: s.cardIds.toSet()),
      );
      expect(await cardRepo.readCards(s.deckId), isEmpty);
    });

    test(
      'rolls back name change, removals and new cards on mid-save failure',
      () async {
        final s = await seed(cards: 2);
        final failing = DeckSaveService(
          db: db,
          deckRepo: deckRepo,
          cardRepo: _FailingCardRepository(db: db, failOnCall: 2),
        );
        final existing = (await cardRepo.readCards(s.deckId)).map(fromRow);

        final err = await attempt(
          () => failing.update(
            s.deckId,
            form(
              name: 'renamed',
              cards: [
                ...existing,
                card(term: 'new1'),
                card(term: 'new2'),
              ],
              removed: {s.cardIds.first},
            ),
          ),
        );

        expect(err, isA<StateError>());
        expect((await rawDeck(s.deckId)).name, 'Deck');
        final live = await cardRepo.readCards(s.deckId);
        expect(live.map((c) => c.id), s.cardIds);
      },
    );

    test('a card in both cards and removedCardIds ends up deleted', () async {
      final s = await seed(cards: 2);
      final cards = (await cardRepo.readCards(s.deckId)).map(fromRow).toList();

      await service.update(
        s.deckId,
        form(cards: cards, removed: {s.cardIds.first}),
      );

      final live = await cardRepo.readCards(s.deckId);
      expect(live.map((c) => c.id), [s.cardIds.last]);
    });

    test(
      'fuzz: 100 random edits keep order, positions and removals correct',
      timeout: const Timeout(Duration(seconds: 60)),
      () async {
        final rnd = Random(42);
        final s = await seed(cards: 5);
        var n = 0;

        for (var iter = 0; iter < 100; iter++) {
          final live = await cardRepo.readCards(s.deckId);
          final removed = <String>{};
          final next = <CardData>[];

          for (final c in live) {
            final roll = rnd.nextDouble();
            if (roll < 0.25) {
              removed.add(c.id);
            } else if (roll < 0.5) {
              next.add(card(id: c.id, term: 'e${n++}', def: 'd${n++}'));
            } else {
              next.add(fromRow(c));
            }
          }
          for (var i = rnd.nextInt(3); i > 0; i--) {
            next.insert(rnd.nextInt(next.length + 1), card(term: 'n${n++}'));
          }
          if (rnd.nextBool()) next.shuffle(rnd);

          await service.update(s.deckId, form(cards: next, removed: removed));

          final after = await cardRepo.readCards(s.deckId);
          expect(
            after.map((c) => c.termText).toList(),
            next.map((c) => c.termText).toList(),
            reason: 'iteration $iter',
          );
          expect(
            after.map((c) => c.position).toList(),
            List.generate(next.length, (i) => i),
            reason: 'iteration $iter',
          );
          expect(
            after.map((c) => c.id).toSet().intersection(removed),
            isEmpty,
            reason: 'iteration $iter',
          );
        }
      },
    );

    // ------------------------------------------------- missing / deleted deck

    test('update of a nonexistent deck throws', () async {
      final err = await attempt(
        () => service.update('no-such-deck', form(cards: const [])),
      );
      expect(err, isNotNull);
    });

    test(
      'update of a nonexistent deck with cards throws and writes nothing',
      () async {
        final err = await attempt(
          () => service.update('no-such-deck', form(cards: [card()])),
        );
        expect(err, isNotNull);
        expect(await db.select(db.cards).get(), isEmpty);
      },
    );

    test(
      'update of a soft-deleted deck throws and does not resurrect cards',
      () async {
        final s = await seed(cards: 1);
        await service.delete(s.deckId);

        final err = await attempt(
          () => service.update(s.deckId, form(cards: [card(term: 'zombie')])),
        );

        expect(err, isA<StateError>());
        expect(await cardRepo.readCards(s.deckId), isEmpty);
      },
    );

    // ------------------------------------------------------- card id checks

    test('a card id from another deck cannot be overwritten', () async {
      final a = await seed(name: 'A', cards: 1);
      final b = await seed(name: 'B', cards: 1);
      final before = await rawCard(b.cardIds.first);

      final err = await attempt(
        () => service.update(
          a.deckId,
          form(
            name: 'A',
            cards: [card(id: b.cardIds.first, term: 'hijacked', def: 'x')],
          ),
        ),
      );

      expect(err, isA<ArgumentError>());
      final after = await rawCard(b.cardIds.first);
      expect(after.termText, 'B t0');
      expect(after.position, 0);
      expect(after.updatedAt, before.updatedAt);
    });

    test('a stale card id throws and nothing is written', () async {
      final s = await seed(cards: 1);
      final existing = (await cardRepo.readCards(s.deckId)).map(fromRow);

      final err = await attempt(
        () => service.update(
          s.deckId,
          form(
            name: 'renamed',
            cards: [
              ...existing,
              card(id: 'stale-id-from-another-session', term: 'lost'),
            ],
          ),
        ),
      );

      expect(err, isA<ArgumentError>());
      expect((await rawDeck(s.deckId)).name, 'Deck');
      final live = await cardRepo.readCards(s.deckId);
      expect(live, hasLength(1));
      expect(live.single.termText, 'Deck t0');
    });

    test('rejects duplicate card ids and writes nothing', () async {
      final s = await seed(cards: 1);
      final id = s.cardIds.first;

      final err = await attempt(
        () => service.update(
          s.deckId,
          form(
            cards: [
              card(id: id, term: 'first'),
              card(id: id, term: 'second'),
            ],
          ),
        ),
      );

      expect(err, isNotNull);

      final live = await cardRepo.readCards(s.deckId);
      expect(live, hasLength(1));
      expect(live.single.id, id);
      expect(live.single.termText, 'Deck t0'); // rolled back
    });

    // ---------------------------------------------------------- removedCardIds

    test('removedCardIds cannot delete cards from another deck', () async {
      final a = await seed(name: 'A', cards: 1);
      final b = await seed(name: 'B', cards: 1);
      final bBefore = await rawCard(b.cardIds.first);

      await service.update(
        a.deckId,
        form(
          name: 'A',
          cards: (await cardRepo.readCards(a.deckId)).map(fromRow).toList(),
          removed: {b.cardIds.first},
        ),
      );

      final bAfter = await rawCard(b.cardIds.first);
      expect(bAfter.deletedAt, isNull);
      expect(bAfter.updatedAt, bBefore.updatedAt);
      expect(await cardRepo.readCards(b.deckId), hasLength(1));
      expect(await cardRepo.readCards(a.deckId), hasLength(1));
    });

    test('re-removing a deleted card keeps its original tombstone', () async {
      final s = await seed(cards: 1);
      final id = s.cardIds.first;
      await service.update(s.deckId, form(cards: const [], removed: {id}));
      final first = await rawCard(id);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await service.update(s.deckId, form(cards: const [], removed: {id}));
      final second = await rawCard(id);

      expect(second.deletedAt, first.deletedAt);
      expect(second.updatedAt, first.updatedAt);
    });

    test('removedCardIds with an unknown id is ignored', () async {
      final s = await seed(cards: 2);
      final cards = (await cardRepo.readCards(s.deckId)).map(fromRow).toList();

      await service.update(
        s.deckId,
        form(cards: cards, removed: {'no-such-card'}),
      );

      expect(await cardRepo.readCards(s.deckId), hasLength(2));
    });

    // ------------------------------------------------------------- validation

    test('update with a blank name throws and changes nothing', () async {
      final s = await seed(cards: 1);
      final existing = (await cardRepo.readCards(s.deckId)).map(fromRow);

      final err = await attempt(
        () => service.update(
          s.deckId,
          form(name: '  ', cards: existing.toList()),
        ),
      );

      expect(err, isA<ArgumentError>());
      expect((await rawDeck(s.deckId)).name, 'Deck');
    });

    test(
      'update that empties a side throws and leaves the card untouched',
      () async {
        final s = await seed(cards: 1);
        final before = await rawCard(s.cardIds.first);

        final err = await attempt(
          () => service.update(
            s.deckId,
            form(cards: [card(id: s.cardIds.first, term: null)]),
          ),
        );

        expect(err, isA<ArgumentError>());
        final after = await rawCard(s.cardIds.first);
        expect(after.termText, before.termText);
        expect(after.updatedAt, before.updatedAt);
      },
    );

    test('update with an unknown image hash rolls back the rename', () async {
      final s = await seed(cards: 1);

      final err = await attempt(
        () => service.update(
          s.deckId,
          form(
            name: 'renamed',
            cards: [card(id: s.cardIds.first, termImage: 'does-not-exist')],
          ),
        ),
      );

      expect(err, isA<ArgumentError>());
      expect((await rawDeck(s.deckId)).name, 'Deck');
      expect((await rawCard(s.cardIds.first)).termImage, isNull);
    });
  });

  // ------------------------------------------------------------------ delete

  group('delete', () {
    test('soft-deletes the deck and all of its live cards', () async {
      final s = await seed(cards: 3);
      await service.delete(s.deckId);

      expect((await rawDeck(s.deckId)).deletedAt, isNotNull);
      expect(await cardRepo.readCards(s.deckId), isEmpty);
      expect(await deckRepo.readDeck(s.deckId), isNull);
    });

    test('deleting a nonexistent deck does not throw', () async {
      await service.delete('no-such-deck');
      expect(await db.select(db.decks).get(), isEmpty);
    });

    test('does not touch other decks', () async {
      final a = await seed(name: 'A');
      final b = await seed(name: 'B');
      await service.delete(a.deckId);

      expect(await deckRepo.readDeck(b.deckId), isNotNull);
      expect(await cardRepo.readCards(b.deckId), hasLength(2));
    });

    test(
      'deleting twice keeps the original tombstone and stays clean',
      () async {
        final s = await seed(cards: 2);
        await service.delete(s.deckId);
        final deckFirst = await rawDeck(s.deckId);
        final cardFirst = await rawCard(s.cardIds.first);

        // Simulate a sync that already pushed the tombstones.
        await db
            .update(db.decks)
            .write(const DecksCompanion(dirty: Value(false)));
        await db
            .update(db.cards)
            .write(const CardsCompanion(dirty: Value(false)));

        await Future<void>.delayed(const Duration(milliseconds: 5));
        await service.delete(s.deckId);

        final deckSecond = await rawDeck(s.deckId);
        expect(deckSecond.deletedAt, deckFirst.deletedAt);
        expect(deckSecond.updatedAt, deckFirst.updatedAt);
        expect(deckSecond.dirty, isFalse);

        final cardSecond = await rawCard(s.cardIds.first);
        expect(cardSecond.deletedAt, cardFirst.deletedAt);
        expect(cardSecond.updatedAt, cardFirst.updatedAt);
        expect(cardSecond.dirty, isFalse);
      },
    );

    test('deleting a deck keeps tombstones of cards removed earlier', () async {
      final s = await seed(cards: 2);
      final removedId = s.cardIds.first;
      await service.update(
        s.deckId,
        form(
          cards: [fromRow(await rawCard(s.cardIds.last))],
          removed: {removedId},
        ),
      );
      final removedFirst = await rawCard(removedId);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await service.delete(s.deckId);

      final removedAfter = await rawCard(removedId);
      expect(removedAfter.deletedAt, removedFirst.deletedAt);
      expect(removedAfter.updatedAt, removedFirst.updatedAt);
      expect((await rawCard(s.cardIds.last)).deletedAt, isNotNull);
    });
  });
}
