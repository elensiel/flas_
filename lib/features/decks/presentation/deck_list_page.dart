import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/decks/presentation/deck_builder_page.dart';
import 'package:flas_/features/decks/presentation/deck_tile.dart';
import 'package:flas_/features/decks/providers.dart';
import 'package:flas_/features/sync/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final _logger = Logger('DeckListPage');

class DeckListPage extends ConsumerStatefulWidget {
  const DeckListPage({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _DeckListPageState();
}

class _DeckListPageState extends ConsumerState<DeckListPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('flas_'),
        actions: [
          // todo
          // IconButton(onPressed: null, icon: Icon(context.icons.search)),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const DeckBuilderPage(deckId: null),
              ),
            ),
            icon: Icon(context.icons.create),
          ),
        ],
      ),

      body: RefreshIndicator.adaptive(
        onRefresh: () => ref.read(syncServiceProvider).trigger(),
        child: ref
            .watch(decksProvider)
            .when(
              data: (decks) => decks.isEmpty
                  ? CustomScrollView(
                      slivers: [
                        SliverFillRemaining(
                          child: Center(
                            child: Column(
                              mainAxisSize: .min,
                              spacing: AppSpacing.medium,
                              children: [
                                Icon(context.icons.style),
                                const Text('No decks yet.'),
                                FilledButton.icon(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const DeckBuilderPage(deckId: null),
                                    ),
                                  ),
                                  label: const Text('Create'),
                                  icon: Icon(context.icons.add),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: .all(AppSpacing.screen),
                      itemCount: decks.length,
                      itemBuilder: (_, int i) => DeckTile(deck: decks[i]),
                      separatorBuilder: (_, _) =>
                          SizedBox(height: AppSpacing.medium),
                    ),
              error: (e, st) {
                _logger.severe('Failed to load decks.', e, st);
                return Center(child: Text('$e'));
              },
              loading: () =>
                  const Center(child: CircularProgressIndicator.adaptive()),
            ),
      ),
    );
  }
}
