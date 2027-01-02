import 'dart:convert';
import 'dart:io';

import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/study/presentation/flashcard_view.dart';
import 'package:flas_/features/study/presentation/study_session_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==';

Future<({Deck deck, List<String> cardIds})> _seed(
  WidgetTester tester,
  AppDatabase db, {
  int cards = 3,
}) => tester.runReal(() async {
  final decks = DeckRepository(db: db);
  final id = await decks.createDeck('Spanish', null);
  final ids = <String>[];
  for (var i = 0; i < cards; i++) {
    ids.add(
      await CardRepository(db: db).createCard(
        id,
        position: i,
        termText: 'term $i',
        definitionText: 'definition $i',
      ),
    );
  }
  return (deck: (await decks.readDeck(id))!, cardIds: ids);
});

Future<void> _finish(WidgetTester tester) async {
  await settle(tester);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  AppDatabase db,
  Deck deck, {
  AppearanceSettings appearance = const AppearanceSettings(),
  Size? size,
}) async {
  await pumpApp(
    tester,
    StudySessionPage(deck: deck),
    db: db,
    appearance: appearance,
    surfaceSize: size,
  );
  await _finish(tester);
}

Future<void> _write(WidgetTester tester, Future<void> Function() change) async {
  await tester.runReal(change);
  await _finish(tester);
}

Future<File> _storeImage(WidgetTester tester, AppDatabase db) async {
  final dir = Directory.systemTemp.createTempSync('study_test_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/image')..writeAsBytesSync(base64Decode(_png));
  await tester.runReal(
    () => db
        .into(db.mediaFiles)
        .insert(MediaFilesCompanion.insert(hash: 'hash', path: file.path)),
  );
  return file;
}

// Both sides can be in the tree, so only the side that takes hits counts.
Finder _visible(String text) => find.text(text).hitTestable();

Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.bySubtype<OutlinedButton>(),
);

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<OutlinedButton>(_button(label)).onPressed != null;

Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(_button(label));
  await _finish(tester);
}

Future<void> _flip(WidgetTester tester) async {
  await tester.tap(find.byType(FlashcardView));
  await _finish(tester);
}

