import 'package:flas_/core/theme/motion.dart';
import 'package:material_ui/material_ui.dart';

class AppSpacing {
  const AppSpacing._();

  static const double extraSmall = 4,
      small = 8,
      medium = 12,
      large = 16,
      extraLarge = 24;
  static const double screen = large;
}

class AppRadius {
  const AppRadius._();

  static const double small = 8, medium = 12, large = 16, extraLarge = 24;
}

class ComponentThemes {
  const ComponentThemes._();

  static AppBarTheme appbar(ColorScheme colors, String? fontFamily) =>
      AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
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

  static CardThemeData card(ColorScheme colors) => CardThemeData(
    clipBehavior: .antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: .circular(AppRadius.large),
      side: BorderSide(color: colors.outline, width: 1.5),
    ),
  );

  static DialogThemeData dialog(ColorScheme colors) => DialogThemeData(
    shape: RoundedRectangleBorder(
      side: BorderSide(color: colors.outline, width: 2),
      borderRadius: .circular(AppRadius.large),
    ),
  );

  static DividerThemeData divider(ColorScheme colors) =>
      DividerThemeData(color: colors.outlineVariant, space: 1);

  static ExpansionTileThemeData expansionTile(
    ColorScheme colors,
    AppMotion motion,
  ) => ExpansionTileThemeData(
    iconColor: colors.primary,
    shape: Border(),
    collapsedShape: Border(),
    childrenPadding: .all(AppSpacing.large),
    expansionAnimationStyle: AnimationStyle(
      duration: motion.normal,
      reverseDuration: motion.normal,
      curve: motion.standard,
      reverseCurve: motion.standard,
    ),
  );

  static FilledButtonThemeData filledButton() => FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(64, 52),
      shape: RoundedRectangleBorder(borderRadius: .circular(AppRadius.large)),
    ),
  );

  static FloatingActionButtonThemeData fab(ColorScheme colors) =>
      FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: .circular(AppRadius.large)),
      );

  static InputDecorationTheme inputDecoration(ColorScheme colors) {
    const borderWidth = 1.5;
    const focusedBorderWidth = 2.0;

    OutlineInputBorder border(Color c, double width) => OutlineInputBorder(
      borderRadius: .circular(AppRadius.medium),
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
        indicatorColor: colors.primary,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.onPrimary
                : colors.primary,
          ),
        ),
      );

  static OutlinedButtonThemeData outlinedButton(ColorScheme colors) =>
      OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          side: BorderSide(color: colors.outline, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: .circular(AppRadius.large),
          ),
        ),
      );

  static PopupMenuThemeData popupMenu(ColorScheme colors) => PopupMenuThemeData(
    color: colors.surfaceContainerHigh,
    shape: RoundedRectangleBorder(
      borderRadius: .circular(AppRadius.medium),
      side: BorderSide(color: colors.outlineVariant),
    ),
  );

  static SnackBarThemeData snackBar() =>
      const SnackBarThemeData(behavior: .floating);

  static TextButtonThemeData textButton(String? fontFamily) =>
      TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: .w500,
          ),
        ),
      );
}
