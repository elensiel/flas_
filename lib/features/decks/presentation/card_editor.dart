import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/core/widgets/app_popup_menu_button.dart';
import 'package:flas_/features/decks/presentation/card_draft.dart';
import 'package:flas_/core/widgets/clearable_text_field.dart';
import 'package:flas_/features/media/presentation/image_field.dart';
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

  String? _validateSide(String? text, String? image) {
    final hasText = text?.trim().isNotEmpty ?? false;
    return hasText || image != null ? null : 'Add text or an image';
  }

  void _setImage(
    GlobalKey<FormFieldState<String>> textKey,
    VoidCallback assign,
  ) {
    setState(assign);
    if (textKey.currentState?.hasError ?? false) {
      textKey.currentState!.validate();
    }
  }

  void _onAction(_Action action) {
    switch (action) {
      case .swap:
        setState(_card.swap);
      case .delete:
        widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      margin: .only(
        left: AppSpacing.screen,
        right: AppSpacing.screen,
        top: AppSpacing.screen,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: .all(color: colors.outline, width: 1.5),
        borderRadius: .circular(AppRadius.large),
      ),
      clipBehavior: .antiAlias,
      child: ExpansionTile(
        title: Text(
          'Card #${widget.index + 1}',
          style: theme.textTheme.titleMedium,
        ),
        trailing: Row(
          mainAxisSize: .min,
          children: [
            ReorderableDragStartListener(
              index: widget.index,
              child: Icon(context.icons.dragHandle),
            ),
            AppPopupMenuButton(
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
            heroTag: (_card, 'term'),
            fieldKey: _termKey,
            controller: _card.termController,
            image: () => _card.termImage,
            onImageChanged: (hash) =>
                _setImage(_termKey, () => _card.termImage = hash),
          ),
          Padding(
            padding: .symmetric(vertical: AppSpacing.large),
            child: const Divider(),
          ),
          _buildSide(
            labelText: 'Definition',
            heroTag: (_card, 'definition'),
            fieldKey: _definitionKey,
            controller: _card.definitionController,
            image: () => _card.definitionImage,
            onImageChanged: (hash) =>
                _setImage(_definitionKey, () => _card.definitionImage = hash),
          ),
        ],
      ),
    );
  }

  Widget _buildSide({
    required String labelText,
    required Object heroTag,
    required GlobalKey<FormFieldState<String>> fieldKey,
    required TextEditingController controller,
    required String? Function() image,
    required ValueChanged<String?> onImageChanged,
  }) => Column(
    spacing: AppSpacing.medium,
    crossAxisAlignment: .stretch,
    children: [
      ImageField(hash: image(), heroTag: heroTag, onChanged: onImageChanged),
      ClearableTextField(
        fieldKey: fieldKey,
        controller: controller,
        labelText: labelText,
        validator: (value) => _validateSide(value, image()),
        minLines: 1,
        maxLines: 5,
        textAlign: .justify,
      ),
    ],
  );
}
