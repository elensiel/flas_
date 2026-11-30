import 'package:flas_/core/constants.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/decks/presentation/card_draft.dart';
import 'package:flas_/features/decks/presentation/clearable_text_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum _Action { swap, delete }

class CardEditor extends ConsumerStatefulWidget {
  const CardEditor({
    super.key,
    required this.card,
    required this.index,
    required this.onDelete,
  });

  final CardDraft card;
  final int index;
  final VoidCallback onDelete;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _CardEditorState();
}

class _CardEditorState extends ConsumerState<CardEditor> {
  final _termKey = GlobalKey<FormFieldState<String>>();
  final _definitionKey = GlobalKey<FormFieldState<String>>();

  CardDraft get _card => widget.card;

  void _onAction(_Action action) {
    switch (action) {
      case .swap:
        _card.swap();
      case .delete:
        widget.onDelete;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: .only(left: screenMargin, right: screenMargin, bottom: 8),
      child: ExpansionTile(
        title: Text('Card #${widget.index + 1}'),
        trailing: Row(
          mainAxisSize: .min,
          children: [
            ReorderableDragStartListener(
              index: widget.index,
              child: Icon(context.icons.dragHandle),
            ),
            PopupMenuButton(
              icon: Icon(context.icons.moreHoriz),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _Action.swap,
                  child: ListTile(
                    leading: Icon(context.icons.swapVert),
                    title: const Text('Swap'),
                  ),
                ),
                PopupMenuItem(
                  value: _Action.delete,
                  child: ListTile(
                    leading: Icon(context.icons.delete),
                    title: const Text('Delete'),
                  ),
                ),
              ],
              onSelected: _onAction,
            ),
          ],
        ),
        controlAffinity: .leading,
        initiallyExpanded: true,
        maintainState: true, // Keeps collapsed fields mounted so validation still reaches them.
        children: [
          _buildSide(
            labelText: 'Term',
            fieldKey: _termKey,
            controller: _card.termController,
          ),
          _buildSide(
            labelText: 'Definition',
            fieldKey: _definitionKey,
            controller: _card.definitionController,
          ),
        ],
      ),
    );
  }

  Widget _buildSide({
    required GlobalKey<FormFieldState<String>> fieldKey,
    required TextEditingController controller,
    required String labelText,
  }) => Column(
    children: [
      ClearableTextField(
        fieldKey: fieldKey,
        controller: controller,
        labelText: labelText,
        minLines: 1,
        maxLines: 5,
        textAlign: .justify,
      ),
    ],
  );
}
