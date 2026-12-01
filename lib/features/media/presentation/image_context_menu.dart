import 'dart:io';

import 'package:flas_/core/theme/theme_context.dart';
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
      body: Stack(
        children: [
          SafeArea(
            child: Container(
              alignment: .center,
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .stretch,
                spacing: 16,
                children: [
                  const _Backdrop(),
                  Hero(
                    tag: heroTag,
                    child: ClipRRect(child: Image.file(file, fit: .cover)),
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
      child: Column(
        mainAxisSize: .min,
        children: [
          _tile(context, context.icons.camera, 'Take photo', .camera),
          _tile(
            context,
            context.icons.photoLibrary,
            'Choose from library',
            .library,
          ),
          _tile(context, context.icons.delete, 'Remove photo', .remove),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    IconData icon,
    String label,
    ImageAction action,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(label),
    onTap: () => Navigator.pop(context, action),
  );
}
