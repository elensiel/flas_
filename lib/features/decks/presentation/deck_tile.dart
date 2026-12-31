import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/core/widgets/show_app_modal_bottom_sheet.dart';
import 'package:flas_/features/decks/presentation/deck_builder_page.dart';
import 'package:flas_/features/decks/providers.dart';
import 'package:flas_/features/study/presentation/study_session_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class DeckTile extends ConsumerWidget {
  const DeckTile({super.key, required this.deck});

  final Deck deck;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    // Read the service before showing the dialog because the widget may be
    // disposed while the dialog is open (e.g. due to a remote deletion).
    // This prevents accessing an invalid WidgetRef when the callback executes.
    final service = ref.read(deckSaveServiceProvider);
    await showAdaptiveDialog(
      context: context,
      builder: (dialogContext) => AlertDialog.adaptive(
        title: const Text('Delete deck?'),
        content: Text(
          '"${deck.name}" and its cards will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              service.delete(deck.id);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;

    showAppModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: .min,
          children: [
            ListTile(
              leading: Icon(sheetContext.icons.playArrow),
              title: const Text('Study'),
              onTap: () {
                Navigator.pop(sheetContext);
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StudySessionPage(deck: deck),
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(sheetContext.icons.edit),
              title: const Text('Edit'),
              onTap: () {
                Navigator.pop(sheetContext);
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DeckBuilderPage(deckId: deck.id),
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(sheetContext.icons.delete, color: colors.error),
              title: Text('Delete', style: TextStyle(color: colors.error)),
              onTap: () {
                Navigator.pop(sheetContext);
                if (!context.mounted) return;
                _confirmDelete(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardCount = ref.watch(cardCountProvider(deck.id)).value ?? 0;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      child: InkWell(
        onTap: () => _showActions(context, ref),
        child: Padding(
          padding: .all(AppSpacing.large),
          child: Row(
            children: [
              // wrapped in Expanded to accommodate the text overflow.
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: AppSpacing.extraSmall,
                  children: [
                    Text(
                      deck.name,
                      overflow: .ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: .w600,
                      ),
                    ),
                    Text(
                      deck.description ?? '',
                      maxLines: 2,
                      overflow: .ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const .symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  border: .all(color: colors.outlineVariant, width: 1.5),
                  borderRadius: .circular(20),
                ),
                child: Text(
                  '$cardCount ${cardCount == 1 ? 'card' : 'cards'}',
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
