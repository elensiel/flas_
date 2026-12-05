import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/presentation/card_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

  group('constructor', () {
    test('puts the given text into the controllers', () {
      final draft = CardDraft(termText: 'term', definitionText: 'definition');
      addTearDown(draft.dispose);

      expect(draft.termController.text, 'term');
      expect(draft.definitionController.text, 'definition');
    });

    test('null text gives empty controllers', () {
      final draft = CardDraft();
      addTearDown(draft.dispose);

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, isEmpty);
    });

    test('a new draft has no id and no images', () {
      final draft = CardDraft();
      addTearDown(draft.dispose);

      expect(draft.id, isNull);
      expect(draft.termImage, isNull);
      expect(draft.definitionImage, isNull);
    });
  });

  group('swap', () {
    test('swaps text and images between sides', () {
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
    });

    test('swapping twice restores the original card', () {
      final draft = CardDraft(
        termText: 'term',
        definitionText: 'definition',
        termImage: 'term-hash',
      );
      addTearDown(draft.dispose);

      draft
        ..swap()
        ..swap();

      expect(draft.termController.text, 'term');
      expect(draft.definitionController.text, 'definition');
      expect(draft.termImage, 'term-hash');
      expect(draft.definitionImage, isNull);
    });

    test('moves a one-sided card to the other side', () {
      final draft = CardDraft(termText: 'only term', definitionImage: 'hash');
      addTearDown(draft.dispose);

      draft.swap();

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, 'only term');
      expect(draft.termImage, 'hash');
      expect(draft.definitionImage, isNull);
    });

    test('keeps the id', () {
      final draft = CardDraft(id: 'card-1', termText: 'a', definitionText: 'b');
      addTearDown(draft.dispose);

      draft.swap();

      expect(draft.id, 'card-1');
    });

    test('notifies controller listeners so the clear button can update', () {
      final draft = CardDraft(termText: 'a');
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

  group('toData', () {
    test('trims surrounding whitespace from text', () {
      final draft = CardDraft(
        termText: '  term \n',
        definitionText: '\tdefinition  ',
      );
      addTearDown(draft.dispose);

      final data = draft.toData();

      expect(data.termText, 'term');
      expect(data.definitionText, 'definition');
    });

    test('blank text becomes null', () {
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

    test('keeps whitespace inside the text', () {
      final draft = CardDraft(termText: 'two  words\nsecond line');
      addTearDown(draft.dispose);

      expect(draft.toData().termText, 'two  words\nsecond line');
    });

    test('passes the id and images through', () {
      final draft = CardDraft(
        id: 'card-1',
        termText: 'a',
        definitionText: 'b',
        termImage: 'term-hash',
        definitionImage: 'definition-hash',
      );
      addTearDown(draft.dispose);

      final data = draft.toData();

      expect(data.id, 'card-1');
      expect(data.termImage, 'term-hash');
      expect(data.definitionImage, 'definition-hash');
    });

    test('a new draft produces data with a null id', () {
      final draft = CardDraft(termText: 'a', definitionText: 'b');
      addTearDown(draft.dispose);

      expect(draft.toData().id, isNull);
    });

    test('an image-only side has null text and keeps the image', () {
      final draft = CardDraft(termImage: 'hash', definitionText: 'definition');
      addTearDown(draft.dispose);

      final data = draft.toData();

      expect(data.termText, isNull);
      expect(data.termImage, 'hash');
    });

    test('reflects edits made after construction', () {
      final draft = CardDraft(termText: 'old');
      addTearDown(draft.dispose);

      draft.termController.text = 'typed by the user';
      draft.definitionController.text = 'also typed';
      draft.termImage = 'picked-later';
      draft.definitionImage = 'also-picked';

      final data = draft.toData();
      expect(data.termText, 'typed by the user');
      expect(data.definitionText, 'also typed');
      expect(data.termImage, 'picked-later');
      expect(data.definitionImage, 'also-picked');
    });

    test('reflects an image being removed', () {
      final draft = CardDraft(termText: 'a', termImage: 'hash');
      addTearDown(draft.dispose);

      draft.termImage = null;

      expect(draft.toData().termImage, isNull);
    });

    test('does not modify the controllers', () {
      final draft = CardDraft(termText: '  padded  ', definitionText: ' ');
      addTearDown(draft.dispose);

      draft.toData();

      expect(draft.termController.text, '  padded  ');
      expect(draft.definitionController.text, ' ');
    });

    test('preserves emoji, right-to-left text and markup-like input', () {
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
  });

  group('fromDb', () {
    test('maps every field', () {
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

    test('null columns give empty controllers and null images', () {
      final draft = CardDraft.fromDb(row(termText: null, definitionText: null));
      addTearDown(draft.dispose);

      expect(draft.termController.text, isEmpty);
      expect(draft.definitionController.text, isEmpty);
      expect(draft.termImage, isNull);
      expect(draft.definitionImage, isNull);
    });

    test('toData of an unedited draft matches the stored card', () {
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

  group('dispose', () {
    test('disposes both controllers', () {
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
