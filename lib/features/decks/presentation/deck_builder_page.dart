import 'package:flas_/core/constants.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/decks/domain/deck_form_data.dart';
import 'package:flas_/features/decks/presentation/card_draft.dart';
import 'package:flas_/features/decks/presentation/card_editor.dart';
import 'package:flas_/features/decks/presentation/deck_info_fields.dart';
import 'package:flas_/features/decks/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final _logger = Logger('DeckBuilderPage');

class DeckBuilderPage extends ConsumerStatefulWidget {
  const DeckBuilderPage({super.key, required this.deckId});

  final String? deckId;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _DeckBuilderPageState();
}

class _DeckBuilderPageState extends ConsumerState<DeckBuilderPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _cards = <CardDraft>[];
  final _removedCards = <String>{};

  bool _loading = true;
  bool _saving = false;

  bool get _isNewDeck => widget.deckId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    for (final c in _cards) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (_isNewDeck) {
      _cards.add(CardDraft());
      return setState(() => _loading = false);
    }

    final deck = await ref
        .read(deckRepositoryProvider)
        .readDeck(widget.deckId!);
    final cards = await ref
        .read(cardRepositoryProvider)
        .readCards(widget.deckId!);
    if (!mounted) return;

    setState(() {
      _nameController.text = deck?.name ?? '';
      _descriptionController.text = deck?.description ?? '';
      _cards.addAll(cards.map(CardDraft.fromDb));
      _loading = false;
    });
  }

  DeckFormData _collect() => DeckFormData(
    name: _nameController.text.trim(),
    description: _descriptionController.text.trim().isNotEmpty
        ? _descriptionController.text.trim()
        : null,
    cards: [for (final c in _cards) c.toData()],
    removedCardIds: _removedCards,
  );

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final saveService = ref.read(deckSaveServiceProvider);
      await (_isNewDeck
          ? saveService.create(_collect())
          : saveService.update(widget.deckId!, _collect()));
      if (mounted) Navigator.pop(context);
    } catch (e, st) {
      if (mounted) {
        setState(() => _saving = false);
        _logger.severe('Failed to save deck.', e, st);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to save deck.'),
            behavior: .floating,
          ),
        );
      }
    }
  }

  void _addCard() => setState(() => _cards.add(CardDraft()));

  void _moveCard(int oldIndex, int newIndex) =>
      setState(() => _cards.insert(newIndex, _cards.removeAt(oldIndex)));

  void _removeCard(CardDraft c) {
    setState(() {
      _cards.remove(c);
      if (c.id != null) _removedCards.add(c.id!);
    });
    // The removed editor still listens to the controllers until the next
    // frame, so disposing immediately would throw.
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Deck Builder'),
        actions: [
          IconButton(
            onPressed: _saving ? null : _submit,
            icon: Icon(context.icons.save),
          ),
        ],
      ),

      body: Form(
        key: _formKey,
        child: ReorderableListView(
          onReorderItem: _moveCard,

          header: Column(
            children: [
              DeckInfoFields(
                name: _nameController,
                description: _descriptionController,
              ),
              const Divider(thickness: 3),
            ],
          ),

          // FAB clearance
          footer: SizedBox(
            height:
                (Theme.of(context)
                        .floatingActionButtonTheme
                        .sizeConstraints
                        ?.minHeight ??
                    56) +
                kFloatingActionButtonMargin +
                MediaQuery.viewPaddingOf(context).bottom +
                screenMargin,
          ),

          children: [
            for (int i = 0; i < _cards.length; i++)
              CardEditor(
                key: ObjectKey(_cards[i]),
                card: _cards[i],
                index: i,
                onDelete: () => _removeCard(_cards[i]),
              ),
          ],
        ),
      ),

      floatingActionButton: FloatingActionButton(
        onPressed: _addCard,
        child: Icon(context.icons.add),
      ),
    );
  }
}
