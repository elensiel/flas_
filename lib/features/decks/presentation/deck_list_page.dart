import 'package:flas_/core/constants.dart';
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
  Future<void> _refresh(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(syncServiceProvider).sync();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Sync failed: $e'), behavior: .floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final decks = ref.watch(decksProvider);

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
        onRefresh: () => _refresh(context),
        child: decks.when(
          data: (data) => data.isEmpty
              ? CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      child: Center(
                        child: Column(
                          mainAxisSize: .min,
                          spacing: 12,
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
                  padding: const .all(screenMargin),
                  itemCount: data.length,
                  itemBuilder: (_, int i) => DeckTile(deck: data[i]),
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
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
