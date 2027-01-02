import 'dart:io';

import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/media/presentation/staggered_tile.dart';
import 'package:material_ui/material_ui.dart';

enum ImageAction { camera, library, remove }

class ImageContextMenu extends StatelessWidget {
  const ImageContextMenu({
    super.key,
    required this.file,
    required this.heroTag,
  });

  final File file;
  final Object heroTag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const _Backdrop(),
          SafeArea(
            child: Container(
              alignment: .center,
              padding: .all(24),
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .stretch,
                spacing: AppSpacing.large,
                children: [
                  Flexible(
                    child: Hero(
                      tag: heroTag,
                      child: ClipRRect(
                        borderRadius: .circular(AppRadius.medium),
                        child: Image.file(file, fit: .cover),
                      ),
                    ),
                  ),
                  _ActionsMenu(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        behavior: .opaque,
        onTap: () => Navigator.pop(context),
        child: BackdropFilter(
          filter: .blur(sigmaX: 12, sigmaY: 12),
          child: const ColoredBox(color: Colors.black38),
        ),
      ),
    );
  }
}

class _ActionsMenu extends StatelessWidget {
  const _ActionsMenu();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: .zero,
      clipBehavior: .antiAlias,
      shape: RoundedRectangleBorder(borderRadius: .circular(AppRadius.large)),
      child: Column(
        mainAxisSize: .min,
        children: [
          StaggeredTile(
            index: 0,
            child: _tile(context, context.icons.camera, 'Take photo', .camera),
          ),
          StaggeredTile(
            index: 1,
            child: _tile(
              context,
              context.icons.photoLibrary,
              'Choose from library',
              .library,
            ),
          ),
          StaggeredTile(
            index: 2,
            child: _tile(
              context,
              context.icons.delete,
              'Remove photo',
              .remove,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    IconData icon,
    String label,
    ImageAction action, {
    Color? color,
  }) => ListTile(
    leading: Icon(icon, color: color),
    title: Text(label, style: TextStyle(color: color)),
    onTap: () => Navigator.pop(context, action),
  );
}
