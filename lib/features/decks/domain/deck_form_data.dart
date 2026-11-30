import 'package:flas_/features/decks/domain/card_data.dart';

class DeckFormData {
  const DeckFormData({
    required this.name,
    required this.description,
    required this.cards,
    this.removedCardIds = const {},
  });

  final String name;
  final String? description;
  final List<CardData> cards;
  final Set<String> removedCardIds;
}
