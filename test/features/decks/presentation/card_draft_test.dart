import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/presentation/card_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Builds the drift row the way it comes back from the database when the
  // user opens an existing deck for editing.
  Flashcard row({
    String id = 'card-1',
    String? termText = 'term',
    String? termImage,
    String? definitionText = 'definition',
    String? definitionImage,
  }) => Flashcard(
    id: id,
    deckId: 'deck-1',
    position: 0,
    termText: termText,
    termImage: termImage,
    definitionText: definitionText,
    definitionImage: definitionImage,
    updatedAt: 0,
    deletedAt: null,
    dirty: false,
  );

  group('a newly added card', () {
    test('shows the given text in the term and definition fields', () {
      final draft = CardDraft(termText: 'term', definitionText: 'definition');
      addTearDown(draft.dispose);

      expect(draft.termController.text, 'term');
      expect(draft.definitionController.text, 'definition');
    });

    test('shows empty fields and no images when nothing was given', () {
      final draft = CardDraft();
      addTearDown(draft.dispose);

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, isEmpty);
      expect(draft.id, isNull);
      expect(draft.termImage, isNull);
      expect(draft.definitionImage, isNull);
    });
  });

  group('swap (the Swap action in the card editor menu)', () {
    test('moves the term and its image to the definition side and back', () {
      final draft = CardDraft(
        termText: 'term',
        definitionText: 'definition',
        termImage: 'term-hash',
        definitionImage: 'definition-hash',
      );
      addTearDown(draft.dispose);

      draft.swap();

      expect(draft.termController.text, 'definition');
      expect(draft.definitionController.text, 'term');
      expect(draft.termImage, 'definition-hash');
      expect(draft.definitionImage, 'term-hash');

      draft.swap();

      expect(draft.termController.text, 'term');
      expect(draft.definitionController.text, 'definition');
      expect(draft.termImage, 'term-hash');
      expect(draft.definitionImage, 'definition-hash');
    });

    test('keeps an image picked after editing when the card is saved', () {
      final draft = CardDraft(termText: 'term', definitionText: 'definition');
      addTearDown(draft.dispose);

      // User picks an image for the term, then swaps the sides.
      draft.termImage = 'picked-hash';
      draft.swap();

      // What the save service receives must have the image on the
      // definition side, matching the swapped text.
      final data = draft.toData();
      expect(data.termText, 'definition');
      expect(data.termImage, isNull);
      expect(data.definitionText, 'term');
      expect(data.definitionImage, 'picked-hash');
    });

    test('moves a one-sided card fully to the other side', () {
      final draft = CardDraft(termText: 'only term', definitionImage: 'hash');
      addTearDown(draft.dispose);

      draft.swap();

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, 'only term');
      expect(draft.termImage, 'hash');
      expect(draft.definitionImage, isNull);
    });

    test('does not touch the card id', () {
      final draft = CardDraft.fromDb(row(id: 'card-9'));
      addTearDown(draft.dispose);

      draft.swap();

      expect(draft.id, 'card-9');
    });

    test('notifies the fields so the clear buttons update', () {
      final draft = CardDraft(termText: 'a', definitionText: 'b');
      addTearDown(draft.dispose);

      var termNotified = 0;
      var definitionNotified = 0;
      draft.termController.addListener(() => termNotified++);
      draft.definitionController.addListener(() => definitionNotified++);

      draft.swap();

      expect(termNotified, greaterThan(0));
      expect(definitionNotified, greaterThan(0));
    });
  });

  group(
    'toData (what gets handed to the save when the user saves the deck)',
    () {
      test('keeps the text the user typed, including inner whitespace', () {
        final draft = CardDraft(termText: 'two  words\nsecond line');
        addTearDown(draft.dispose);

        expect(draft.toData().termText, 'two  words\nsecond line');
      });

      test('trims surrounding whitespace from both sides', () {
        final draft = CardDraft(
          termText: '  term \n',
          definitionText: '\tdefinition  ',
        );
        addTearDown(draft.dispose);

        final data = draft.toData();

        expect(data.termText, 'term');
        expect(data.definitionText, 'definition');
        // Trimming must not feed back into the fields the user sees.
        expect(draft.termController.text, '  term \n');
        expect(draft.definitionController.text, '\tdefinition  ');
      });

      test(
        'turns a side with only whitespace into an image/text-less side',
        () {
          for (final blank in ['', '   ', '\n\t', ' 　']) {
            final draft = CardDraft(termText: blank, definitionText: blank);
            addTearDown(draft.dispose);

            final data = draft.toData();

            expect(data.termText, isNull, reason: 'term: ${blank.codeUnits}');
            expect(
              data.definitionText,
              isNull,
              reason: 'definition: ${blank.codeUnits}',
            );
          }
        },
      );

      test('keeps an image-only side as text null with the image intact', () {
        final draft = CardDraft(
          termImage: 'hash',
          definitionText: 'definition',
        );
        addTearDown(draft.dispose);

        final data = draft.toData();

        expect(data.termText, isNull);
        expect(data.termImage, 'hash');
      });

      test(
        'picks up edits and image changes made after the card was opened',
        () {
          final draft = CardDraft.fromDb(row(termText: 'old'));
          addTearDown(draft.dispose);

          draft.termController.text = 'typed by the user';
          draft.definitionController.text = 'also typed';
          draft.termImage = 'picked-later';
          draft.definitionImage = null;

          final data = draft.toData();

          expect(data.id, 'card-1');
          expect(data.termText, 'typed by the user');
          expect(data.definitionText, 'also typed');
          expect(data.termImage, 'picked-later');
          expect(data.definitionImage, isNull);
        },
      );

      test('passes emoji, rtl and markup-like text through untouched', () {
        final strings = [
          '\u{1F600}\u{1F468}\u200D\u{1F469}\u200D\u{1F467}',
          '\u202Eright-to-left override',
          "Robert'); DROP TABLE cards;--",
          '<b>bold</b> & "quotes"',
        ];

        for (final s in strings) {
          final draft = CardDraft(termText: s, definitionText: s);
          addTearDown(draft.dispose);

          final data = draft.toData();

          expect(data.termText, s);
          expect(data.definitionText, s);
        }
      });

      test('a card that was never saved yet has a null id', () {
        final draft = CardDraft(termText: 'a', definitionText: 'b');
        addTearDown(draft.dispose);

        expect(draft.toData().id, isNull);
      });
    },
  );

  group('fromDb (opening an existing card for editing)', () {
    test('fills every field from the stored card', () {
      final draft = CardDraft.fromDb(
        row(
          id: 'card-9',
          termText: 'term',
          termImage: 'term-hash',
          definitionText: 'definition',
          definitionImage: 'definition-hash',
        ),
      );
      addTearDown(draft.dispose);

      expect(draft.id, 'card-9');
      expect(draft.termController.text, 'term');
      expect(draft.definitionController.text, 'definition');
      expect(draft.termImage, 'term-hash');
      expect(draft.definitionImage, 'definition-hash');
    });

    test('shows empty fields for cards with null columns', () {
      final draft = CardDraft.fromDb(row(termText: null, definitionText: null));
      addTearDown(draft.dispose);

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, isEmpty);
      expect(draft.termImage, isNull);
      expect(draft.definitionImage, isNull);
    });

    test('saving an unedited card writes back exactly what was stored', () {
      final stored = row(
        termText: 'term',
        termImage: 'term-hash',
        definitionText: null,
        definitionImage: 'definition-hash',
      );
      final draft = CardDraft.fromDb(stored);
      addTearDown(draft.dispose);

      final data = draft.toData();

      expect(data.id, stored.id);
      expect(data.termText, stored.termText);
      expect(data.termImage, stored.termImage);
      expect(data.definitionText, stored.definitionText);
      expect(data.definitionImage, stored.definitionImage);
    });
  });

  group('dispose (deleting the card from the deck)', () {
    test('disposes both field controllers', () {
      final draft = CardDraft(termText: 'a', definitionText: 'b');

      draft.dispose();

      expect(() => draft.termController.text = 'x', throwsA(isA<Error>()));
      expect(
        () => draft.definitionController.text = 'x',
        throwsA(isA<Error>()),
      );
    });
  });
}
