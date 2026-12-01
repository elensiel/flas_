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

  Future<void> create(DeckFormData form) async {
    await db.transaction(() async {
      final deckId = await deckRepo.createDeck(form.name, form.description);
      for (int i = 0; i < form.cards.length; i++) {
        await _insert(deckId, i, form.cards[i]);
      }
    });
  }

  Future<void> update(String deckId, DeckFormData form) async {
    await db.transaction(() async {
      final deck = await deckRepo.readDeck(deckId);
      if (deck?.name != form.name || deck?.description != form.description) {
        await deckRepo.updateDeck(deckId, form.name, form.description);
      }

      final oldCardsById = {
        for (final c in await cardRepo.readCards(deckId)) c.id: c,
      };

      for (int i = 0; i < form.cards.length; i++) {
        final c = form.cards[i];
        if (c.id == null) {
          await cardRepo.createCard(
            deckId,
            position: i,
            termText: c.termText,
            termImage: c.termImage,
            definitionText: c.definitionText,
            definitionImage: c.definitionImage,
          );
        } else if (_changed(oldCardsById[c.id], c, i)) {
          await cardRepo.updateCard(
            c.id!,
            position: i,
            termText: c.termText,
            termImage: c.termImage,
            definitionText: c.definitionText,
            definitionImage: c.definitionImage,
          );
        }
      }

      for (final id in form.removedCardIds) {
        await cardRepo.deleteCard(id);
      }
    });
  }

  Future<void> delete(String deckId) async => await deckRepo.deleteDeck(deckId);

  Future<void> _insert(String deckId, int position, CardData card) async {
    await cardRepo.createCard(
      deckId,
      position: position,
      termText: card.termText,
      termImage: card.termImage,
      definitionText: card.definitionText,
      definitionImage: card.definitionImage,
    );
  }

  bool _changed(Flashcard? old, CardData c, int position) =>
      old == null ||
      old.position != position ||
      old.termText != c.termText ||
      old.termImage != c.termImage ||
      old.definitionText != c.definitionText ||
      old.definitionImage != c.definitionImage;
}
