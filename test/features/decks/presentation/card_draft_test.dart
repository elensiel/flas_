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
    // A null id is how the save service tells a new card from an existing one.
    test('starts with empty fields, no images and no id', () {
      final draft = CardDraft();
      addTearDown(draft.dispose);

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, isEmpty);
      expect(draft.id, isNull);
      expect(draft.termImage, isNull);
      expect(draft.definitionImage, isNull);
      expect(draft.toData().id, isNull);
    });
  });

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

    // Image-only sides arrive as null text, from local edits and from pulls.
    test('shows empty fields for cards with null columns', () {
      final draft = CardDraft.fromDb(row(termText: null, definitionText: null));
      addTearDown(draft.dispose);

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, isEmpty);
      expect(draft.termImage, isNull);
      expect(draft.definitionImage, isNull);
    });

    // Saving without edits must not look like a change to the save service.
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

      draft.termImage = 'picked-hash';
      draft.swap();

      // The image must follow its text to the definition side.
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

    // A lost id would make the save insert a new card and leave the old one.
    test('does not touch the card id', () {
      final draft = CardDraft.fromDb(row(id: 'card-9'));
      addTearDown(draft.dispose);

      draft.swap();

      expect(draft.id, 'card-9');
      expect(draft.toData().id, 'card-9');
    });
  });

  group('toData (what gets handed to the save when the user saves)', () {
    test('trims the outside of the text and keeps the inside', () {
      final draft = CardDraft(
        termText: '  two  words\nsecond line \n',
        definitionText: '\tdefinition  ',
      );
      addTearDown(draft.dispose);

      final data = draft.toData();

      expect(data.termText, 'two  words\nsecond line');
      expect(data.definitionText, 'definition');
      // Trimming must not change what the user sees in the fields.
      expect(draft.termController.text, '  two  words\nsecond line \n');
      expect(draft.definitionController.text, '\tdefinition  ');
    });

    // With an image on the side, a whitespace-only text passes validation.
    test('turns whitespace-only text into null', () {
      for (final blank in ['', '   ', '\n\t', '\u00A0 \u3000']) {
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
    });

    test('keeps an image-only side with null text and the image intact', () {
      final draft = CardDraft(termImage: 'hash', definitionText: 'definition');
      addTearDown(draft.dispose);

      final data = draft.toData();

      expect(data.termText, isNull);
      expect(data.termImage, 'hash');
    });

    test('picks up edits and image changes made after the card was opened', () {
      final draft = CardDraft.fromDb(
        row(termText: 'old', definitionImage: 'old-hash'),
      );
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
