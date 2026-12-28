import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/media/provider.dart';
import 'package:flutter_flip_card/flutter_flip_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final _logger = Logger('FlashcardView');

class FlashcardView extends ConsumerStatefulWidget {
  const FlashcardView({
    super.key,
    this.termText,
    this.termImage,
    this.definitionText,
    this.definitionImage,
  });

  final String? termText, termImage, definitionText, definitionImage;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _FlashcardViewState();
}

class _FlashcardViewState extends ConsumerState<FlashcardView> {
  final _gestureController = FlipCardController();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: .all(AppSpacing.screen),
      child: GestureDetector(
        onTap: _gestureController.flip,
        child: GestureFlipCard(
          controller: _gestureController,
          animationDuration: context.motion.normal,
          frontWidget: _side(widget.termImage, widget.termText),
          backWidget: _side(widget.definitionImage, widget.definitionText),
        ),
      ),
    );
  }

  Widget _side(String? imageHash, String? text) {
    final theme = Theme.of(context);

    return Container(
      width: .infinity,
      decoration: BoxDecoration(
        border: .all(color: theme.colorScheme.outline, width: 1.5),
        borderRadius: .circular(AppRadius.extraLarge),
      ),
      padding: .all(20),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: .min,
            spacing: AppSpacing.large,
            children: [
              if (imageHash != null)
                ref
                    .watch(mediaFileProvider(imageHash))
                    .when(
                      data: (f) => f == null
                          ? const SizedBox.shrink()
                          : ClipRRect(child: Image.file(f, fit: .contain)),
                      error: (e, st) {
                        _logger.severe('Failed to load image.', e, st);
                        return Icon(context.icons.brokenImage);
                      },
                      loading: () => CircularProgressIndicator.adaptive(),
                    ),
              if (text?.isNotEmpty == true)
                Text(
                  text!,
                  textAlign: .justify,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: .w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
