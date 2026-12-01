import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/domain/card_data.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';

class DeckSaveService {
  const DeckSaveService({
    required this.db,
    required this.deckRepo,
    required this.cardRepo,
  });

  final AppDatabase db;
  final DeckRepository deckRepo;
  final CardRepository cardRepo;

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<void> create(DeckFormData form) async {
    _validateForm(form);

    await db.transaction(() async {
      await _validateImages(form);

      final deckId = await deckRepo.createDeck(form.name, form.description);
      for (int i = 0; i < form.cards.length; i++) {
        await _insertCard(deckId, i, form.cards[i]);
      }
    });
  }

  Future<void> update(String deckId, DeckFormData form) async {
    _validateForm(form);

    await db.transaction(() async {
      final deck = await deckRepo.readDeck(deckId);
      if (deck == null) {
        throw StateError('Deck $deckId does not exist or was deleted.');
      }
      await _validateImages(form);

      final oldCards = {
        for (final c in await cardRepo.readCards(deckId)) c.id: c,
      };
      _validateCardIds(deckId, form, oldCards);

      await _updateDeck(deck, form);
      await _saveCards(deckId, form, oldCards);
      await _deleteCards(form.removedCardIds, oldCards);
    });
  }

  Future<void> delete(String deckId) => deckRepo.deleteDeck(deckId);

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  Future<void> _updateDeck(Deck deck, DeckFormData form) async {
    if (deck.name == form.name && deck.description == form.description) return;
    await deckRepo.updateDeck(deck.id, form.name, form.description);
  }

  Future<void> _saveCards(
    String deckId,
    DeckFormData form,
    Map<String, Flashcard> oldCards,
  ) async {
    for (int i = 0; i < form.cards.length; i++) {
      final card = form.cards[i];
      final id = card.id;

      if (id == null) {
        await _insertCard(deckId, i, card);
      } else if (_changed(oldCards[id]!, card, i)) {
        await _updateCard(id, i, card);
      }
    }
  }

  Future<void> _deleteCards(
    Set<String> ids,
    Map<String, Flashcard> oldCards,
  ) async {
    for (final id in ids.where(oldCards.containsKey)) {
      await cardRepo.deleteCard(id);
    }
  }

  Future<void> _insertCard(String deckId, int position, CardData card) =>
      cardRepo.createCard(
        deckId,
        position: position,
        termText: card.termText,
        termImage: card.termImage,
        definitionText: card.definitionText,
        definitionImage: card.definitionImage,
      );

  Future<void> _updateCard(String id, int position, CardData card) =>
      cardRepo.updateCard(
        id,
        position: position,
        termText: card.termText,
        termImage: card.termImage,
        definitionText: card.definitionText,
        definitionImage: card.definitionImage,
      );

  bool _changed(Flashcard old, CardData card, int position) =>
      old.position != position ||
      old.termText != card.termText ||
      old.termImage != card.termImage ||
      old.definitionText != card.definitionText ||
      old.definitionImage != card.definitionImage;

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  void _validateForm(DeckFormData form) {
    if (form.name.trim().isEmpty) {
      throw ArgumentError.value(
        form.name,
        'form.name',
        'Deck name is required',
      );
    }

    for (int i = 0; i < form.cards.length; i++) {
      final c = form.cards[i];
      _requireContent(c.termText, c.termImage, 'form.cards[$i].term');
      _requireContent(
        c.definitionText,
        c.definitionImage,
        'form.cards[$i].definition',
      );
    }
  }

  void _requireContent(String? text, String? image, String name) {
    final hasContent =
        (text?.trim().isNotEmpty ?? false) || (image?.isNotEmpty ?? false);
    if (!hasContent) {
      throw ArgumentError.value(text, name, 'Add text or an image.');
    }
  }

  void _validateCardIds(
    String deckId,
    DeckFormData form,
    Map<String, Flashcard> oldCards,
  ) {
    final seen = <String>{};

    for (final card in form.cards) {
      final id = card.id;
      if (id == null) continue;

      if (!oldCards.containsKey(id)) {
        throw ArgumentError.value(
          id,
          'form.cards',
          'Card does not belong to deck $deckId or was deleted.',
        );
      }
      if (!seen.add(id)) {
        throw ArgumentError.value(id, 'form.cards', 'Duplicate card id.');
      }
    }
  }

  Future<void> _validateImages(DeckFormData form) async {
    final hashes = {
      for (final c in form.cards)
        ...[c.termImage, c.definitionImage].whereType<String>(),
    };
    if (hashes.isEmpty) return;

    final rows = await (db.select(
      db.mediaFiles,
    )..where((m) => m.hash.isIn(hashes))).get();

    final missing = hashes.difference(rows.map((m) => m.hash).toSet());
    if (missing.isNotEmpty) {
      throw ArgumentError.value(
        missing.first,
        'form.cards',
        'Image is not in the media store.',
      );
    }
  }
}
