import 'package:material_ui/material_ui.dart';

class AppColorSchemes {
  const AppColorSchemes._();

  static const light = ColorScheme(
    brightness: .light,
    primary: Colors.black,
    onPrimary: Colors.white,
    secondary: Colors.black,
    onSecondary: Colors.white,
    error: Colors.red,
    onError: Colors.white,
    surface: Colors.white,
    onSurface: Colors.black,
    onSurfaceVariant: Color(0xFF5F5F5F),
    outline: Colors.black,
    outlineVariant: Color(0xFFD6D6D6),
    surfaceContainerLow: Color(0xFFF7F7F7),
    surfaceContainer: Color(0xFFF2F2F2),
    surfaceContainerHigh: Color(0xFFEDEDED),
    surfaceContainerHighest: Color(0xFFE6E6E6),
  );

  static const dark = ColorScheme(
    brightness: .dark,
    primary: Colors.white,
    onPrimary: Colors.black,
    secondary: Colors.white,
    onSecondary: Colors.black,
    error: Colors.red,
    onError: Colors.black,
    surface: Colors.black,
    onSurface: Colors.white,
    onSurfaceVariant: Color(0xFFA8A8A8),
    outline: Colors.white,
    outlineVariant: Color(0xFF3A3A3A),
    surfaceContainerLow: Color(0xFF0E0E0E),
    surfaceContainer: Color(0xFF141414),
    surfaceContainerHigh: Color(0xFF1C1C1C),
    surfaceContainerHighest: Color(0xFF242424),
  );
}
