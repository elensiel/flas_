import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/decks/providers.dart';
import 'package:flas_/features/study/presentation/flashcard_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final _logger = Logger('StudySessionPage');

class StudySessionPage extends ConsumerStatefulWidget {
  const StudySessionPage({super.key, required this.deck});

  final Deck deck;

  @override
  ConsumerState<StudySessionPage> createState() => _StudySessionPageState();
}

class _StudySessionPageState extends ConsumerState<StudySessionPage> {
  int _cardIndex = 0;

  void _move(int delta, int length) {
    final next = _cardIndex.clamp(0, length - 1) + delta;
    if (next >= 0 && next < length) setState(() => _cardIndex = next);
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(cardsProvider(widget.deck.id));
    final cardCount = cards.value?.length ?? 0;
    final currentIndex = cardCount == 0
        ? 0
        : _cardIndex.clamp(0, cardCount - 1);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deck.name),
        centerTitle: true,
        actions: [
          // todo
          // const IconButton(onPressed: null, icon: Icon(Icons.shuffle_rounded)),
        ],
      ),

      body: cards.when(
        data: (cards) {
          if (cards.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: .min,
                spacing: AppSpacing.medium,
                children: [
                  Icon(
                    context.icons.style,
                    size: 56,
                    color: colors.outlineVariant,
                  ),
                  Text('No cards', style: theme.textTheme.titleMedium),
                ],
              ),
            );
          }

          final card = cards[currentIndex];
          return Padding(
            padding: .all(AppSpacing.screen),
            child: Column(
              children: [
                Expanded(
                  child: FlashcardView(
                    key: ValueKey(card.id),
                    termText: card.termText,
                    termImage: card.termImage,
                    definitionText: card.definitionText,
                    definitionImage: card.definitionImage,
                  ),
                ),
              ],
            ),
          );
        },
        error: (e, st) {
          _logger.severe('Failed to load cards.', e, st);
          return Center(child: Text('$e'));
        },
        loading: () =>
            const Center(child: CircularProgressIndicator.adaptive()),
      ),

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: .all(AppSpacing.screen),
          child: Row(
            spacing: AppSpacing.medium,
            children: [
              _actionButton(
                currentIndex > 0 ? () => _move(-1, cardCount) : null,
                'Previous',
                Icon(context.icons.arrowBack),
              ),
              _actionButton(
                currentIndex < cardCount - 1 ? () => _move(1, cardCount) : null,
                'Next',
                Icon(context.icons.arrowForward),
                iconAlignment: .end,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
    Function()? onPressed,
    String label,
    Icon icon, {
    IconAlignment? iconAlignment,
  }) => Expanded(
    child: OutlinedButton.icon(
      onPressed: onPressed,
      label: Text(label),
      icon: icon,
      iconAlignment: iconAlignment,
    ),
  );
}
