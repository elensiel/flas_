import 'package:material_ui/material_ui.dart';

class ComponentThemes {
  const ComponentThemes._();

  static AppBarTheme appbar(ColorScheme colors) => AppBarTheme(
    backgroundColor: colors.surface,
    foregroundColor: colors.onSurface,
    scrolledUnderElevation: 0,
    titleTextStyle: TextStyle(
      fontSize: 24,
      fontWeight: .w600,
      color: colors.onSurface,
    ),
  );

  static BottomSheetThemeData bottomSheet(ColorScheme colors) =>
      BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerLow,
        showDragHandle: true,
      );

  static DialogThemeData dialog(ColorScheme colors) => DialogThemeData(
    shape: RoundedRectangleBorder(
      side: BorderSide(color: colors.outline, width: 2),
      borderRadius: .circular(16),
    ),
  );

  static DividerThemeData divider(ColorScheme colors) =>
      DividerThemeData(color: colors.outlineVariant, space: 1);

  static ExpansionTileThemeData expansionTile() => ExpansionTileThemeData();

  static FloatingActionButtonThemeData fab(ColorScheme colors) =>
      FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: .circular(16)),
      );

  static InputDecorationTheme inputDecoration(ColorScheme colors) {
    const borderWidth = 1.5;
    const focusedBorderWidth = 2.0;

    OutlineInputBorder border(Color c, double width) => OutlineInputBorder(
      borderRadius: .circular(12),
      borderSide: BorderSide(color: c, width: width),
    );

    return InputDecorationTheme(
      border: border(colors.outlineVariant, borderWidth),
      enabledBorder: border(colors.outlineVariant, borderWidth),
      focusedBorder: border(colors.outline, focusedBorderWidth),
      errorBorder: border(colors.error, borderWidth),
      focusedErrorBorder: border(colors.error, focusedBorderWidth),
    );
  }

  static NavigationBarThemeData navigationBar(ColorScheme colors) =>
      NavigationBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (state) => TextStyle(
            fontWeight: state.contains(WidgetState.selected) ? .w600 : .w400,
          ),
        ),
      );

  static PopupMenuThemeData popupMenu(ColorScheme colors) => PopupMenuThemeData(
    color: colors.surfaceContainerHigh,
    shape: RoundedRectangleBorder(
      borderRadius: .circular(12),
      side: BorderSide(color: colors.outlineVariant),
    ),
  );
}
