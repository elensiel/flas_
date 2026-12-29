import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/features/decks/application/deck_save_service.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';
import 'package:flas_/features/decks/presentation/deck_builder_page.dart';
import 'package:flas_/features/decks/providers.dart';
import 'package:flas_/features/sync/application/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/pump_app.dart';

class _MockSync extends Mock implements SyncService {}

// Fails the first create, then behaves like the real service.
class _FlakySaveService extends DeckSaveService {
  _FlakySaveService(AppDatabase db)
    : super(
        db: db,
        deckRepo: DeckRepository(db: db),
        cardRepo: CardRepository(db: db),
      );

  bool _failed = false;

  @override
  Future<void> create(DeckFormData form) async {
    if (!_failed) {
      _failed = true;
      throw StateError('injected failure');
    }
    return super.create(form);
  }
}

// Holds create() open until [gate] completes and counts the calls.
class _GatedSaveService extends DeckSaveService {
  _GatedSaveService(AppDatabase db)
    : super(
        db: db,
        deckRepo: DeckRepository(db: db),
        cardRepo: CardRepository(db: db),
      );

  final gate = Completer<void>();
  int createCalls = 0;

  @override
  Future<void> create(DeckFormData form) async {
    createCalls++;
    await gate.future;
  }
}

// Tall enough that every card editor is built, so tests never scroll.
const _tall = Size(800, 3000);

const _failedSnackBar = 'Failed to save deck.';

late _MockSync _sync;

Finder _label(String label) => find.widgetWithText(TextFormField, label);

Finder _field(String label, [int index = 0]) => _label(label).at(index);

String _text(WidgetTester tester, String label, [int index = 0]) =>
    tester.widget<TextFormField>(_field(label, index)).controller!.text;

Finder get _saveButton =>
    find.widgetWithIcon(IconButton, AppIcons.rounded.save);

Finder get _addCardButton => find.byIcon(AppIcons.rounded.add);

Finder _cardMenu(int index) =>
    find.byIcon(AppIcons.rounded.moreHoriz).at(index);

