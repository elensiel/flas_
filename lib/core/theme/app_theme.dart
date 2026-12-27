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
      appBarTheme: ComponentThemes.appbar(colors, fontFamily),
      bottomSheetTheme: ComponentThemes.bottomSheet(colors),
      cardTheme: ComponentThemes.card(colors),
      dialogTheme: ComponentThemes.dialog(colors),
      dividerTheme: ComponentThemes.divider(colors),
      expansionTileTheme: ComponentThemes.expansionTile(colors),
      filledButtonTheme: ComponentThemes.filledButton(),
      floatingActionButtonTheme: ComponentThemes.fab(colors),
      iconTheme: IconThemeData(color: colors.primary),
      inputDecorationTheme: ComponentThemes.inputDecoration(colors),
      listTileTheme: ListTileThemeData(iconColor: colors.primary),
      navigationBarTheme: ComponentThemes.navigationBar(colors),
      outlinedButtonTheme: ComponentThemes.outlinedButton(colors),
      popupMenuTheme: ComponentThemes.popupMenu(colors),
      snackBarTheme: ComponentThemes.snackBar(),
      textButtonTheme: ComponentThemes.textButton(fontFamily),
      extensions: [icons],
    );
  }
}
