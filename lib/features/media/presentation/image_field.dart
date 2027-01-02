import 'dart:io';

import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/media/presentation/image_context_menu.dart';
import 'package:flas_/features/media/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = Logger('ImageField');

class ImageField extends ConsumerWidget {
  const ImageField({
    super.key,
    required this.hash,
    required this.heroTag,
    required this.onChanged,
  });

  final String? hash;
  final Object heroTag;
  final ValueChanged<String?> onChanged;

  Future<void> _pickFrom(
    BuildContext context,
    WidgetRef ref,
    ImageSource source,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (picked == null) return;

      onChanged(await ref.read(mediaStoreProvider).save(File(picked.path)));
    } catch (e, st) {
      _logger.warning('Could not add image.', e, st);
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not add the image.')),
      );
    }
  }

  Future<void> _addImage(BuildContext context, WidgetRef ref) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: .min,
          children: [
            ListTile(
              leading: Icon(context.icons.photoLibrary),
              title: const Text('Choose from library'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
            ListTile(
              leading: Icon(context.icons.camera),
              title: const Text('Take photo'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    await _pickFrom(context, ref, source);
  }

  Future<void> _openOverlay(
    BuildContext context,
    WidgetRef ref,
    File file,
  ) async {
    final action = await Navigator.of(context).push<ImageAction>(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (_, animation, _) =>
            ImageContextMenu(file: file, heroTag: heroTag),
      ),
    );
    if (action == null || !context.mounted) return;

    switch (action) {
      case .remove:
        onChanged(null);
      case .library:
        await _pickFrom(context, ref, .gallery);
      case .camera:
        await _pickFrom(context, ref, .camera);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (hash == null) {
      return ListTile(
        leading: Icon(context.icons.image),
        title: Text('Add image'),
        onTap: () => _addImage(context, ref),
        shape: RoundedRectangleBorder(borderRadius: .circular(8)),
      );
    }

    final file = ref.watch(mediaFileProvider(hash!)).value;

    return GestureDetector(
      onTap: file == null ? null : () => _openOverlay(context, ref, file),
      child: Hero(
        tag: heroTag,
        child: ClipRRect(
          borderRadius: .circular(12),
          child: SizedBox(
            height: 140,
            width: .infinity,
            child: file == null
                ? ColoredBox(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                  )
                : Image.file(file, fit: .cover),
          ),
        ),
      ),
    );
  }
}
