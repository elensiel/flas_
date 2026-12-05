import 'dart:async';

import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/features/application/deck_save_service.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';
import 'package:flas_/features/decks/presentation/deck_builder_page.dart';
import 'package:flas_/features/decks/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

/// Tall enough that every card editor is built, so tests never scroll.
const _tall = Size(800, 3000);

/// Fails the first create, then behaves like the real service.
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

/// Holds create() open until [gate] completes and counts the calls.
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

// ------------------------------------------------------------------- finders

Finder _label(String label) => find.widgetWithText(TextFormField, label);

Finder _field(String label, [int index = 0]) => _label(label).at(index);

String _text(WidgetTester tester, String label, [int index = 0]) =>
    tester.widget<TextFormField>(_field(label, index)).controller!.text;

Finder get _saveButton =>
    find.widgetWithIcon(IconButton, AppIcons.rounded.save);

Finder get _addCardButton => find.byIcon(AppIcons.rounded.add);

Finder _cardMenu([int index = 0]) =>
    find.byIcon(AppIcons.rounded.moreHoriz).at(index);

const _failedSnackBar = 'Failed to save deck.';

// ------------------------------------------------------------------- actions

Future<void> _openNew(
  WidgetTester tester,
  AppDatabase db, {
  DeckSaveService? saveService,
}) => pumpApp(
  tester,
  const DeckBuilderPage(deckId: null),
  db: db,
  surfaceSize: _tall,
  asPushedRoute: true,
  overrides: [
    if (saveService != null)
      deckSaveServiceProvider.overrideWithValue(saveService),
  ],
);

Future<void> _openEdit(
  WidgetTester tester,
  AppDatabase db,
  String deckId,
) async {
  await pumpApp(
    tester,
    DeckBuilderPage(deckId: deckId),
    db: db,
    surfaceSize: _tall,
    asPushedRoute: true,
  );
  await pumpUntilFound(tester, find.text('Deck Builder'));
  await tester
      .pumpAndSettle(); // let the floating action button finish animating in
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

/// Taps save and waits for the save to finish, without waiting for the page
/// to close.
Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(_saveButton);
  await settle(tester, frames: 5);
}

/// Taps save and waits for the page to close.
Future<void> _saveAndClose(WidgetTester tester) async {
  await _tapSave(tester);
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------- data

Future<({String deckId, List<String> cardIds})> _seed(
  WidgetTester tester,
  AppDatabase db, {
  String name = 'Spanish',
  String? description = 'Basics',
  int cards = 2,
}) => tester.runReal(() async {
  final cardRepo = CardRepository(db: db);
  final deckId = await DeckRepository(db: db).createDeck(name, description);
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

Future<List<Deck>> _decks(WidgetTester tester, AppDatabase db) =>
    tester.runReal(() => db.select(db.decks).get());

Future<List<Flashcard>> _liveCards(
  WidgetTester tester,
  AppDatabase db,
  String deckId,
) => tester.runReal(() => CardRepository(db: db).readCards(deckId));

Future<Flashcard> _rawCard(WidgetTester tester, AppDatabase db, String id) =>
    tester.runReal(() async {
      final all = await db.select(db.cards).get();
      return all.firstWhere((c) => c.id == id);
    });

// --------------------------------------------------------------------- tests

void main() {
  group('new deck', () {
    testApp('starts with an empty form and one card', (tester, db) async {
      await _openNew(tester, db);

      expect(find.text('Deck Builder'), findsOneWidget);
      expect(_label('Name'), findsOneWidget);
      expect(_label('Description'), findsOneWidget);
      expect(find.text('Card #1'), findsOneWidget);
      expect(find.text('Card #2'), findsNothing);
      expect(_label('Term'), findsOneWidget);
      expect(_label('Definition'), findsOneWidget);
      expect(find.text('Add image'), findsNWidgets(2));
      expect(_text(tester, 'Name'), isEmpty);
    });

    testApp('the add button appends a card', (tester, db) async {
      await _openNew(tester, db);

      await _addCard(tester);

      expect(find.text('Card #2'), findsOneWidget);
      expect(_label('Term'), findsNWidgets(2));
      expect(_label('Definition'), findsNWidgets(2));
    });

    testApp('saving an empty form shows errors and writes nothing', (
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

    testApp('a whitespace-only name is rejected', (tester, db) async {
      await _openNew(tester, db);
      await _enter(tester, 'Name', '   ');
      await _fillCard(tester, term: 'hola', definition: 'hello');

      await tester.tap(_saveButton);
      await tester.pump();

      expect(find.text('Required'), findsOneWidget);
      expect(await _decks(tester, db), isEmpty);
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

      final decks = await _decks(tester, db);
      expect(decks, hasLength(1));
      expect(decks.single.name, 'Spanish');
      expect(decks.single.description, isNull);

      final cards = await _liveCards(tester, db, decks.single.id);
      expect(cards, hasLength(1));
      expect(cards.single.termText, 'hola');
      expect(cards.single.definitionText, 'hello');
      expect(cards.single.position, 0);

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

    testApp('swap exchanges the term and definition text', (tester, db) async {
      await _openNew(tester, db);
      await _fillCard(tester, term: 'front', definition: 'back');

      await _openCardMenu(tester, 0, 'Swap');

      expect(_text(tester, 'Term'), 'back');
      expect(_text(tester, 'Definition'), 'front');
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
      expect(find.text('Card #1'), findsOneWidget);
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
      expect(find.byType(DeckBuilderPage), findsNothing);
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
      expect(
        (await _rawCard(tester, db, seed.cardIds[0])).deletedAt,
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
      expect(cards, hasLength(3));
      expect(cards.map((c) => c.id).take(2), seed.cardIds);
      expect(cards.last.termText, 'new term');
      expect(cards.last.position, 2);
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
    });

    testApp('a side with only an image counts as filled in', (
      tester,
      db,
    ) async {
      final deckId = await tester.runReal(() async {
        final id = await DeckRepository(db: db).createDeck('Pictures', null);
        await CardRepository(db: db).createCard(
          id,
          position: 0,
          termImage: 'hash-1',
          definitionText: 'a cat',
        );
        return id;
      });
      await _openEdit(tester, db, deckId);

      await _saveAndClose(tester);

      expect(find.byType(DeckBuilderPage), findsNothing);
      final card = (await _liveCards(tester, db, deckId)).single;
      expect(card.termText, isNull);
      expect(card.termImage, 'hash-1');
    });

    // Sync scenarios: something changed underneath the open builder.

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