Future<void> _openNew(
  WidgetTester tester,
  AppDatabase db, {
  DeckSaveService? saveService,
}) async {
  await pumpApp(
    tester,
    const DeckBuilderPage(deckId: null),
    db: db,
    sync: _sync,
    surfaceSize: _tall,
    asPushedRoute: true,
    overrides: [
      if (saveService != null)
        deckSaveServiceProvider.overrideWithValue(saveService),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _openEdit(
  WidgetTester tester,
  AppDatabase db,
  String deckId,
) async {
  await pumpApp(
    tester,
    DeckBuilderPage(deckId: deckId),
    db: db,
    sync: _sync,
    surfaceSize: _tall,
    asPushedRoute: true,
  );
  await pumpUntilFound(tester, find.text('Deck Builder'));
  await tester.pumpAndSettle();
}

Future<void> _enter(
  WidgetTester tester,
  String label,
  String text, [
  int index = 0,
]) async {
  await tester.enterText(_field(label, index), text);
  await tester.pump();
}

Future<void> _fillCard(
  WidgetTester tester, {
  required String term,
  required String definition,
  int index = 0,
}) async {
  await _enter(tester, 'Term', term, index);
  await _enter(tester, 'Definition', definition, index);
}

Future<void> _addCard(WidgetTester tester) async {
  await tester.tap(_addCardButton);
  await tester.pumpAndSettle();
}

Future<void> _openCardMenu(WidgetTester tester, int index, String item) async {
  await tester.tap(_cardMenu(index));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

// Taps save and waits for the save to finish, without waiting for the page
// to close.
Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(_saveButton);
  await settle(tester, frames: 5);
}

Future<void> _saveAndClose(WidgetTester tester) async {
  await _tapSave(tester);
  await tester.pumpAndSettle();
}

Future<({String deckId, List<String> cardIds})> _seed(
  WidgetTester tester,
  AppDatabase db, {
  int cards = 2,
}) => tester.runReal(() async {
  final cardRepo = CardRepository(db: db);
  final deckId = await DeckRepository(db: db).createDeck('Spanish', 'Basics');
  final ids = <String>[];
  for (var i = 0; i < cards; i++) {
    ids.add(
      await cardRepo.createCard(
        deckId,
        position: i,
        termText: 'term $i',
        definitionText: 'definition $i',
      ),
    );
  }
  return (deckId: deckId, cardIds: ids);
});

// Sets every timestamp to 1 and clears dirty flags, so a later write is
// detectable without waiting for the clock to advance.
Future<void> _freeze(WidgetTester tester, AppDatabase db) => tester.runReal(
  () async {
    await db
        .update(db.decks)
        .write(const DecksCompanion(updatedAt: Value(1), dirty: Value(false)));
    await db
        .update(db.cards)
        .write(const CardsCompanion(updatedAt: Value(1), dirty: Value(false)));
  },
);

Future<List<Deck>> _decks(WidgetTester tester, AppDatabase db) =>
    tester.runReal(() => db.select(db.decks).get());

Future<List<Flashcard>> _allCards(WidgetTester tester, AppDatabase db) =>
    tester.runReal(() => db.select(db.cards).get());

Future<List<Flashcard>> _liveCards(
  WidgetTester tester,
  AppDatabase db,
  String deckId,
) => tester.runReal(() => CardRepository(db: db).readCards(deckId));

void main() {
  setUp(() {
    _sync = _MockSync();
    when(() => _sync.trigger()).thenAnswer((_) async {});
  });

  group('new deck', () {
    testApp('starts with an empty form and one card', (tester, db) async {
      await _openNew(tester, db);

      expect(find.text('Card #1'), findsOneWidget);
      expect(find.text('Card #2'), findsNothing);
      expect(_text(tester, 'Name'), isEmpty);
      expect(_text(tester, 'Term'), isEmpty);
    });

    testApp('saving an empty form shows what is missing and writes nothing', (
      tester,
      db,
    ) async {
      await _openNew(tester, db);

      await tester.tap(_saveButton);
      await tester.pump();

      expect(find.text('Required'), findsOneWidget);
      expect(find.text('Add text or an image'), findsNWidgets(2));
      expect(await _decks(tester, db), isEmpty);
      expect(find.byType(DeckBuilderPage), findsOneWidget);
    });

    testApp('flags only the side that is missing', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _enter(tester, 'Term', 'hola');

      await tester.tap(_saveButton);
      await tester.pump();

      expect(find.text('Add text or an image'), findsOneWidget);
      expect(find.text('Required'), findsNothing);
      expect(await _decks(tester, db), isEmpty);
    });

    testApp('a collapsed invalid card still blocks saving', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');

      await tester.tap(find.text('Card #1'));
      await tester.pumpAndSettle();
      await tester.tap(_saveButton);
      await tester.pump();

      expect(await _decks(tester, db), isEmpty);
      expect(find.byType(DeckBuilderPage), findsOneWidget);
    });

    testApp('saves a trimmed deck and closes the page', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', '  Spanish  ');
      await _enter(tester, 'Description', '   ');
      await _fillCard(tester, term: ' hola ', definition: ' hello ');

      await _saveAndClose(tester);

      final deck = (await _decks(tester, db)).single;
      expect(deck.name, 'Spanish');
      expect(deck.description, isNull);
      final card = (await _liveCards(tester, db, deck.id)).single;
      expect(card.termText, 'hola');
      expect(card.definitionText, 'hello');
      expect(find.byType(DeckBuilderPage), findsNothing);
      expect(find.byKey(pumpAppRootKey), findsOneWidget);
    });

    testApp('keeps a description that was entered', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _enter(tester, 'Description', 'Basics');
      await _fillCard(tester, term: 'hola', definition: 'hello');

      await _saveAndClose(tester);

      expect((await _decks(tester, db)).single.description, 'Basics');
    });

    testApp('a successful save triggers one sync', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _fillCard(tester, term: 'hola', definition: 'hello');

      await _saveAndClose(tester);

      verify(() => _sync.trigger()).called(1);
    });

    // Offline, a sync attempt can hang until the network gives up. The deck
    // is already saved locally, so the page must not wait for it.
    testApp('a sync that never finishes does not hold up the save', (
      tester,
      db,
    ) async {
      when(() => _sync.trigger()).thenAnswer((_) => Completer<void>().future);
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _fillCard(tester, term: 'hola', definition: 'hello');

      await _saveAndClose(tester);

      expect(await _decks(tester, db), hasLength(1));
      expect(find.byType(DeckBuilderPage), findsNothing);
    });

    testApp('saves several cards in order', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _fillCard(tester, term: 'one', definition: '1');
      await _addCard(tester);
      await _fillCard(tester, term: 'two', definition: '2', index: 1);
      await _addCard(tester);
      await _fillCard(tester, term: 'three', definition: '3', index: 2);

      await _saveAndClose(tester);

      final deck = (await _decks(tester, db)).single;
      final cards = await _liveCards(tester, db, deck.id);
      expect(cards.map((c) => c.termText), ['one', 'two', 'three']);
      expect(cards.map((c) => c.position), [0, 1, 2]);
    });

    testApp('a card deleted before saving is not saved', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _fillCard(tester, term: 'first', definition: '1');
      await _addCard(tester);
      await _fillCard(tester, term: 'second', definition: '2', index: 1);

      await _openCardMenu(tester, 0, 'Delete');

      expect(find.text('Card #2'), findsNothing);
      expect(_text(tester, 'Term'), 'second');

      await _saveAndClose(tester);

      final deck = (await _decks(tester, db)).single;
      final cards = await _liveCards(tester, db, deck.id);
      expect(cards.map((c) => c.termText), ['second']);
    });

    testApp('a swapped card is saved with its sides exchanged', (
      tester,
      db,
    ) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', 'Spanish');
      await _fillCard(tester, term: 'front', definition: 'back');

      await _openCardMenu(tester, 0, 'Swap');
      await _saveAndClose(tester);

      final deck = (await _decks(tester, db)).single;
      final card = (await _liveCards(tester, db, deck.id)).single;
      expect(card.termText, 'back');
      expect(card.definitionText, 'front');
    });

    testApp(
      'a failed save shows a message, keeps the input and can be retried',
      (tester, db) async {
        await _openNew(tester, db, saveService: _FlakySaveService(db));
        await _enter(tester, 'Name', 'Spanish');
        await _fillCard(tester, term: 'hola', definition: 'hello');

        await _tapSave(tester);

        expect(find.text(_failedSnackBar), findsOneWidget);
        expect(find.byType(DeckBuilderPage), findsOneWidget);
        expect(_text(tester, 'Name'), 'Spanish');
        expect(_text(tester, 'Term'), 'hola');
        expect(tester.widget<IconButton>(_saveButton).onPressed, isNotNull);
        expect(await _decks(tester, db), isEmpty);

        await _saveAndClose(tester);

        expect(await _decks(tester, db), hasLength(1));
        expect(find.byType(DeckBuilderPage), findsNothing);
      },
    );

    testApp('ignores extra taps while a save is running', (tester, db) async {
      final service = _GatedSaveService(db);
      await _openNew(tester, db, saveService: service);
      await _enter(tester, 'Name', 'Spanish');
      await _fillCard(tester, term: 'hola', definition: 'hello');

      await _tapSave(tester);
      expect(tester.widget<IconButton>(_saveButton).onPressed, isNull);
      await tester.tap(_saveButton, warnIfMissed: false);
      await settle(tester);

      expect(service.createCalls, 1);

      service.gate.complete();
      await settle(tester);
      await tester.pumpAndSettle();

      expect(find.byType(DeckBuilderPage), findsNothing);
    });
  });

  group('edit deck', () {
    testApp('loads the deck and its cards', (tester, db) async {
      final seed = await _seed(tester, db);

      await _openEdit(tester, db, seed.deckId);

      expect(_text(tester, 'Name'), 'Spanish');
      expect(_text(tester, 'Description'), 'Basics');
      expect(find.text('Card #2'), findsOneWidget);
      expect(_text(tester, 'Term', 0), 'term 0');
      expect(_text(tester, 'Definition', 0), 'definition 0');
      expect(_text(tester, 'Term', 1), 'term 1');
      expect(_text(tester, 'Definition', 1), 'definition 1');
    });

    testApp('saving updates the deck and the edited card in place', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db);
      await _openEdit(tester, db, seed.deckId);

      await _enter(tester, 'Name', 'Spanish 2');
      await _enter(tester, 'Term', 'edited', 0);
      await _saveAndClose(tester);

      expect((await _decks(tester, db)).single.name, 'Spanish 2');
      final cards = await _liveCards(tester, db, seed.deckId);
      expect(cards.map((c) => c.id), seed.cardIds);
      expect(cards.map((c) => c.termText), ['edited', 'term 1']);
      verify(() => _sync.trigger()).called(1);
    });

    // The image hashes have no file in the media table, which is the state of
    // a pulled card whose image has not downloaded yet. Both cards have text
    // on one side only, so the page only closes if an image-only side counts
    // as filled in.
    testApp('saving without changing anything writes nothing', (
      tester,
      db,
    ) async {
      final deckId = await tester.runReal(() async {
        final id = await DeckRepository(db: db).createDeck('Pictures', null);
        final cards = CardRepository(db: db);
        await cards.createCard(
          id,
          position: 0,
          termImage: 'hash-1',
          definitionText: 'a cat',
        );
        await cards.createCard(
          id,
          position: 1,
          termText: 'dog',
          definitionImage: 'hash-2',
        );
        return id;
      });
      await _freeze(tester, db);
      await _openEdit(tester, db, deckId);

      await _saveAndClose(tester);

      expect(find.byType(DeckBuilderPage), findsNothing);
      final deck = (await _decks(tester, db)).single;
      expect(deck.updatedAt, 1);
      expect(deck.dirty, isFalse);
      final cards = await _allCards(tester, db);
      expect(cards.every((c) => c.updatedAt == 1 && !c.dirty), isTrue);
      expect(cards.map((c) => c.termText), unorderedEquals([null, 'dog']));
    });

    testApp('a removed card is deleted on save and the rest move up', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db);
      await _openEdit(tester, db, seed.deckId);

      await _openCardMenu(tester, 0, 'Delete');
      await _saveAndClose(tester);

      final live = await _liveCards(tester, db, seed.deckId);
      expect(live.map((c) => c.id), [seed.cardIds[1]]);
      expect(live.single.position, 0);
      final all = await _allCards(tester, db);
      expect(
        all.firstWhere((c) => c.id == seed.cardIds[0]).deletedAt,
        isNotNull,
      );
    });

    testApp('a new card is appended after the existing ones', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db);
      await _openEdit(tester, db, seed.deckId);

      await _addCard(tester);
      await _fillCard(
        tester,
        term: 'new term',
        definition: 'new def',
        index: 2,
      );
      await _saveAndClose(tester);

      final cards = await _liveCards(tester, db, seed.deckId);
      expect(cards.map((c) => c.id).take(2), seed.cardIds);
      expect(cards.last.termText, 'new term');
      expect(cards.last.position, 2);
    });

    // Swapping must edit the card in place. A lost id would insert a copy and
    // leave the original behind.
    testApp('swapping an existing card keeps its id and exchanges its sides', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db);
      await _openEdit(tester, db, seed.deckId);

      await _openCardMenu(tester, 0, 'Swap');
      await _saveAndClose(tester);

      final cards = await _liveCards(tester, db, seed.deckId);
      expect(cards.map((c) => c.id), seed.cardIds);
      expect(cards[0].termText, 'definition 0');
      expect(cards[0].definitionText, 'term 0');
      expect(cards[1].termText, 'term 1');
    });

    // Moving one place is what catches an off-by-one in the reorder callback.
    testApp('moving a card down one place saves the new order', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db, cards: 3);
      await _openEdit(tester, db, seed.deckId);

      expect(find.byIcon(AppIcons.rounded.dragHandle), findsNWidgets(3));

      // onReorderItem receives the index after the dragged item is removed,
      // so moving the first card below the second is (0, 1).
      tester
          .widget<ReorderableListView>(find.byType(ReorderableListView))
          .onReorderItem!(0, 1);
      await tester.pumpAndSettle();

      expect(_text(tester, 'Term', 0), 'term 1');
      expect(_text(tester, 'Term', 1), 'term 0');

      await _saveAndClose(tester);

      final cards = await _liveCards(tester, db, seed.deckId);
      expect(cards.map((c) => c.id), [
        seed.cardIds[1],
        seed.cardIds[0],
        seed.cardIds[2],
      ]);
    });

    testApp('leaving without saving discards every edit', (tester, db) async {
      final seed = await _seed(tester, db);
      await _openEdit(tester, db, seed.deckId);

      await _enter(tester, 'Name', 'changed');
      await _openCardMenu(tester, 0, 'Delete');
      await _addCard(tester);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(DeckBuilderPage), findsNothing);
      expect((await _decks(tester, db)).single.name, 'Spanish');
      final cards = await _liveCards(tester, db, seed.deckId);
      expect(cards.map((c) => c.id), seed.cardIds);
      verifyNever(() => _sync.trigger());
    });

    // The next two happen when a sync pulls a deletion while the builder is open.

    testApp(
      'saving a deck that was deleted meanwhile shows the failure message',
      (tester, db) async {
        final seed = await _seed(tester, db);
        await _openEdit(tester, db, seed.deckId);
        await tester.runReal(
          () => DeckRepository(db: db).deleteDeck(seed.deckId),
        );

        await _enter(tester, 'Name', 'renamed');
        await _tapSave(tester);

        expect(find.text(_failedSnackBar), findsOneWidget);
        expect(find.byType(DeckBuilderPage), findsOneWidget);
        final deck = (await _decks(tester, db)).single;
        expect(deck.name, 'Spanish');
        expect(deck.deletedAt, isNotNull);
        verifyNever(() => _sync.trigger());
      },
    );

    testApp(
      'saving after a card was deleted meanwhile shows the failure message',
      (tester, db) async {
        final seed = await _seed(tester, db);
        await _openEdit(tester, db, seed.deckId);
        await tester.runReal(
          () => CardRepository(db: db).deleteCard(seed.cardIds.first),
        );

        await _tapSave(tester);

        expect(find.text(_failedSnackBar), findsOneWidget);
        expect(find.byType(DeckBuilderPage), findsOneWidget);
        final live = await _liveCards(tester, db, seed.deckId);
        expect(live.map((c) => c.id), [seed.cardIds[1]]);
      },
    );
  });
}
