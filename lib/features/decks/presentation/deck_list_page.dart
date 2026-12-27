import 'package:flas_/core/database/database.dart';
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
  final _searchController = TextEditingController();
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _searchController.clear();
    setState(() => _searching = false);
  }

  void _createDeck() => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const DeckBuilderPage(deckId: null)),
  );

  List<Deck> _filter(List<Deck> decks) {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) return decks;

    final pattern = RegExp(
      RegExp.escape(query),
      caseSensitive: query != query.toLowerCase(),
    );

    return [
      for (final d in decks)
        if (pattern.hasMatch(d.name) || pattern.hasMatch(d.description ?? ''))
          d,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _searching ? _searchBar() : _titleBar(),
      body: RefreshIndicator.adaptive(
        onRefresh: () => ref.read(syncServiceProvider).trigger(),
        child: ref
            .watch(decksProvider)
            .when(
              data: _deckList,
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

  AppBar _titleBar() => AppBar(
    title: const Text('flas_'),
    actions: [
      IconButton(
        onPressed: () => setState(() => _searching = true),
        icon: Icon(context.icons.search),
      ),
      IconButton(onPressed: _createDeck, icon: Icon(context.icons.create)),
    ],
  );

  AppBar _searchBar() => AppBar(
    leading: IconButton(
      onPressed: _closeSearch,
      icon: Icon(context.icons.arrowBack),
    ),
    title: TextField(
      controller: _searchController,
      autofocus: true,
      textInputAction: .search,
      decoration: const InputDecoration(
        hintText: 'Search decks',
        border: .none,
        enabledBorder: .none,
        focusedBorder: .none,
      ),
    ),
    actions: [
      if (_searchController.text.isNotEmpty)
        IconButton(
          onPressed: _searchController.clear,
          icon: Icon(context.icons.clear),
        ),
    ],
  );

  Widget _deckList(List<Deck> decks) {
    if (decks.isEmpty) return _emptyState();

    final matches = _filter(decks);
    return matches.isEmpty
        ? ListView(
            padding: .all(AppSpacing.screen),
            children: const [Text('No matching decks.', textAlign: .center)],
          )
        : ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: .onDrag,
            padding: .all(AppSpacing.screen),
            itemCount: matches.length,
            itemBuilder: (_, i) => DeckTile(deck: matches[i]),
            separatorBuilder: (_, _) => SizedBox(height: AppSpacing.medium),
          );
  }

  Widget _emptyState() => CustomScrollView(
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
                onPressed: _createDeck,
                label: const Text('Create'),
                icon: Icon(context.icons.add),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
