import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/data/card_repository.dart';
import 'package:flas_/features/decks/data/deck_repository.dart';
import 'package:flas_/features/decks/domain/card_data.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';
import 'package:logging/logging.dart';

final _logger = Logger('DeckSaveService');

class DeckSaveService {
  const DeckSaveService({
    required this.db,
    required this.deckRepo,
    required this.cardRepo,
    this.onChanged,
  });

  final AppDatabase db;
  final DeckRepository deckRepo;
  final CardRepository cardRepo;
  final void Function()? onChanged;

  Future<void> create(DeckFormData form) async {
    await db.transaction(() async {
      final deckId = await deckRepo.createDeck(form.name, form.description);
      for (int i = 0; i < form.cards.length; i++) {
        await _insertCard(deckId, i, form.cards[i]);
      }
    });
    onChanged?.call();
  }

  Future<void> update(String deckId, DeckFormData form) async {
    await db.transaction(() async {
      final deck = await deckRepo.readDeck(deckId);
      if (deck == null) {
        throw StateError('Deck $deckId does not exist or was deleted.');
      }

      final oldCardsById = {
        for (final c in await cardRepo.readCards(deckId)) c.id: c,
      };

      // Existing cards must belong to this deck and appear only once.
      // A null id marks a new card.
      final seen = <String>{};
      for (final c in form.cards) {
        final id = c.id;
        if (id == null) continue;
        if (!oldCardsById.containsKey(id)) {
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

      // Writes are skipped when nothing changed so updatedAt and the dirty
      // flag are not bumped needlessly.
      if (deck.name != form.name || deck.description != form.description) {
        await deckRepo.updateDeck(deckId, form.name, form.description);
      }

      for (int i = 0; i < form.cards.length; i++) {
        final c = form.cards[i];
        if (c.id == null) {
          await _insertCard(deckId, i, c);
        } else if (_cardChanged(oldCardsById[c.id]!, c, i)) {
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

      // Unlike form.cards, unknown removal ids are skipped instead of
      // rejected, so a stale or repeated removal cannot fail the whole save
      // or touch a card from another deck.
      for (final id in form.removedCardIds) {
        if (!oldCardsById.containsKey(id)) {
          _logger.warning('Ignoring removal of unknown card $id in $deckId.');
          continue;
        }
        await cardRepo.deleteCard(id);
      }
    });
    onChanged?.call();
  }

  Future<void> delete(String deckId) async {
    await deckRepo.deleteDeck(deckId);
    onChanged?.call();
  }

  Future<void> _insertCard(String deckId, int position, CardData card) async =>
      await cardRepo.createCard(
        deckId,
        position: position,
        termText: card.termText,
        termImage: card.termImage,
        definitionText: card.definitionText,
        definitionImage: card.definitionImage,
      );

  bool _cardChanged(Flashcard old, CardData c, int position) =>
      old.position != position ||
      old.termText != c.termText ||
      old.termImage != c.termImage ||
      old.definitionText != c.definitionText ||
      old.definitionImage != c.definitionImage;
}
