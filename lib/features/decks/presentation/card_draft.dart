import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/decks/domain/card_data.dart';
import 'package:material_ui/material_ui.dart';

class CardDraft {
  CardDraft({
    this.id,
    String? termText,
    String? definitionText,
    this.termImage,
    this.definitionImage,
  }) : termController = TextEditingController(text: termText),
       definitionController = TextEditingController(text: definitionText);

  final String? id;
  final TextEditingController termController, definitionController;
  String? termImage, definitionImage;

  void swap() {
    final text = termController.text;
    termController.text = definitionController.text;
    definitionController.text = text;
    final image = termImage;
    termImage = definitionImage;
    definitionImage = image;
  }

  void dispose() {
    termController.dispose();
    definitionController.dispose();
  }

  factory CardDraft.fromDb(Flashcard c) => CardDraft(
    id: c.id,
    termText: c.termText,
    termImage: c.termImage,
    definitionText: c.definitionText,
    definitionImage: c.definitionImage,
  );

  CardData toData() => CardData(
    id: id,
    termText: termController.text.trim().isNotEmpty
        ? termController.text.trim()
        : null,
    termImage: termImage,
    definitionText: definitionController.text.trim().isNotEmpty
        ? definitionController.text.trim()
        : null,
    definitionImage: definitionImage,
  );
}
