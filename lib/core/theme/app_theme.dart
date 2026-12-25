import 'package:flas_/core/theme/color_schemes.dart';
import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData build({
    required Brightness brightness,
    String? fontFamily = 'Fredoka',
    AppIcons icons = .rounded,
  }) {
    final colors = brightness == .light
        ? AppColorSchemes.light
        : AppColorSchemes.dark;

    return ThemeData(
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: ComponentThemes.appbar(colors),
      bottomSheetTheme: ComponentThemes.bottomSheet(colors),
      dialogTheme: ComponentThemes.dialog(colors),
      dividerTheme: ComponentThemes.divider(colors),
      expansionTileTheme: ComponentThemes.expansionTile(),
      floatingActionButtonTheme: ComponentThemes.fab(colors),
      inputDecorationTheme: ComponentThemes.inputDecoration(colors),
      navigationBarTheme: ComponentThemes.navigationBar(colors),
      popupMenuTheme: ComponentThemes.popupMenu(colors),
      extensions: [icons],
    );
  }
}
