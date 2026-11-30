import 'package:flas_/core/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

extension ThemeExtension on BuildContext {
  AppIcons get icons => Theme.of(this).extension<AppIcons>()!;
}
