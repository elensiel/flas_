import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncLocalStore store;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = SyncLocalStore(db);
  });

  tearDown(() => db.close());

  Deck deck(
    String id, {
    String name = 'Deck',
    String? description,
    int updatedAt = 1,
    int? deletedAt,
    bool dirty = false,
  }) => Deck(
    id: id,
    name: name,
    description: description,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    dirty: dirty,
  );

  Flashcard card(
    String id, {
    String deckId = 'd1',
    int position = 0,
    String? termText = 't',
    String? termImage,
    String? definitionText = 'd',
    String? definitionImage,
    int updatedAt = 1,
    int? deletedAt,
    bool dirty = false,
  }) => Flashcard(
    id: id,
    deckId: deckId,
    position: position,
    termText: termText,
    termImage: termImage,
    definitionText: definitionText,
    definitionImage: definitionImage,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    dirty: dirty,
  );

  Future<void> put({
    List<Deck> decks = const [],
    List<Flashcard> cards = const [],
  }) async {
    for (final d in decks) {
      await db.into(db.decks).insertOnConflictUpdate(d);
    }
    for (final c in cards) {
      await db.into(db.cards).insertOnConflictUpdate(c);
    }
  }

  Future<Deck> deckRow(String id) =>
      (db.select(db.decks)..where((d) => d.id.equals(id))).getSingle();

  Future<Flashcard> cardRow(String id) =>
      (db.select(db.cards)..where((c) => c.id.equals(id))).getSingle();

  group('dirtyDecks and dirtyCards', () {
    test('dirtyDecks returns dirty decks, tombstones included', () async {
      await put(
        decks: [
          deck('clean'),
          deck('edited', dirty: true),
          deck('deleted', dirty: true, deletedAt: 5, updatedAt: 5),
        ],
      );

      final ids = (await store.dirtyDecks()).map((d) => d.id);

      expect(ids, unorderedEquals(['edited', 'deleted']));
    });

    test('dirtyCards returns dirty cards, tombstones included', () async {
      await put(
        decks: [deck('d1')],
        cards: [
          card('clean'),
          card('edited', dirty: true),
          card('deleted', dirty: true, deletedAt: 5, updatedAt: 5),
        ],
      );

      final ids = (await store.dirtyCards()).map((c) => c.id);

      expect(ids, unorderedEquals(['edited', 'deleted']));
    });
  });

  group('markClean', () {
    test('cleans pushed decks and cards and keeps tombstones', () async {
      await put(
        decks: [
          deck('d1', dirty: true),
          deck('gone', dirty: true, deletedAt: 3, updatedAt: 3),
        ],
        cards: [card('c1', dirty: true)],
      );

      await store.markClean(
        decks: await store.dirtyDecks(),
        cards: await store.dirtyCards(),
      );

      expect(await store.dirtyDecks(), isEmpty);
      expect(await store.dirtyCards(), isEmpty);
      expect((await deckRow('gone')).deletedAt, 3);
    });

    test('a deck edited after it was read stays dirty', () async {
      await put(decks: [deck('d1', name: 'v1', dirty: true)]);
      final pushed = await store.dirtyDecks();
      await put(decks: [deck('d1', name: 'v2', updatedAt: 2, dirty: true)]);

      await store.markClean(decks: pushed, cards: []);

      final row = await deckRow('d1');
      expect(row.name, 'v2');
      expect(row.dirty, isTrue);
    });

    test('a card edited after it was read stays dirty', () async {
      await put(
        decks: [deck('d1')],
        cards: [card('c1', termText: 'v1', dirty: true)],
      );
      final pushed = await store.dirtyCards();
      await put(cards: [card('c1', termText: 'v2', updatedAt: 2, dirty: true)]);

      await store.markClean(decks: [], cards: pushed);

      final row = await cardRow('c1');
      expect(row.termText, 'v2');
      expect(row.dirty, isTrue);
    });

    test('rows created after the push was read stay dirty', () async {
      await put(
        decks: [deck('d1', dirty: true)],
        cards: [card('c1', dirty: true)],
      );
      final decks = await store.dirtyDecks();
      final cards = await store.dirtyCards();
      await put(
        decks: [deck('d2', dirty: true)],
        cards: [card('c2', dirty: true)],
      );

      await store.markClean(decks: decks, cards: cards);

      expect((await deckRow('d1')).dirty, isFalse);
      expect((await cardRow('c1')).dirty, isFalse);
      expect((await deckRow('d2')).dirty, isTrue);
      expect((await cardRow('c2')).dirty, isTrue);
    });
  });

  group('applyPull', () {
    test(
      'stores pulled decks and cards as clean and saves the cursor',
      () async {
        // The card belongs to a deck from the same batch, so decks go in first.
        await store.applyPull(
          decks: [
            deck('d1', name: 'Spanish', description: 'Basics', updatedAt: 7),
          ],
          cards: [
            card(
              'c1',
              position: 2,
              termText: 'hola',
              termImage: 'th',
              definitionText: 'hello',
              definitionImage: 'dh',
              updatedAt: 8,
            ),
          ],
          cursor: 't1',
        );

        final d = await deckRow('d1');
        expect(d.name, 'Spanish');
        expect(d.description, 'Basics');
        expect(d.updatedAt, 7);
        expect(d.dirty, isFalse);

        final c = await cardRow('c1');
        expect(c.deckId, 'd1');
        expect(c.position, 2);
        expect(c.termText, 'hola');
        expect(c.termImage, 'th');
        expect(c.definitionText, 'hello');
        expect(c.definitionImage, 'dh');
        expect(c.updatedAt, 8);
        expect(c.dirty, isFalse);

        expect(await store.readCursor(), 't1');
      },
    );

    test('replaces clean local rows with the pulled ones', () async {
      await put(
        decks: [deck('d1', name: 'old', description: 'old')],
        cards: [
          card('c1', position: 0, termText: 'old', definitionText: 'old'),
        ],
      );

      await store.applyPull(
        decks: [deck('d1', name: 'new', description: 'new', updatedAt: 5)],
        cards: [
          card(
            'c1',
            position: 3,
            termText: 'new',
            definitionText: 'new',
            updatedAt: 5,
          ),
        ],
        cursor: 't1',
      );

      final d = await deckRow('d1');
      expect([d.name, d.description, d.updatedAt], ['new', 'new', 5]);
      final c = await cardRow('c1');
      expect(
        [c.position, c.termText, c.definitionText, c.updatedAt],
        [3, 'new', 'new', 5],
      );
    });

    test(
      'fields that are null in the pulled row become null locally',
      () async {
        await put(
          decks: [deck('d1', description: 'about')],
          cards: [
            card(
              'c1',
              termText: 't',
              termImage: 'ti',
              definitionText: 'd',
              definitionImage: 'di',
            ),
          ],
        );

        await store.applyPull(
          decks: [deck('d1', description: null, updatedAt: 5)],
          cards: [
            card(
              'c1',
              termText: null,
              termImage: null,
              definitionText: 'd',
              definitionImage: null,
              updatedAt: 5,
            ),
          ],
          cursor: 't1',
        );

        expect((await deckRow('d1')).description, isNull);
        final c = await cardRow('c1');
        expect(c.termText, isNull);
        expect(c.termImage, isNull);
        expect(c.definitionText, 'd');
        expect(c.definitionImage, isNull);
      },
    );

    test('a pulled live row replaces a clean local tombstone', () async {
      await put(
        decks: [deck('d1', deletedAt: 3, updatedAt: 3)],
        cards: [card('c1', deletedAt: 3, updatedAt: 3)],
      );

      await store.applyPull(
        decks: [deck('d1', updatedAt: 9)],
        cards: [card('c1', updatedAt: 9)],
        cursor: 't1',
      );

      expect((await deckRow('d1')).deletedAt, isNull);
      expect((await cardRow('c1')).deletedAt, isNull);
    });

    test(
      'keeps a dirty local deck even when the pulled one is newer',
      () async {
        await put(
          decks: [
            deck('d1', name: 'local', updatedAt: 5, dirty: true),
            deck('d2', name: 'old'),
          ],
        );

        await store.applyPull(
          decks: [
            deck('d1', name: 'remote', updatedAt: 9),
            deck('d2', name: 'new', updatedAt: 9),
          ],
          cards: [],
          cursor: 't1',
        );

        final kept = await deckRow('d1');
        expect(kept.name, 'local');
        expect(kept.dirty, isTrue);
        expect((await deckRow('d2')).name, 'new');
        expect(await store.readCursor(), 't1');
      },
    );

    test(
      'keeps a dirty local card even when the pulled one is newer',
      () async {
        await put(
          decks: [deck('d1')],
          cards: [
            card('c1', termText: 'local', updatedAt: 5, dirty: true),
            card('c2', termText: 'old'),
          ],
        );

        await store.applyPull(
          decks: [],
          cards: [
            card('c1', termText: 'remote', updatedAt: 9),
            card('c2', termText: 'new', updatedAt: 9),
          ],
          cursor: 't1',
        );

        final kept = await cardRow('c1');
        expect(kept.termText, 'local');
        expect(kept.dirty, isTrue);
        expect((await cardRow('c2')).termText, 'new');
      },
    );

    test('a pulled card tombstone disappears from the deck', () async {
      await put(
        decks: [deck('d1')],
        cards: [card('c1'), card('c2', position: 1)],
      );
      final cards = CardRepository(db: db);

      await store.applyPull(
        decks: [],
        cards: [card('c1', deletedAt: 9, updatedAt: 9)],
        cursor: 't1',
      );

      expect((await cards.readCards('d1')).map((c) => c.id), ['c2']);
      expect(await cards.watchCardCount('d1').first, 1);
    });

    test('a pulled deck tombstone disappears from the deck list', () async {
      await put(decks: [deck('d1')], cards: [card('c1')]);
      final decks = DeckRepository(db: db);
      final cards = CardRepository(db: db);

      await store.applyPull(
        decks: [deck('d1', deletedAt: 9, updatedAt: 9)],
        cards: [card('c1', deletedAt: 9, updatedAt: 9)],
        cursor: 't1',
      );

      expect(await decks.readDeck('d1'), isNull);
      expect(await decks.watchDecks().first, isEmpty);
      expect(await cards.readCards('d1'), isEmpty);
    });

    // A pull can hit this when a deck is written between the deck fetch and the card fetch.
    test('a failure rolls back every row and the cursor', () async {
      await put(decks: [deck('d1', name: 'old')]);
      await store.applyPull(decks: [], cards: [], cursor: 'before');

      await expectLater(
        store.applyPull(
          decks: [
            deck('d1', name: 'new', updatedAt: 5),
            deck('d2'),
          ],
          cards: [card('c1', deckId: 'missing')],
          cursor: 'after',
        ),
        throwsA(anything),
      );

      expect((await deckRow('d1')).name, 'old');
      expect(await db.select(db.decks).get(), hasLength(1));
      expect(await db.select(db.cards).get(), isEmpty);
      expect(await store.readCursor(), 'before');
    });
  });

  group('sync in flight', () {
    test(
      'an edit made during a push survives the echo of the pushed version',
      () async {
        await put(decks: [deck('d1', name: 'v1', dirty: true)]);
        final pushed = await store.dirtyDecks();
        await put(decks: [deck('d1', name: 'v2', updatedAt: 2, dirty: true)]);

        await store.markClean(decks: pushed, cards: []);
        await store.applyPull(
          decks: [deck('d1', name: 'v1')],
          cards: [],
          cursor: 't1',
        );

        final row = await deckRow('d1');
        expect(row.name, 'v2');
        expect(row.dirty, isTrue);
      },
    );

    test('a card deleted during a push stays deleted after the echo', () async {
      await put(decks: [deck('d1')], cards: [card('c1', dirty: true)]);
      final pushed = await store.dirtyCards();
      await put(cards: [card('c1', updatedAt: 2, deletedAt: 2, dirty: true)]);

      await store.markClean(decks: [], cards: pushed);
      await store.applyPull(decks: [], cards: [card('c1')], cursor: 't1');

      final row = await cardRow('c1');
      expect(row.deletedAt, 2);
      expect(row.dirty, isTrue);
      expect(await CardRepository(db: db).readCards('d1'), isEmpty);
    });
  });

  group('readCursor', () {
    test('is null on a fresh database', () async {
      expect(await store.readCursor(), isNull);
    });

    test('returns the cursor of the latest pull', () async {
      await store.applyPull(decks: [], cards: [], cursor: 'a');
      await store.applyPull(decks: [], cards: [], cursor: 'b');

      expect(await store.readCursor(), 'b');
    });

    test('an empty first pull leaves it unset', () async {
      await store.applyPull(decks: [], cards: [], cursor: null);

      expect(await store.readCursor(), isNull);
    });
  });

  group('liveImageHashes', () {
    test(
      'collects term and definition images, ignoring cards without images',
      () async {
        await put(
          decks: [deck('d1')],
          cards: [
            card('c1', termImage: 'a', definitionImage: 'b'),
            card('c2', termImage: 'a'),
            card('c3'),
          ],
        );

        expect(await store.liveImageHashes(), {'a', 'b'});
      },
    );

    test(
      'ignores deleted cards but keeps a hash a live card still uses',
      () async {
        await put(
          decks: [deck('d1')],
          cards: [
            card('c1', termImage: 'shared', deletedAt: 5, updatedAt: 5),
            card('c2', definitionImage: 'shared'),
            card('c3', termImage: 'only-deleted', deletedAt: 5, updatedAt: 5),
          ],
        );

        expect(await store.liveImageHashes(), {'shared'});
      },
    );
  });

  group('adoptOwner', () {
    Future<void> putMedia(String hash, String path) => db
        .into(db.mediaFiles)
        .insert(MediaFilesCompanion.insert(hash: hash, path: path));

    test('the first user claims rows made before signing in', () async {
      await put(
        decks: [deck('d1', dirty: true)],
        cards: [card('c1', dirty: true)],
      );

      final stale = await store.adoptOwner('u1');

      expect(stale, isEmpty);
      expect(await store.dirtyDecks(), hasLength(1));
      expect(await store.dirtyCards(), hasLength(1));
    });

    test('the same user again changes nothing', () async {
      await store.adoptOwner('u1');
      await put(decks: [deck('d1')]);
      await store.applyPull(decks: [], cards: [], cursor: 'c1');

      final stale = await store.adoptOwner('u1');

      expect(stale, isEmpty);
      expect(await db.select(db.decks).get(), hasLength(1));
      expect(await store.readCursor(), 'c1');
    });

    test('a different user wipes rows, image rows and the cursor', () async {
      await store.adoptOwner('u1');
      await put(
        decks: [deck('d1', dirty: true)],
        cards: [card('c1', dirty: true)],
      );
      await putMedia('h', '/media/h');
      await store.applyPull(decks: [], cards: [], cursor: 'c1');

      final stale = await store.adoptOwner('u2');

      expect(stale, ['/media/h']);
      expect(await db.select(db.decks).get(), isEmpty);
      expect(await db.select(db.cards).get(), isEmpty);
      expect(await db.select(db.mediaFiles).get(), isEmpty);
      expect(await store.readCursor(), isNull);
    });

    test('after a switch the new user owns what comes next', () async {
      await store.adoptOwner('u1');
      await store.adoptOwner('u2');
      await put(decks: [deck('d1')]);

      expect(await store.adoptOwner('u2'), isEmpty);
      expect(await db.select(db.decks).get(), hasLength(1));
    });
  });
}