void main() {
  group('studying offline', () {
    testApp('starts on the term of the first card', (tester, db) async {
      final seed = await _seed(tester, db);

      await _open(tester, db, seed.deck);

      expect(find.text('Spanish'), findsOneWidget);
      expect(_visible('term 0'), findsOneWidget);
      expect(_visible('definition 0'), findsNothing);
      expect(_enabled(tester, 'Previous'), isFalse);
      expect(_enabled(tester, 'Next'), isTrue);
    });

    testApp('walks through the cards in order and back', (tester, db) async {
      final seed = await _seed(tester, db);
      await _open(tester, db, seed.deck);

      await _press(tester, 'Next');
      expect(_visible('term 1'), findsOneWidget);
      await _press(tester, 'Next');
      expect(_visible('term 2'), findsOneWidget);
      expect(_enabled(tester, 'Next'), isFalse);

      await _press(tester, 'Previous');
      expect(_visible('term 1'), findsOneWidget);
    });

    testApp('a single card disables both buttons', (tester, db) async {
      final seed = await _seed(tester, db, cards: 1);

      await _open(tester, db, seed.deck);

      expect(_enabled(tester, 'Previous'), isFalse);
      expect(_enabled(tester, 'Next'), isFalse);
    });

    testApp('an empty deck says so', (tester, db) async {
      final seed = await _seed(tester, db, cards: 0);

      await _open(tester, db, seed.deck);

      expect(find.text('No cards'), findsOneWidget);
      expect(_enabled(tester, 'Previous'), isFalse);
      expect(_enabled(tester, 'Next'), isFalse);
    });

    testApp('tapping flips the card and flips it back', (tester, db) async {
      final seed = await _seed(tester, db);
      await _open(tester, db, seed.deck);

      await _flip(tester);
      expect(_visible('definition 0'), findsOneWidget);
      expect(_visible('term 0'), findsNothing);

      await _flip(tester);
      expect(_visible('term 0'), findsOneWidget);
    });

    testApp('the next card starts on its term', (tester, db) async {
      final seed = await _seed(tester, db);
      await _open(tester, db, seed.deck);
      await _flip(tester);

      await _press(tester, 'Next');

      expect(_visible('term 1'), findsOneWidget);
      expect(_visible('definition 1'), findsNothing);
    });

    testApp('cards flip with animations off', (tester, db) async {
      final seed = await _seed(tester, db);
      await _open(
        tester,
        db,
        seed.deck,
        appearance: const AppearanceSettings(motion: .off),
      );

      await _flip(tester);

      expect(_visible('definition 0'), findsOneWidget);
    });

    testApp('shows a locally stored image', (tester, db) async {
      final seed = await _seed(tester, db, cards: 0);
      await _storeImage(tester, db);
      await tester.runReal(
        () => CardRepository(db: db).createCard(
          seed.deck.id,
          position: 0,
          termImage: 'hash',
          definitionText: 'a cat',
        ),
      );

      await _open(tester, db, seed.deck);

      expect(find.byType(Image), findsWidgets);
    });

    testApp('long text fits on a small screen', (tester, db) async {
      final seed = await _seed(tester, db, cards: 0);
      await tester.runReal(
        () => CardRepository(db: db).createCard(
          seed.deck.id,
          position: 0,
          termText: 'word ' * 500,
          definitionText: 'd',
        ),
      );

      await _open(tester, db, seed.deck, size: const Size(360, 640));

      expect(find.textContaining('word'), findsOneWidget);
    });
  });

  group('a sync changes the deck during a session', () {
    testApp('an edited card updates on screen', (tester, db) async {
      final seed = await _seed(tester, db);
      await _open(tester, db, seed.deck);

      await _write(
        tester,
        () => CardRepository(db: db).updateCard(
          seed.cardIds.first,
          position: 0,
          termText: 'edited',
          definitionText: 'definition 0',
        ),
      );

      expect(_visible('edited'), findsOneWidget);
    });

    testApp('an added card can be reached', (tester, db) async {
      final seed = await _seed(tester, db, cards: 1);
      await _open(tester, db, seed.deck);

      await _write(
        tester,
        () => CardRepository(db: db).createCard(
          seed.deck.id,
          position: 1,
          termText: 'added',
          definitionText: 'd',
        ),
      );
      await _press(tester, 'Next');

      expect(_visible('added'), findsOneWidget);
    });

    testApp('removing the last card while on it shows the one before', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db);
      await _open(tester, db, seed.deck);
      await _press(tester, 'Next');
      await _press(tester, 'Next');

      await _write(
        tester,
        () => CardRepository(db: db).deleteCard(seed.cardIds.last),
      );

      expect(_visible('term 1'), findsOneWidget);
      expect(_enabled(tester, 'Next'), isFalse);
    });

    testApp('Previous still works after several cards are removed', (
      tester,
      db,
    ) async {
      final seed = await _seed(tester, db, cards: 5);
      await _open(tester, db, seed.deck);
      for (var i = 0; i < 4; i++) {
        await _press(tester, 'Next');
      }

      await _write(
        tester,
        () => db.transaction(() async {
          for (final id in seed.cardIds.skip(2)) {
            await CardRepository(db: db).deleteCard(id);
          }
        }),
      );
      await _press(tester, 'Previous');

      expect(_visible('term 0'), findsOneWidget);
    });

    testApp('a deleted deck leaves an empty session', (tester, db) async {
      final seed = await _seed(tester, db);
      await _open(tester, db, seed.deck);

      await _write(
        tester,
        () => DeckRepository(db: db).deleteDeck(seed.deck.id),
      );

      expect(find.text('No cards'), findsOneWidget);
      expect(_enabled(tester, 'Previous'), isFalse);
      expect(_enabled(tester, 'Next'), isFalse);
    });

    testApp('an image appears once it has downloaded', (tester, db) async {
      final seed = await _seed(tester, db, cards: 0);
      await tester.runReal(
        () => CardRepository(db: db).createCard(
          seed.deck.id,
          position: 0,
          termImage: 'hash',
          definitionText: 'a cat',
        ),
      );
      await _open(tester, db, seed.deck);
      expect(find.byType(Image), findsNothing);

      await _storeImage(tester, db);
      await _finish(tester);

      expect(find.byType(Image), findsWidgets);
    });
  });
}
